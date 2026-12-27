// Checks the MCP server inside the firmware with a real MCP client, like an agent would use it.
// node check-dongle.js http://127.0.0.1:8766/mcp <key>
import assert from 'node:assert/strict';
import { Client, StreamableHTTPClientTransport } from '@modelcontextprotocol/client';

const [url, key] = process.argv.slice(2);
const post = (headers) => fetch(url, { method: 'POST', headers, body: '{}' }).then((r) => r.status);

// The dongle may still be starting.
let status;
for (let i = 0; i < 90 && !status; i++) {
  status = await post({}).catch(() => new Promise((r) => setTimeout(r, 1000)));
}
assert.equal(status, 401, 'no key: refused');
assert.equal(await post({ authorization: 'Bearer wrong' }), 401, 'wrong key: refused');
assert.equal(await post({ authorization: `Bearer ${key}`, origin: 'https://example.com' }), 403, 'web page: refused');

const client = new Client({ name: 'doppio-check', version: '1.0.0' });
await client.connect(new StreamableHTTPClientTransport(new URL(url), {
  requestInit: { headers: { authorization: `Bearer ${key}` } },
}));
const { tools } = await client.listTools();
console.log(`${tools.length} tools: ${tools.map((t) => t.name).join(', ')}`);

const call = async (name, args = {}) => {
  const r = await client.callTool({ name, arguments: args });
  console.log(`${r.isError ? 'refused' : 'ok     '} ${name}: ${r.content[0].text.slice(0, 110)}`);
  return r;
};
for (const [name, args] of [
  ['get_status'], ['set_profile', { id: 'gamepad' }], ['gamepad', { buttons: [1], hold_ms: 50 }],
  ['set_profile', { id: 'keyboard' }], ['type_text', { text: 'Hello from an agent' }],
  ['press_keys', { keys: ['a'], modifiers: ['ctrl'] }],
  ['set_profile', { id: 'mouse' }], ['move_mouse', { dx: 40, dy: -20 }], ['click_mouse', {}], ['release_all'],
]) assert(!(await call(name, args)).isError, name);
assert((await call('type_text', { text: '\u4f60' })).isError, 'a key that does not exist is refused');
await client.close();
console.log('The MCP server on the dongle works.');
