import 'dart:convert';
import 'dart:typed_data';

import 'bytes.dart';

/// Limits of the ESP32-S3 USB controller, not counting endpoint 0.
const maxInEndpoints = 4, maxEndpoints = 6;
const maxReportSize = 64, maxDescriptorSize = 1024, maxStringBytes = 63;

class ProfileException implements Exception {
  ProfileException(this.message, {this.tooManyEndpoints = false});
  final String message;
  final bool tooManyEndpoints;
  @override
  String toString() => message;
}

/// Report sizes in bytes (report ID included) found in a HID report descriptor.
/// The key is the report ID, or 0 when the descriptor does not use IDs.
class HidLayout {
  HidLayout(this.input, this.output, this.usesIds);
  final Map<int, int> input, output;
  final bool usesIds;

  factory HidLayout.parse(Uint8List d) {
    final inBits = <int, int>{}, outBits = <int, int>{};
    var size = 0, count = 0, id = 0, depth = 0, i = 0;
    var usesIds = false;
    final stack = <(int, int, int)>[];
    while (i < d.length) {
      final prefix = d[i];
      if (prefix == 0xFE) throw ProfileException('Long HID items are not supported');
      final n = const [0, 1, 2, 4][prefix & 3];
      if (i + 1 + n > d.length) throw ProfileException('Report descriptor is cut off');
      var value = 0;
      for (var k = 0; k < n; k++) {
        value |= d[i + 1 + k] << (8 * k);
      }
      i += 1 + n;
      switch (prefix & 0xFC) {
        case 0x74:
          size = value;
        case 0x94:
          count = value;
        case 0x84:
          if (value < 1 || value > 255) throw ProfileException('Report ID must be 1 to 255');
          if (!usesIds && (inBits.isNotEmpty || outBits.isNotEmpty)) {
            throw ProfileException('Report ID must come before the first field');
          }
          id = value;
          usesIds = true;
        case 0xA4:
          stack.add((size, count, id));
        case 0xB4:
          if (stack.isEmpty) throw ProfileException('HID Pop without Push');
          (size, count, id) = stack.removeLast();
        case 0x80:
          inBits[id] = (inBits[id] ?? 0) + size * count;
        case 0x90:
          outBits[id] = (outBits[id] ?? 0) + size * count;
        case 0xA0:
          depth++;
        case 0xC0:
          if (--depth < 0) throw ProfileException('Too many End Collection items');
      }
    }
    if (depth != 0) throw ProfileException('A collection is never closed');
    if (inBits.isEmpty) throw ProfileException('Report descriptor has no input report');
    Map<int, int> toBytes(Map<int, int> bits) => bits.map((k, v) {
          if (v % 8 != 0) throw ProfileException('Report $k is not a whole number of bytes');
          return MapEntry(k, v ~/ 8 + (usesIds ? 1 : 0));
        });
    return HidLayout(toBytes(inBits), toBytes(outBits), usesIds);
  }

  bool acceptsInput(List<int> report) =>
      report.isNotEmpty && input[usesIds ? report[0] : 0] == report.length;
}

/// A serial port: any bytes, up to one USB packet at a time.
class SerialLayout extends HidLayout {
  SerialLayout() : super(const {}, const {}, false);
  @override
  bool acceptsInput(List<int> report) => report.isNotEmpty && report.length <= maxReportSize;
}

/// One function of the USB device: HID, or a serial port.
class HidInterface {
  HidInterface.serial()
      : descriptor = Uint8List(0),
        neutral = const [],
        boot = 0,
        pollMs = 0,
        packetSize = maxReportSize,
        outEndpoint = true,
        layout = SerialLayout();

  HidInterface({
    required this.descriptor,
    required this.neutral,
    this.boot = 0,
    this.outEndpoint = false,
    this.pollMs = 8,
    this.packetSize = 64,
  }) : layout = HidLayout.parse(descriptor) {
    if (descriptor.length > maxDescriptorSize) throw ProfileException('Report descriptor is over $maxDescriptorSize bytes');
    if (!const [8, 16, 32, 64].contains(packetSize)) throw ProfileException('Packet size must be 8, 16, 32 or 64');
    if (pollMs < 1 || pollMs > 255) throw ProfileException('Poll interval must be 1 to 255 ms');
    for (final s in [...layout.input.values, ...layout.output.values]) {
      if (s > maxReportSize) throw ProfileException('A report is over $maxReportSize bytes');
    }
    for (final s in layout.input.values) {
      if (s > packetSize) throw ProfileException('A $s-byte report does not fit a $packetSize-byte packet');
    }
    final covered = <int>{};
    for (final r in neutral) {
      if (!layout.acceptsInput(r)) throw ProfileException('Neutral report ${toHex(r)} has the wrong length or ID');
      covered.add(layout.usesIds ? r[0] : 0);
    }
    if (covered.length != layout.input.length) throw ProfileException('Every input report needs a neutral report');
  }

  final Uint8List descriptor;
  final List<Uint8List> neutral;
  final int boot, pollMs, packetSize;
  final bool outEndpoint;
  final HidLayout layout;
  bool get isSerial => layout is SerialLayout;
}

