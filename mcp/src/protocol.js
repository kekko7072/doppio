// Doppio BLE protocol v1. The specification is protocol/PROTOCOL.md.
export const VERSION = 1;
export const MAX_PAYLOAD = 32768;
export const UUID = {
  service: 'd0bb1000-5e2a-4c8e-9d1f-7a3b6c4e2f10',
  command: 'd0bb1001-5e2a-4c8e-9d1f-7a3b6c4e2f10',
  event: 'd0bb1002-5e2a-4c8e-9d1f-7a3b6c4e2f10',
};
export const Msg = {
  hello: 0x01, profileSet: 0x02, input: 0x03, releaseAll: 0x04,
  macroSet: 0x05, macroPlay: 0x06, macroStop: 0x07, statusGet: 0x08, agentSet: 0x09, agentGet: 0x0a,
  response: 0x80, status: 0x90, reportSent: 0x91, hostReport: 0x92, error: 0x93,
};
export const STATUS = [
  'OK', 'BAD_FRAME', 'UNSUPPORTED', 'BAD_PROFILE', 'TOO_MANY_ENDPOINTS',
  'NO_PROFILE', 'BAD_REPORT', 'BAD_MACRO', 'BUSY', 'USB_NOT_READY',
];
export const USB = ['detached', 'attached', 'configured', 'suspended'];

export function fromHex(text) {
  const clean = text.replace(/\s/g, '');
  if (clean.length % 2 || /[^0-9a-f]/i.test(clean)) throw new Error('Not a valid list of hex bytes');
  return Buffer.from(clean, 'hex');
}

export function encodeFrame(type, seq, payload = Buffer.alloc(0)) {
  if (payload.length > MAX_PAYLOAD) throw new Error('Payload too large');
  const head = Buffer.from([type, seq, 0, 0]);
  head.writeUInt16LE(payload.length, 2);
  return Buffer.concat([head, payload]);
}

export function decodeFrame(data) {
  if (data.length < 4 || data.readUInt16LE(2) !== data.length - 4) throw new Error('Bad frame length');
  return { type: data[0], seq: data[1], payload: data.subarray(4) };
}

export function fragment(frame, size) {
  const parts = [];
  for (let i = 0; i < frame.length; i += size - 1) {
    const body = frame.subarray(i, i + size - 1);
    const last = i + size - 1 >= frame.length;
    parts.push(Buffer.concat([Buffer.from([(i ? 0 : 0x80) | (last ? 0x40 : 0) | (parts.length & 0x3f)]), body]));
  }
  return parts;
}

export class Reassembler {
  #parts = null;
  #size = 0;
  add(part) {
    if (!part.length) return null;
    const head = part[0];
    if (head & 0x80) [this.#parts, this.#size] = [[], 0];
    if (!this.#parts) return null;
    this.#size += part.length - 1;
    if ((head & 0x3f) !== (this.#parts.length & 0x3f) || this.#size > MAX_PAYLOAD + 4) {
      this.#parts = null;
      return null;
    }
    this.#parts.push(Buffer.from(part.subarray(1)));
    if (!(head & 0x40)) return null;
    const frame = Buffer.concat(this.#parts);
    this.#parts = null;
    return frame;
  }
}

/** steps: [{ delayUs, interface, report: Buffer }] */
export function encodeMacro(slot, steps) {
  if (!steps.length || steps.length > 0xffff) throw new Error('A macro needs 1 to 65535 steps');
  const head = Buffer.from([slot, 0, 0]);
  head.writeUInt16LE(steps.length, 1);
  const out = Buffer.concat([head, ...steps.map((s) => {
    const h = Buffer.alloc(6);
    h.writeUInt32LE(s.delayUs, 0);
    h[4] = s.interface;
    h[5] = s.report.length;
    return Buffer.concat([h, s.report]);
  })]);
  if (out.length > MAX_PAYLOAD) throw new Error('This sequence is too long for the dongle');
  return out;
}

export function decodeMacro(data) {
  const steps = [];
  let i = 3;
  for (let n = data.readUInt16LE(1); n > 0; n--) {
    const length = data[i + 5];
    const report = data.subarray(i + 6, i + 6 + length);
    if (length === undefined || report.length !== length) throw new Error('Bad macro');
    steps.push({ delayUs: data.readUInt32LE(i), interface: data[i + 4], report });
    i += 6 + length;
  }
  if (!steps.length || i !== data.length) throw new Error('Bad macro');
  return { slot: data[0], steps };
}
