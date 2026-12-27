import { EventEmitter } from 'node:events';
import { Msg, STATUS, USB, VERSION, decodeFrame, encodeFrame, encodeMacro } from './protocol.js';
import { accepts } from './profile.js';

/**
 * Drives one dongle over a link. A link is an EventEmitter with
 * `send(frame)`, `close()`, and the events 'frame' and 'close'.
 */
export class Dongle extends EventEmitter {
  #link;
  #seq = 0;
  #pending = new Map();
  usb = 'detached';
  profile = null;
  playing = false;
  connected = true;
  log = [];
  hostReports = new Map();

  constructor(link) {
    super();
    this.#link = link;
    link.on('frame', (f) => this.#onFrame(f));
    link.on('close', () => {
      this.connected = false;
      this.usb = 'detached';
      this.playing = false;
      for (const p of this.#pending.values()) p.reject(new Error('Disconnected'));
      this.#pending.clear();
      this.emit('change');
    });
  }

  async start() {
    const hello = await this.#request(Msg.hello);
    if (hello[0] !== VERSION) throw new Error(`Unsupported protocol version ${hello[0]}`);
    this.#onStatus(await this.#request(Msg.statusGet));
  }

  /** Activates a profile and waits until the host has set up the new USB device. */
  async setProfile(profile) {
    await this.#request(Msg.profileSet, profile.encoded);
    this.profile = profile;
    this.hostReports.clear();
    await this.#until(() => this.usb === 'configured', 10_000, 'The host did not accept the USB device');
  }

  /** Plays reports on the dongle's own clock and resolves when they are done. */
  async play(steps) {
    if (!this.profile) throw new Error('Choose a profile first');
    for (const s of steps) {
      const face = this.profile.interfaces[s.interface];
      if (!face || !accepts(face.layout, s.report)) throw new Error('A report does not match the active profile');
    }
    await this.#request(Msg.macroSet, encodeMacro(0, steps));
    this.playing = true;
    try {
      await this.#request(Msg.macroPlay, Buffer.from([0, 1, 0]));
    } catch (e) {
      this.playing = false;
      throw e;
    }
    const total = steps.reduce((ms, s) => ms + s.delayUs / 1000, 0);
    await this.#until(() => !this.playing, total + 5_000, 'Playback did not finish');
  }

  async releaseAll() {
    await this.#request(Msg.macroStop);
    await this.#request(Msg.releaseAll);
  }

  close() {
    return this.#link.close();
  }

  async #request(type, payload) {
    if (!this.connected) throw new Error('The dongle is not connected');
    do this.#seq = (this.#seq % 255) + 1; while (this.#pending.has(this.#seq));
    const seq = this.#seq;
    let timer;
    const answer = new Promise((resolve, reject) => {
      this.#pending.set(seq, { resolve, reject });
      timer = setTimeout(() => reject(new Error('The dongle did not answer')), 5_000);
    });
    try {
      const [data] = await Promise.all([answer, this.#link.send(encodeFrame(type, seq, payload))]);
      return data;
    } finally {
      clearTimeout(timer);
      this.#pending.delete(seq);
    }
  }

  #until(done, ms, message) {
    return new Promise((resolve, reject) => {
      const finish = (error) => {
        clearTimeout(timer);
        this.off('change', look);
        error ? reject(error) : resolve();
      };
      const look = () => {
        if (!this.connected) finish(new Error('Disconnected'));
        else if (done()) finish();
      };
      const timer = setTimeout(() => finish(new Error(message)), ms);
      this.on('change', look);
      look();
    });
  }

  #onStatus(p) {
    this.usb = USB[p[0]] ?? 'detached';
    this.playing = p[2] !== 0xff;
  }

  #note(kind, text) {
    this.log.push({ time: new Date().toISOString(), kind, text });
    if (this.log.length > 500) this.log.shift();
  }

  #onFrame(data) {
    let f;
    try {
      f = decodeFrame(data);
    } catch {
      return this.#note('error', 'Unreadable message');
    }
    const p = f.payload;
    const report = () => `#${p[4]} ${p.subarray(5).toString('hex')}`;
    switch (f.type) {
      case Msg.response: {
        const waiting = this.#pending.get(f.seq);
        if (p[0] === 0) waiting?.resolve(p.subarray(1));
        else waiting?.reject(new Error(`The dongle refused: ${STATUS[p[0]] ?? p[0]}`));
        break;
      }
      case Msg.status:
        this.#onStatus(p);
        this.#note('usb', this.usb);
        break;
      case Msg.reportSent: this.#note('device-to-host', report()); break;
      case Msg.hostReport:
        this.hostReports.set(p[4], Buffer.from(p.subarray(5)));
        this.#note('host-to-device', report());
        break;
      case Msg.error: this.#note('error', STATUS[p[0]] ?? String(p[0])); break;
    }
    this.emit('change');
  }
}
