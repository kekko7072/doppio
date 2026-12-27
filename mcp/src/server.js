import { readFileSync } from 'node:fs';
import { McpServer } from '@modelcontextprotocol/server';
import * as z from 'zod/v4';
import { compileProfile } from './profile.js';
import { fromHex } from './protocol.js';

const MOD = { ctrl: 1, shift: 2, alt: 4, gui: 8 };
const KEYS = {
  enter: 0x28, escape: 0x29, backspace: 0x2a, tab: 0x2b, space: 0x2c, capslock: 0x39,
  insert: 0x49, home: 0x4a, pageup: 0x4b, delete: 0x4c, end: 0x4d, pagedown: 0x4e,
  right: 0x4f, left: 0x50, down: 0x51, up: 0x52,
  ...Object.fromEntries(Array.from({ length: 12 }, (_, i) => [`f${i + 1}`, 0x3a + i])),
};
const BUTTON = { left: 1, right: 2, middle: 4 };
const HAT = { none: 0, up: 1, up_right: 2, right: 3, down_right: 4, down: 5, down_left: 6, left: 7, up_left: 8 };

/** [modifier, usage] for a character on a US layout, or null. */
export function keyFor(c) {
  if (/^[a-z]$/.test(c)) return [0, 4 + c.charCodeAt(0) - 97];
  if (/^[A-Z]$/.test(c)) return [2, 4 + c.charCodeAt(0) - 65];
  const special = { ' ': 0x2c, '\n': 0x28, '\t': 0x2b }[c];
  if (special) return [0, special];
  for (const [row, base] of [['1234567890', 0x1e], ['-=[]\\\0;\'`,./', 0x2d]]) {
    if (c !== '\0' && row.includes(c)) return [0, base + row.indexOf(c)];
  }
  for (const [row, base] of [['!@#$%^&*()', 0x1e], ['_+{}|\0:"~<>?', 0x2d]]) {
    if (c !== '\0' && row.includes(c)) return [2, base + row.indexOf(c)];
  }
  return null;
}

const keyboard = (mod = 0, keys = []) => Buffer.from([mod, 0, ...keys, ...Array(6 - keys.length).fill(0)]);
const i8 = (v) => v & 0xff;
const step = (report, delayMs = 0, face = 0) => ({ delayUs: Math.round(delayMs * 1000), interface: face, report });

const BUILT_IN = ['keyboard', 'mouse', 'gamepad', 'gps'];

export function loadBuiltIns() {
  return BUILT_IN.map((id) =>
    compileProfile(JSON.parse(readFileSync(new URL(`../../profiles/${id}.json`, import.meta.url), 'utf8'))));
}

