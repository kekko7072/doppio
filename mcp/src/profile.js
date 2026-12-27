import { fromHex } from './protocol.js';

// Limits of the ESP32-S3 USB controller, not counting endpoint 0.
const MAX_IN = 4, MAX_ENDPOINTS = 6, MAX_REPORT = 64, MAX_DESCRIPTOR = 1024, MAX_STRING = 63;
const BOOT = ['none', 'keyboard', 'mouse'];

function check(ok, message) {
  if (!ok) throw new Error(message);
}

/** Report sizes in bytes, ID included, keyed by report ID (0 when IDs are not used). */
export function parseLayout(d) {
  const bits = { input: new Map(), output: new Map() };
  const stack = [];
  let size = 0, count = 0, id = 0, depth = 0, usesIds = false;
  for (let i = 0; i < d.length;) {
    check(d[i] !== 0xfe, 'Long HID items are not supported');
    const n = [0, 1, 2, 4][d[i] & 3];
    check(i + 1 + n <= d.length, 'Report descriptor is cut off');
    const value = n ? d.readUIntLE(i + 1, n) : 0;
    const add = (map) => map.set(id, (map.get(id) ?? 0) + size * count);
    switch (d[i] & 0xfc) {
      case 0x74: size = value; break;
      case 0x94: count = value; break;
      case 0x84:
        check(value >= 1 && value <= 255, 'Report ID must be 1 to 255');
        check(usesIds || (!bits.input.size && !bits.output.size), 'Report ID must come before the first field');
        id = value;
        usesIds = true;
        break;
      case 0xa4: stack.push([size, count, id]); break;
      case 0xb4: check(stack.length, 'HID Pop without Push'); [size, count, id] = stack.pop(); break;
      case 0x80: add(bits.input); break;
      case 0x90: add(bits.output); break;
      case 0xa0: depth++; break;
      case 0xc0: check(--depth >= 0, 'Too many End Collection items'); break;
    }
    i += 1 + n;
  }
  check(depth === 0, 'A collection is never closed');
  check(bits.input.size, 'Report descriptor has no input report');
  const toBytes = (map) => new Map([...map].map(([k, v]) => {
    check(v % 8 === 0, `Report ${k} is not a whole number of bytes`);
    return [k, v / 8 + (usesIds ? 1 : 0)];
  }));
  return { input: toBytes(bits.input), output: toBytes(bits.output), usesIds };
}

export const accepts = (layout, report) =>
  report.length > 0 && (layout.serial ? report.length <= MAX_REPORT : layout.input.get(layout.usesIds ? report[0] : 0) === report.length);

/** Validates a JSON profile and adds the compiled form the dongle understands. */
export function compileProfile(json) {
  check(json?.schema === 1, 'Unknown profile schema version');
  check(json.usb && Array.isArray(json.interfaces) && json.interfaces.length, 'A profile needs usb and interfaces');
  const word = (key, fallback) => {
    const v = json.usb[key] ?? fallback;
    check(/^0x[0-9a-f]{4}$/i.test(v), `${key} must look like 0x1209`);
    const b = Buffer.alloc(2);
    b.writeUInt16LE(parseInt(v, 16));
    return b;
  };
  const short = (b) => Buffer.concat([Buffer.from([b.length]), b]);
  const string = (key) => {
    const b = Buffer.from(json.usb[key] ?? '');
    check(b.length <= MAX_STRING, `${key} is over ${MAX_STRING} bytes`);
    return short(b);
  };
  check(json.interfaces.length === 1 || !json.interfaces.some((i) => i.type === 'serial'), 'A serial port must be the only interface');
  const interfaces = json.interfaces.map((i) => {
    if (i.type === 'serial') return { boot: 0, layout: { serial: true }, neutral: [], outEndpoint: true, encoded: Buffer.from([2, 0, 0]) };
    check(i.type === 'hid', `Interface type "${i.type}" is not supported yet`);
    const descriptor = fromHex(i.reportDescriptor), neutral = i.neutralReports.map(fromHex);
    const layout = parseLayout(descriptor);
    const boot = BOOT.indexOf(i.bootProtocol ?? 'none'), packet = i.maxPacketSize ?? 64, poll = i.pollIntervalMs ?? 8;
    check(boot >= 0, 'Unknown boot protocol');
    check(descriptor.length <= MAX_DESCRIPTOR, `Report descriptor is over ${MAX_DESCRIPTOR} bytes`);
    check([8, 16, 32, 64].includes(packet), 'Packet size must be 8, 16, 32 or 64');
    check(Number.isInteger(poll) && poll >= 1 && poll <= 255, 'Poll interval must be 1 to 255 ms');
    for (const s of [...layout.input.values(), ...layout.output.values()]) check(s <= MAX_REPORT, `A report is over ${MAX_REPORT} bytes`);
    for (const s of layout.input.values()) check(s <= packet, `A ${s}-byte report does not fit a ${packet}-byte packet`);
    check(neutral.every((r) => accepts(layout, r)), 'A neutral report has the wrong length or ID');
    check(new Set(neutral.map((r) => (layout.usesIds ? r[0] : 0))).size === layout.input.size, 'Every input report needs a neutral report');
    const length = Buffer.alloc(2);
    length.writeUInt16LE(descriptor.length);
    const body = Buffer.concat([
      Buffer.from([boot, i.outEndpoint ? 1 : 0, poll, packet]), length, descriptor,
      Buffer.from([neutral.length]), ...neutral.map(short),
    ]);
    const head = Buffer.from([1, 0, 0]);
    head.writeUInt16LE(body.length, 1);
    return { boot, layout, neutral, outEndpoint: !!i.outEndpoint, encoded: Buffer.concat([head, body]) };
  });
  const ins = interfaces.length, outs = interfaces.filter((i) => i.outEndpoint).length;
  check(ins <= MAX_IN && ins + outs <= MAX_ENDPOINTS,
    `Needs ${ins} IN and ${outs} OUT endpoints. The chip allows ${MAX_IN} IN and ${MAX_ENDPOINTS} in total.`);
  return {
    id: json.id, name: json.name, description: json.description ?? '', interfaces,
    encoded: Buffer.concat([
      Buffer.from([1]), word('vid'), word('pid'), word('release', '0x0100'),
      string('manufacturer'), string('product'), string('serial'),
      Buffer.from([ins]), ...interfaces.map((i) => i.encoded),
    ]),
  };
}
