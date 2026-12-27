import { EventEmitter } from 'node:events';
import { Reassembler, UUID, VERSION, fragment } from './protocol.js';

const bare = (uuid) => uuid.replaceAll('-', '');

/** Finds the nearest paired-or-pairable dongle. Not yet tried on real hardware. */
export async function connectBle(timeoutMs = 20_000) {
  let noble;
  try {
    ({ default: noble } = await import('@stoprocent/noble'));
  } catch {
    throw new Error('Bluetooth support is missing. Run: npm install @stoprocent/noble');
  }
  await noble.waitForPoweredOnAsync(timeoutMs);
  const peripheral = await new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      noble.stopScanning();
      reject(new Error('No Doppio dongle found nearby'));
    }, timeoutMs);
    noble.once('discover', (p) => {
      clearTimeout(timer);
      noble.stopScanning();
      resolve(p);
    });
    noble.startScanningAsync([bare(UUID.service)], false).catch(reject);
  });
  await peripheral.connectAsync();
  const { characteristics } = await peripheral.discoverSomeServicesAndCharacteristicsAsync(
    [bare(UUID.service)], [bare(UUID.command), bare(UUID.event)]);
  const find = (uuid) => characteristics.find((c) => c.uuid === bare(uuid));
  const command = find(UUID.command), event = find(UUID.event);
  const version = await event.readAsync(); // encrypted read: starts pairing
  if (version[0] !== VERSION) throw new Error('This dongle speaks a different protocol version');

  const link = new EventEmitter();
  const rx = new Reassembler();
  let queue = Promise.resolve();
  event.on('data', (part) => {
    const frame = rx.add(part);
    if (frame) link.emit('frame', frame);
  });
  peripheral.once('disconnect', () => link.emit('close'));
  await event.subscribeAsync();
  link.send = (frame) => {
    const job = queue.then(async () => {
      for (const part of fragment(frame, Math.max(20, (peripheral.mtu ?? 23) - 3))) {
        await command.writeAsync(part, true);
      }
    });
    queue = job.catch(() => {});
    return job;
  };
  link.close = () => peripheral.disconnectAsync();
  return link;
}