/** connect: () => Promise<Dongle>. profiles: shared array, extended by load_custom_profile. */
export function createServer({ connect, profiles }) {
  const server = new McpServer({ name: 'doppio', version: '0.4.0' }, {
    instructions:
      'Doppio is a physical USB device plugged into a host computer. These tools press real keys and ' +
      'move a real pointer on that host, and you cannot see its screen here. Pick a profile first. ' +
      'Switching profile unplugs and replugs the device. Call release_all if anything goes wrong. ' +
      'Only act on machines the user owns or may test, and confirm before anything destructive.',
  });

  let dongle = null;
  // One action at a time: two sequences must never mix on the same USB device.
  let queue = Promise.resolve();
  const exclusive = (work) => {
    const job = queue.then(async () => {
      if (!dongle?.connected) dongle = await connect();
      return work(dongle);
    });
    queue = job.catch(() => {});
    return job;
  };
  const use = async (d, id) => {
    if (d.profile?.id !== id) await d.setProfile(profiles.find((p) => p.id === id));
  };
  const text = (t) => ({ content: [{ type: 'text', text: typeof t === 'string' ? t : JSON.stringify(t, null, 2) }] });
  const tool = (name, description, shape, run, readOnly = false) =>
    server.registerTool(name, {
      description,
      inputSchema: z.object(shape),
      annotations: { readOnlyHint: readOnly, destructiveHint: !readOnly, openWorldHint: !readOnly },
    }, async (args) => {
      try {
        return text(await run(args));
      } catch (e) {
        return { ...text(e.message), isError: true };
      }
    });

  tool('get_status', 'USB state, active profile, last report from the host, and available profiles.', {},
    () => exclusive((d) => ({
      connected: d.connected, usb: d.usb, activeProfile: d.profile?.id ?? null,
      hostReports: Object.fromEntries([...d.hostReports].map(([k, v]) => [k, v.toString('hex')])),
      profiles: profiles.map(({ id, name, description }) => ({ id, name, description })),
    })), true);

  tool('get_log', 'Recent USB traffic: reports sent to the host, reports received from it, and errors.',
    { limit: z.number().int().min(1).max(500).default(50) },
    ({ limit }) => exclusive((d) => d.log.slice(-limit)), true);

  tool('set_profile', 'Become a different USB device. The host sees an unplug and a replug.',
    { id: z.string() },
    ({ id }) => exclusive(async (d) => {
      const p = profiles.find((x) => x.id === id);
      if (!p) throw new Error(`Unknown profile "${id}". Available: ${profiles.map((x) => x.id).join(', ')}`);
      await d.setProfile(p);
      return `The host now sees "${p.name}".`;
    }));

  tool('load_custom_profile', 'Check a custom HID profile (JSON, see profiles/profile.schema.json) and make it available to set_profile.',
    { profile: z.record(z.string(), z.unknown()) },
    async ({ profile }) => {
      const p = compileProfile(profile);
      if (!p.id || BUILT_IN.includes(p.id)) throw new Error('The profile needs its own id');
      const old = profiles.findIndex((x) => x.id === p.id);
      old < 0 ? profiles.push(p) : profiles.splice(old, 1, p);
      return `Profile "${p.id}" is valid and loaded.`;
    });

  tool('type_text', 'Type text on the host as a keyboard. US layout only.',
    { text: z.string().min(1).max(500), interval_ms: z.number().min(2).max(500).default(12) },
    ({ text: t, interval_ms }) => exclusive(async (d) => {
      const keys = [...t].map((c) => [c, keyFor(c)]);
      const bad = [...new Set(keys.filter(([, k]) => !k).map(([c]) => c))];
      if (bad.length) throw new Error(`A US keyboard cannot type: ${bad.join(' ')}`);
      await use(d, 'keyboard');
      await d.play(keys.flatMap(([, [mod, key]]) => [step(keyboard(mod, [key]), interval_ms), step(keyboard(), interval_ms)]));
      return `Typed ${keys.length} characters.`;
    }));

  tool('press_keys', `Press a key combination and release it. Keys: single characters, or ${Object.keys(KEYS).join(', ')}.`,
    {
      keys: z.array(z.string()).max(6).default([]),
      modifiers: z.array(z.enum(Object.keys(MOD))).default([]),
      hold_ms: z.number().min(1).max(10_000).default(40),
    },
    ({ keys, modifiers, hold_ms }) => exclusive(async (d) => {
      let mod = modifiers.reduce((m, k) => m | MOD[k], 0);
      const usages = keys.map((k) => {
        if (KEYS[k.toLowerCase()]) return KEYS[k.toLowerCase()];
        const found = keyFor(k);
        if (!found) throw new Error(`Unknown key "${k}"`);
        mod |= found[0];
        return found[1];
      });
      if (!mod && !usages.length) throw new Error('Give at least one key or modifier');
      await use(d, 'keyboard');
      await d.play([step(keyboard(mod, usages)), step(keyboard(), hold_ms)]);
      return 'Pressed and released.';
    }));

  tool('move_mouse', 'Move the pointer by a relative distance and/or scroll. The host may apply acceleration.',
    {
      dx: z.number().int().min(-5000).max(5000).default(0),
      dy: z.number().int().min(-5000).max(5000).default(0),
      wheel: z.number().int().min(-100).max(100).default(0).describe('Positive scrolls up'),
    },
    ({ dx, dy, wheel }) => exclusive(async (d) => {
      await use(d, 'mouse');
      const n = Math.max(1, Math.ceil(Math.max(Math.abs(dx), Math.abs(dy)) / 100));
      const at = (v, i) => Math.round((v * i) / n);
      await d.play(Array.from({ length: n }, (_, i) => step(Buffer.from([
        0, i8(at(dx, i + 1) - at(dx, i)), i8(at(dy, i + 1) - at(dy, i)), i ? 0 : i8(wheel)]), 4)));
      return 'Moved.';
    }));

  tool('click_mouse', 'Click a mouse button at the current pointer position.',
    { button: z.enum(Object.keys(BUTTON)).default('left'), count: z.number().int().min(1).max(3).default(1) },
    ({ button, count }) => exclusive(async (d) => {
      await use(d, 'mouse');
      await d.play(Array.from({ length: count }, () => [
        step(Buffer.from([BUTTON[button], 0, 0, 0]), 40), step(Buffer.alloc(4), 40)]).flat());
      return 'Clicked.';
    }));

  const axis = z.number().min(-1).max(1).default(0);
  tool('gamepad', 'Hold a gamepad state for a while, then release it.',
    {
      buttons: z.array(z.number().int().min(1).max(16)).default([]),
      dpad: z.enum(Object.keys(HAT)).default('none'),
      left_x: axis, left_y: axis, right_x: axis, right_y: axis,
      hold_ms: z.number().min(1).max(10_000).default(100),
    },
    (a) => exclusive(async (d) => {
      await use(d, 'gamepad');
      const bits = a.buttons.reduce((b, n) => b | (1 << (n - 1)), 0);
      const report = Buffer.from([bits & 0xff, bits >> 8, HAT[a.dpad],
        ...[a.left_x, a.left_y, a.right_x, a.right_y].map((v) => i8(Math.round(v * 127)))]);
      await d.play([step(report), step(Buffer.alloc(7), a.hold_ms)]);
      return 'Done.';
    }));

  tool('play_reports', 'Send raw HID input reports with exact timing. Works with any profile, including custom ones. Everything is released at the end.',
    {
      steps: z.array(z.object({
        report: z.string().describe('Hex bytes, report ID first if the profile uses IDs'),
        delay_ms: z.number().min(0).max(60_000).default(0).describe('Wait before sending'),
        interface: z.number().int().min(0).max(3).default(0),
      })).min(1).max(1000),
    },
    ({ steps }) => exclusive(async (d) => {
      await d.play(steps.map((s) => step(fromHex(s.report), s.delay_ms, s.interface)));
      return `Sent ${steps.length} reports.`;
    }));

  // Deliberately skips the queue: it must work while something else is running.
  tool('release_all', 'Emergency stop: ends any running sequence and releases every key and button.', {},
    async () => {
      if (dongle?.connected) await dongle.releaseAll();
      return 'Everything is released.';
    });

  return { server, close: () => dongle?.close() };
}
