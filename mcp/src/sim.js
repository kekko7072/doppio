import { EventEmitter } from 'node:events';
import { Msg, STATUS, VERSION, decodeFrame, decodeMacro, encodeFrame } from './protocol.js';
import { accepts } from './profile.js';

const code = (name) => STATUS.indexOf(name);

/** Software dongle plus a pretend host, so agents can be developed without hardware. */
export class SimLink extends EventEmitter {
  #profiles;
  #profile = null;
  #usb = 0;
  #macro = null;
  #timer = null;
  #leds = 0;
  #caps = false;
  #open = true;

  /** profiles: compiled profiles this simulator can recognise by their encoded bytes. */
  constructor(profiles) {
    super();
    this.#profiles = profiles;
  }

  async send(data) {
    if (!this.#open) throw new Error('Disconnected');
    const { type, seq, payload } = decodeFrame(data);
    if (type === Msg.input) {
      const status = this.#report(payload[0], payload.subarray(1));
      if (status) this.#emit(Msg.error, [status]);
      return;
    }
    let status = 0, extra = [];
    switch (type) {
      case Msg.hello: extra = [VERSION, 0, 0, 0, 1]; break;
      case Msg.statusGet: extra = this.#status(); break;
      case Msg.releaseAll: this.#release(); break;
      case Msg.macroStop: this.#stop(); break;
      case Msg.profileSet: {
        const p = this.#profiles().find((x) => x.encoded.equals(payload));
        if (!p) { status = code('BAD_PROFILE'); break; }
        this.#stop();
        this.#release();
        [this.#profile, this.#usb, this.#leds, this.#macro] = [p, 0, 0, null];
        this.#emit(Msg.status, this.#status());
        setTimeout(() => { this.#usb = 2; this.#emit(Msg.status, this.#status()); }, 20);
        break;
      }
      case Msg.macroSet: this.#macro = decodeMacro(payload).steps; break;
      case Msg.macroPlay:
        if (!this.#macro) status = code('BAD_MACRO');
        else if (this.#usb !== 2) status = code('USB_NOT_READY');
        else if (this.#timer) status = code('BUSY');
        else this.#run();
        break;
      default: status = code('UNSUPPORTED');
    }
    this.#emit(Msg.response, [status, ...extra], seq);
  }

  async close() {
    if (!this.#open) return;
    this.#stop();
    this.#release();
    this.#open = false;
    this.emit('close');
  }

  #emit(type, payload, seq = 0) {
    const frame = encodeFrame(type, seq, Buffer.from(payload));
    queueMicrotask(() => this.emit('frame', frame));
  }

  #status() {
    return [this.#usb, this.#profile ? 1 : 0, this.#timer ? 0 : 0xff];
  }

  #event(type, face, report) {
    const t = Buffer.alloc(4);
    t.writeUInt32LE(Math.floor(performance.now() * 1000) >>> 0);
    this.#emit(type, [...t, face, ...report]);
  }

  #report(index, report) {
    const face = this.#profile?.interfaces[index];
    if (!this.#profile) return code('NO_PROFILE');
    if (!face || !accepts(face.layout, report)) return code('BAD_REPORT');
    if (this.#usb !== 2) return code('USB_NOT_READY');
    this.#event(Msg.reportSent, index, report);
    if (face.boot === 1) {
      const caps = report.subarray(2).includes(0x39);
      if (caps && !this.#caps) this.#event(Msg.hostReport, index, [this.#leds ^= 2]);
      this.#caps = caps;
    }
    return 0;
  }

  #release() {
    this.#profile?.interfaces.forEach((face, i) => face.neutral.forEach((r) => this.#report(i, r)));
  }

  #run() {
    const steps = this.#macro;
    let i = 0, due = performance.now();
    const next = () => {
      if (i === steps.length) return this.#stop();
      due += steps[i].delayUs / 1000;
      this.#timer = setTimeout(() => {
        this.#report(steps[i].interface, steps[i].report);
        i++;
        next();
      }, Math.max(0, due - performance.now()));
    };
    next();
    this.#emit(Msg.status, this.#status());
  }

  #stop() {
    if (!this.#timer) return;
    clearTimeout(this.#timer);
    this.#timer = null;
    this.#release();
    this.#emit(Msg.status, this.#status());
  }
}
