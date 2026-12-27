/// Doppio BLE protocol v1. The specification is protocol/PROTOCOL.md.
library;

import 'dart:typed_data';

import 'bytes.dart';

const protocolVersion = 1;
const maxPayload = 32768;

const serviceUuid = 'd0bb1000-5e2a-4c8e-9d1f-7a3b6c4e2f10';
const commandUuid = 'd0bb1001-5e2a-4c8e-9d1f-7a3b6c4e2f10';
const eventUuid = 'd0bb1002-5e2a-4c8e-9d1f-7a3b6c4e2f10';

abstract final class Msg {
  static const hello = 0x01;
  static const profileSet = 0x02;
  static const input = 0x03;
  static const releaseAll = 0x04;
  static const macroSet = 0x05;
  static const macroPlay = 0x06;
  static const macroStop = 0x07;
  static const statusGet = 0x08;
  static const agentSet = 0x09;
  static const agentGet = 0x0A;
  static const response = 0x80;
  static const status = 0x90;
  static const reportSent = 0x91;
  static const hostReport = 0x92;
  static const error = 0x93;
}

/// Wire order matters: the index is the status code.
enum Status {
  ok('OK'),
  badFrame('The dongle could not read the message'),
  unsupported('Not supported by this dongle'),
  badProfile('The dongle rejected this profile'),
  tooManyEndpoints('This profile needs more USB endpoints than the chip has'),
  noProfile('No profile is active'),
  badReport('The report does not match the active profile'),
  badMacro('The dongle rejected this macro'),
  busy('The dongle is busy'),
  usbNotReady('The host has not finished setting up the USB device');

  const Status(this.message);
  final String message;
  static Status of(int code) => code < values.length ? values[code] : badFrame;
}

enum UsbState {
  detached,
  attached,
  configured,
  suspended;

  static UsbState of(int code) => code < values.length ? values[code] : detached;
}

class Frame {
  Frame(this.type, this.seq, [List<int> payload = const []]) : payload = Uint8List.fromList(payload) {
    if (payload.length > maxPayload) throw const FormatException('Payload too large');
  }

  factory Frame.decode(Uint8List data) {
    final r = ByteReader(data);
    final type = r.u8(), seq = r.u8(), length = r.u16();
    if (length != r.remaining || length > maxPayload) throw const FormatException('Bad frame length');
    return Frame(type, seq, r.rest());
  }

  final int type, seq;
  final Uint8List payload;

  Uint8List encode() => (ByteWriter()
        ..u8(type)
        ..u8(seq)
        ..u16(payload.length)
        ..bytes(payload))
      .take();
}

/// Splits an encoded frame into fragments of at most [size] bytes, header included.
List<Uint8List> fragment(Uint8List frame, int size) {
  if (size < 2) throw ArgumentError.value(size, 'size');
  final out = <Uint8List>[];
  for (var i = 0; i < frame.length; i += size - 1) {
    final end = (i + size - 1).clamp(0, frame.length);
    final header = (i == 0 ? 0x80 : 0) | (end == frame.length ? 0x40 : 0) | (out.length & 0x3F);
    out.add(Uint8List.fromList([header, ...frame.sublist(i, end)]));
  }
  return out;
}

/// Rebuilds frames from fragments. Damaged frames are dropped, never half-delivered.
class Reassembler {
  final _parts = BytesBuilder();
  int _next = 0;
  bool _open = false;

  Uint8List? add(Uint8List part) {
    if (part.isEmpty) return null;
    final header = part[0];
    if (header & 0x80 != 0) {
      _parts.clear();
      _next = 0;
      _open = true;
    }
    if (!_open || header & 0x3F != _next || _parts.length + part.length - 1 > maxPayload + 4) {
      _open = false;
      _parts.clear();
      return null;
    }
    _parts.add(part.sublist(1));
    _next = (_next + 1) & 0x3F;
    if (header & 0x40 == 0) return null;
    _open = false;
    return _parts.takeBytes();
  }
}
