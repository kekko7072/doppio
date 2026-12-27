import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import '../core/protocol.dart';
import 'link.dart';

/// Talks to a real dongle over Bluetooth LE.
class BleLink implements DongleLink {
  BleLink._(this._device, this._command, this._chunk);

  final BleDevice _device;
  final BleCharacteristic _command;
  final int _chunk;
  final _frames = StreamController<Uint8List>.broadcast();
  final _rx = Reassembler();
  final _subs = <StreamSubscription<Object?>>[];
  Future<void> _queue = Future.value();

  static Future<void> startScan() async {
    await UniversalBle.requestPermissions();
    if (await UniversalBle.getBluetoothAvailabilityState() != AvailabilityState.poweredOn) {
      throw StateError('Turn on Bluetooth to find your dongle');
    }
    await UniversalBle.startScan(scanFilter: ScanFilter(withServices: [serviceUuid]));
  }

  static Future<void> stopScan() => UniversalBle.stopScan();
  static Stream<BleDevice> get results => UniversalBle.scanStream;

  static Future<BleLink> connect(BleDevice device) async {
    await device.connect();
    try {
      await device.discoverServices();
      final service = await device.getService(serviceUuid);
      final command = service.getCharacteristic(commandUuid);
      final event = service.getCharacteristic(eventUuid);
      // An encrypted read makes the phone start pairing.
      final version = await event.read();
      if (version.isEmpty || version[0] != protocolVersion) {
        throw StateError('This dongle speaks a different protocol version');
      }
      final mtu = await device.requestMtu(517);
      final link = BleLink._(device, command, max(20, min(mtu, 517) - 3));
      link._subs
        ..add(event.onValueReceived.listen((part) {
          final frame = link._rx.add(part);
          if (frame != null && !link._frames.isClosed) link._frames.add(frame);
        }))
        ..add(device.connectionStream.listen((up) {
          if (!up) link._finish();
        }));
      await event.notifications.subscribe();
      return link;
    } catch (_) {
      await device.disconnect();
      rethrow;
    }
  }

  @override
  String get name => _device.name ?? 'Doppio';
  @override
  Stream<Uint8List> get frames => _frames.stream;

  @override
  Future<void> send(Uint8List frame) {
    // Fragments of different frames must never interleave.
    final job = _queue.then((_) async {
      for (final part in fragment(frame, _chunk)) {
        await _command.write(part, withResponse: false);
      }
    });
    _queue = job.catchError((_) {});
    return job;
  }

  void _finish() {
    for (final s in _subs) {
      s.cancel();
    }
    if (!_frames.isClosed) _frames.close();
  }

  @override
  Future<void> close() async {
    _finish();
    await _device.disconnect();
  }
}