class Profile {
  Profile({
    required this.id,
    required this.name,
    this.description = '',
    required this.vid,
    required this.pid,
    this.release = 0x0100,
    required this.manufacturer,
    required this.product,
    this.serial = '',
    required this.interfaces,
  }) {
    for (final v in [vid, pid, release]) {
      if (v < 0 || v > 0xFFFF) throw ProfileException('VID, PID and release must be 16-bit');
    }
    for (final s in [manufacturer, product, serial]) {
      if (utf8.encode(s).length > maxStringBytes) throw ProfileException('"$s" is over $maxStringBytes bytes');
    }
    if (interfaces.isEmpty) throw ProfileException('A profile needs at least one interface');
    if (interfaces.length > 1 && interfaces.any((i) => i.isSerial)) {
      throw ProfileException('A serial port must be the only interface');
    }
    final outs = interfaces.where((i) => i.outEndpoint).length, ins = interfaces.length;
    if (ins > maxInEndpoints || ins + outs > maxEndpoints) {
      throw ProfileException(
        'Needs $ins IN and $outs OUT endpoints. The chip allows $maxInEndpoints IN and $maxEndpoints in total.',
        tooManyEndpoints: true,
      );
    }
  }

  factory Profile.fromJson(Map<String, dynamic> j) {
    try {
      if (j['schema'] != 1) throw ProfileException('Unknown profile schema version');
      final usb = j['usb'] as Map<String, dynamic>;
      int u16(String key, [String? fallback]) {
        final v = (usb[key] ?? fallback) as String;
        if (!RegExp(r'^0x[0-9a-fA-F]{4}$').hasMatch(v)) throw ProfileException('$key must look like 0x1209');
        return int.parse(v.substring(2), radix: 16);
      }

      return Profile(
        id: j['id'] as String,
        name: j['name'] as String,
        description: j['description'] as String? ?? '',
        vid: u16('vid'),
        pid: u16('pid'),
        release: u16('release', '0x0100'),
        manufacturer: usb['manufacturer'] as String,
        product: usb['product'] as String,
        serial: usb['serial'] as String? ?? '',
        interfaces: [
          for (final i in (j['interfaces'] as List).cast<Map<String, dynamic>>())
            if (i['type'] == 'serial')
              HidInterface.serial()
            else if (i['type'] != 'hid')
              throw ProfileException('Interface type "${i['type']}" is not supported yet')
            else
              HidInterface(
                descriptor: fromHex(i['reportDescriptor'] as String),
                neutral: [for (final n in i['neutralReports'] as List) fromHex(n as String)],
                boot: switch (i['bootProtocol'] ?? 'none') {
                  'none' => 0,
                  'keyboard' => 1,
                  'mouse' => 2,
                  final other => throw ProfileException('Unknown boot protocol "$other"'),
                },
                outEndpoint: i['outEndpoint'] as bool? ?? false,
                pollMs: i['pollIntervalMs'] as int? ?? 8,
                packetSize: i['maxPacketSize'] as int? ?? 64,
              ),
        ],
      );
    } on TypeError {
      throw ProfileException('A required field is missing or has the wrong type');
    } on FormatException catch (e) {
      throw ProfileException(e.message);
    }
  }

  /// Reads the compiled form. This is what the dongle does on PROFILE_SET.
  factory Profile.decode(Uint8List data) {
    try {
      final r = ByteReader(data);
      if (r.u8() != 1) throw ProfileException('Unknown profile format');
      final vid = r.u16(), pid = r.u16(), release = r.u16();
      final strings = [for (var i = 0; i < 3; i++) utf8.decode(r.shortBytes())];
      final count = r.u8();
      final interfaces = <HidInterface>[];
      for (var i = 0; i < count; i++) {
        final kind = r.u8();
        final b = ByteReader(r.bytes(r.u16()));
        if (kind == 2 && b.remaining == 0) {
          interfaces.add(HidInterface.serial());
          continue;
        }
        if (kind != 1) throw ProfileException('Interface kind $kind is not supported');
        final boot = b.u8(), flags = b.u8(), poll = b.u8(), packet = b.u8();
        final descriptor = b.bytes(b.u16());
        final neutralCount = b.u8();
        interfaces.add(HidInterface(
          descriptor: descriptor,
          neutral: [for (var n = 0; n < neutralCount; n++) b.shortBytes()],
          boot: boot,
          outEndpoint: flags & 1 != 0,
          pollMs: poll,
          packetSize: packet,
        ));
        if (b.remaining != 0) throw ProfileException('Unexpected data after an interface');
      }
      if (r.remaining != 0) throw ProfileException('Unexpected data after the profile');
      return Profile(
        id: 'active', name: strings[1], vid: vid, pid: pid, release: release,
        manufacturer: strings[0], product: strings[1], serial: strings[2], interfaces: interfaces,
      );
    } on FormatException catch (e) {
      throw ProfileException(e.message);
    }
  }

  final String id, name, description, manufacturer, product, serial;
  final int vid, pid, release;
  final List<HidInterface> interfaces;

  Uint8List encode() {
    final w = ByteWriter()
      ..u8(1)
      ..u16(vid)
      ..u16(pid)
      ..u16(release)
      ..shortString(manufacturer)
      ..shortString(product)
      ..shortString(serial)
      ..u8(interfaces.length);
    for (final i in interfaces) {
      if (i.isSerial) {
        w
          ..u8(2)
          ..u16(0);
        continue;
      }
      final b = ByteWriter()
        ..u8(i.boot)
        ..u8(i.outEndpoint ? 1 : 0)
        ..u8(i.pollMs)
        ..u8(i.packetSize)
        ..u16(i.descriptor.length)
        ..bytes(i.descriptor)
        ..u8(i.neutral.length);
      i.neutral.forEach(b.shortBytes);
      final body = b.take();
      w
        ..u8(1)
        ..u16(body.length)
        ..bytes(body);
    }
    return w.take();
  }
}
