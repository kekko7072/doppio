import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { compileProfile } from '../src/profile.js';
import { Reassembler, decodeFrame, decodeMacro, encodeFrame, encodeMacro, fragment, fromHex } from '../src/protocol.js';
import { keyFor } from '../src/server.js';

const read = (p) => JSON.parse(readFileSync(new URL(`../../${p}`, import.meta.url), 'utf8'));
const vectors = read('protocol/vectors.json');

test('frames match the shared vectors', () => {
  for (const v of vectors.frames) {
    assert.equal(encodeFrame(v.type, v.seq, fromHex(v.payload)).toString('hex'), v.encoded);
    assert.equal(decodeFrame(fromHex(v.encoded)).payload.toString('hex'), v.payload);
  }
});

test('fragments match and reassemble; gaps drop the frame', () => {
  for (const v of vectors.fragments) {
    const parts = fragment(fromHex(v.frame), v.size);
    assert.deepEqual(parts.map((p) => p.toString('hex')), v.parts);
  }
  const frame = Buffer.alloc(2000, 7), rx = new Reassembler();
  const run = (parts) => parts.map((p) => rx.add(p)).filter(Boolean);
  assert.deepEqual(run(fragment(frame, 100).toSpliced(3, 1)), []);
  assert.deepEqual(run(fragment(frame, 20)), [frame]);
});

test('macro matches the shared vector', () => {
  const { slot, steps, encoded } = vectors.macro;
  assert.equal(encodeMacro(slot, steps.map((s) => ({ ...s, report: fromHex(s.report) }))).toString('hex'), encoded);
  assert.equal(decodeMacro(fromHex(encoded)).steps[1].delayUs, 12000);
  assert.throws(() => decodeMacro(fromHex(encoded).subarray(0, -1)));
});

test('profiles compile to the shared vectors', () => {
  for (const [id, encoded] of Object.entries(vectors.profiles)) {
    assert.equal(compileProfile(read(`profiles/${id}.json`)).encoded.toString('hex'), encoded);
  }
});

test('profiles that do not fit are refused with a clear reason', () => {
  const j = read('profiles/keyboard.json');
  assert.throws(() => compileProfile({ ...j, interfaces: Array(5).fill(j.interfaces[0]) }), /5 IN/);
  assert.throws(() => compileProfile({ ...j, interfaces: Array(4).fill({ ...j.interfaces[0], outEndpoint: true }) }), /4 OUT/);
  assert.throws(() => compileProfile({ ...j, interfaces: [{ ...j.interfaces[0], reportDescriptor: 'A1 01' }] }), /never closed/);
});

test('every printable ASCII character has its own key', () => {
  const keys = Array.from({ length: 95 }, (_, i) => String(keyFor(String.fromCharCode(32 + i))));
  assert.ok(!keys.includes('null'));
  assert.equal(new Set(keys).size, 95);
  assert.equal(keyFor('é'), null);
});
