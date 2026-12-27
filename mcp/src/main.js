#!/usr/bin/env node
import { StdioServerTransport } from '@modelcontextprotocol/server/stdio';
import { connectBle } from './ble.js';
import { Dongle } from './client.js';
import { createServer, loadBuiltIns } from './server.js';
import { SimLink } from './sim.js';

const args = process.argv.slice(2);
if (args.some((a) => a !== '--ble')) {
  console.error('Usage: doppio-mcp [--ble]\n\nWithout --ble it runs a simulated dongle and touches no real device.');
  process.exit(args.includes('--help') ? 0 : 2);
}
const profiles = loadBuiltIns();
const { server, close } = createServer({
  profiles,
  connect: async () => {
    const dongle = new Dongle(args.includes('--ble') ? await connectBle() : new SimLink(() => profiles));
    await dongle.start();
    return dongle;
  },
});
// Never leave keys held down when the agent goes away.
let stopping = false;
const stop = async () => {
  if (stopping) return;
  stopping = true;
  await Promise.race([Promise.resolve(close()).catch(() => {}), new Promise((r) => setTimeout(r, 2000))]);
  process.exit(0);
};
process.on('SIGINT', stop);
process.on('SIGTERM', stop);
process.stdin.on('end', stop);
await server.connect(new StdioServerTransport());
console.error(`doppio-mcp ready (${args.includes('--ble') ? 'Bluetooth' : 'simulated dongle'})`);
