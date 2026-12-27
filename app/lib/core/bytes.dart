import 'dart:convert';
import 'dart:typed_data';

String toHex(Iterable<int> bytes, [String separator = ' ']) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(separator).toUpperCase();

Uint8List fromHex(String text) {
  final clean = text.replaceAll(RegExp(r'0x|[\s,]', caseSensitive: false), '');
  if (clean.length.isOdd || !RegExp(r'^[0-9a-fA-F]*$').hasMatch(clean)) {
    throw const FormatException('Not a valid list of hex bytes');
  }
  return Uint8List.fromList([
    for (var i = 0; i < clean.length; i += 2) int.parse(clean.substring(i, i + 2), radix: 16),
  ]);
}

/// Little-endian writer.
class ByteWriter {
  final _b = BytesBuilder();
  void u8(int v) => _b.addByte(v & 0xFF);
  void u16(int v) {
    u8(v);
    u8(v >> 8);
  }

  void u32(int v) {
    u16(v);
    u16(v >> 16);
  }

  void bytes(List<int> v) => _b.add(v);
  void shortBytes(List<int> v) {
    u8(v.length);
    bytes(v);
  }

  void shortString(String v) => shortBytes(utf8.encode(v));
  Uint8List take() => _b.takeBytes();
}

/// Little-endian reader. Throws [FormatException] when data runs out.
class ByteReader {
  ByteReader(this._d);
  final Uint8List _d;
  int _i = 0;
  int get remaining => _d.length - _i;

  Uint8List bytes(int n) {
    if (n > remaining) throw const FormatException('Unexpected end of data');
    final out = Uint8List.fromList(_d.sublist(_i, _i + n));
    _i += n;
    return out;
  }

  int u8() => bytes(1)[0];
  int u16() => u8() | u8() << 8;
  int u32() => u16() | u16() << 16;
  Uint8List shortBytes() => bytes(u8());
  Uint8List rest() => bytes(remaining);
}
