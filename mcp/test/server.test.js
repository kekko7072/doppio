import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { Client } from '@modelcontextprotocol/client';
import { StdioClientTransport } from '@modelcontextprotocol/client/stdio';

// Runs the real program over stdio, the way an AI client does.
const client = new Client({ name: 'test', version: '1.0.0' });
const call = async (name, args = {}) => {
  const r = await client.callTool({ name, arguments: args });
  return { error: !!r.isError, text: r.content[0].text };
};
const sent = async () => JSON.parse((await call('get_log', { limit: 500 })).text)
  .filter((e) => e.kind === 'device-to-host').map((e) => e.text.slice(3));

before(() => client.connect(new StdioClientTransport({
  command: process.execPath, args: [fileURLToPath(new URL('../src/main.js', import.meta.url))], stderr: 'ignore',
})));
after(() => client.close());

test('lists its tools', async () => {
  const names = (await client.listTools()).tools.map((t) => t.name);
  for (const n of ['type_text', 'press_keys', 'move_mouse', 'gamepad', 'play_reports', 'release_all']) assert.ok(names.includes(n), n);
});

test('types text and always ends released', async () => {
  assert.equal((await call('type_text', { text: 'Hi' })).text, 'Typed 2 characters.');
  const reports = await sent();
  assert.ok(reports.includes('02000b0000000000'));
  assert.equal(reports.at(-1), '0000000000000000');
  assert.match((await call('type_text', { text: 'è' })).text, /cannot type/);
});

test('sees the Caps Lock LED the host sends back', async () => {
  await call('press_keys', { keys: ['capslock'] });
  assert.equal(JSON.parse((await call('get_status')).text).hostReports[0], '02');
});

test('long mouse moves add up exactly', async () => {
  await call('move_mouse', { dx: 333, dy: -250 });
  const moves = (await sent()).filter((r) => r.length === 8).map((r) => Buffer.from(r, 'hex'));
  assert.equal(moves.reduce((s, b) => s + b.readInt8(1), 0), 333);
  assert.equal(moves.reduce((s, b) => s + b.readInt8(2), 0), -250);
});

test('parallel calls do not mix', async () => {
  const results = await Promise.all([call('type_text', { text: 'abc' }), call('gamepad', { buttons: [1, 16] }), call('type_text', { text: 'x' })]);
  assert.ok(results.every((r) => !r.error));
});

test('emergency stop interrupts a running sequence', async () => {
  await call('set_profile', { id: 'keyboard' });
  const started = Date.now();
  const running = call('press_keys', { keys: ['a'], hold_ms: 5000 });
  await new Promise((r) => setTimeout(r, 200));
  await call('release_all');
  await running;
  assert.ok(Date.now() - started < 2000);
  assert.equal((await sent()).at(-1), '0000000000000000');
});

test('custom profiles: refuses bad ones, runs good ones', async () => {
  const profile = {
    schema: 1, id: 'knob', name: 'Knob', usb: { vid: '0x1209', pid: '0x0004', manufacturer: 'test', product: 'Knob' },
    interfaces: [{ type: 'hid', reportDescriptor: '05 01 09 08 A1 01 75 08 95 01 81 02 C0', neutralReports: ['00'] }],
  };
  assert.ok((await call('load_custom_profile', { profile: { ...profile, interfaces: [] } })).error);
  assert.ok(!(await call('load_custom_profile', { profile })).error);
  await call('set_profile', { id: 'knob' });
  assert.ok((await call('play_reports', { steps: [{ report: '0102' }] })).error);
  assert.ok(!(await call('play_reports', { steps: [{ report: '7f' }] })).error);
});
