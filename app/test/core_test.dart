import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:doppio/core/bytes.dart';
import 'package:doppio/core/keymap.dart';
import 'package:doppio/core/macro.dart';
import 'package:doppio/core/profile.dart';
import 'package:doppio/core/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
Map<String, dynamic> keyboardJson() => json('../profiles/keyboard.json');
String hex(List<int> b) => toHex(b, '').toLowerCase();

Matcher rejects(String text) =>
    throwsA(isA<ProfileException>().having((e) => e.message, 'message', contains(text)));

Profile withInterface(void Function(Map<String, dynamic>) change) {
  final j = keyboardJson();
  change((j['interfaces'] as List).first as Map<String, dynamic>);
  return Profile.fromJson(j);
}

void main() {
  final vectors = json('../protocol/vectors.json');

  group('shared vectors', () {
    test('frames', () {
      for (final v in (vectors['frames'] as List).cast<Map<String, dynamic>>()) {
        final f = Frame(v['type'] as int, v['seq'] as int, fromHex(v['payload'] as String));
        expect(hex(f.encode()), v['encoded'], reason: v['name'] as String);
        final back = Frame.decode(fromHex(v['encoded'] as String));
        expect((back.type, back.seq, hex(back.payload)), (f.type, f.seq, v['payload']));
      }
    });
    test('fragments', () {
      for (final v in (vectors['fragments'] as List).cast<Map<String, dynamic>>()) {
        final parts = fragment(fromHex(v['frame'] as String), v['size'] as int);
        expect(parts.map(hex), v['parts']);
      }
    });
    test('macro', () {
      final v = vectors['macro'] as Map<String, dynamic>;
      final m = Macro.fromJson({'name': 'm', 'profile': 'keyboard', 'steps': v['steps']});
      expect(hex(m.encode(v['slot'] as int)), v['encoded']);
      final (slot, steps) = Macro.decode(fromHex(v['encoded'] as String));
      expect((slot, steps.length, steps[1].delayUs), (0, 2, 12000));
    });
    test('profiles', () {
      (vectors['profiles'] as Map<String, dynamic>).forEach((id, encoded) {
        final p = Profile.fromJson(json('../profiles/$id.json'));
        expect(hex(p.encode()), encoded, reason: id);
        expect(hex(Profile.decode(fromHex(encoded as String)).encode()), encoded);
      });
    });
  });

  group('fragmentation', () {
    final frame = Uint8List.fromList(List.generate(2000, (i) => i & 0xFF));
    test('survives a counter wrap', () {
      final rx = Reassembler();
      Uint8List? out;
      for (final p in fragment(frame, 20)) {
        out = rx.add(p);
      }
      expect(out, frame);
    });
    test('drops a frame with a gap, then recovers', () {
      final rx = Reassembler();
      final parts = fragment(frame, 100)..removeAt(3);
      expect(parts.map(rx.add).whereType<Uint8List>(), isEmpty);
      expect(fragment(frame, 100).map(rx.add).whereType<Uint8List>().single, frame);
    });
    test('refuses endless frames', () {
      final rx = Reassembler();
      rx.add(Uint8List.fromList([0x80, 1]));
      for (var i = 1; i < 200; i++) {
        expect(rx.add(Uint8List.fromList([i & 0x3F, ...List.filled(500, 0)])), isNull);
      }
      expect(rx.add(Uint8List.fromList([0x40 | (200 & 0x3F), 0])), isNull);
    });
    test('length mismatch is an error', () {
      expect(() => Frame.decode(fromHex('01 01 05 00')), throwsFormatException);
    });
  });

  group('profile validation', () {
    test('bundled copies match profiles/ and never use a real vendor ID', () {
      for (final id in ['keyboard', 'mouse', 'gamepad', 'gps']) {
        expect(File('assets/profiles/$id.json').readAsStringSync(), File('../profiles/$id.json').readAsStringSync());
        expect(Profile.fromJson(json('../profiles/$id.json')).vid, 0x1209);
      }
    });
    test('layouts', () {
      HidLayout l(String id) => Profile.fromJson(json('../profiles/$id.json')).interfaces.single.layout;
      expect([l('keyboard').input, l('keyboard').output], [{0: 8}, {0: 1}]);
      expect([l('mouse').input, l('gamepad').input], [{0: 4}, {0: 7}]);
    });
    test('too many IN endpoints', () {
      final j = keyboardJson();
      j['interfaces'] = List.filled(5, (j['interfaces'] as List).first);
      expect(() => Profile.fromJson(j), rejects('5 IN'));
    });
    test('too many endpoints in total', () {
      final j = keyboardJson();
      final face = {...(j['interfaces'] as List).first as Map<String, dynamic>, 'outEndpoint': true};
      j['interfaces'] = List.filled(4, face);
      expect(() => Profile.fromJson(j), rejects('4 OUT'));
      j['interfaces'] = List.filled(3, face);
      expect(Profile.fromJson(j).interfaces, hasLength(3));
    });
    test('broken descriptors', () {
      expect(() => withInterface((i) => i['reportDescriptor'] = '05'), rejects('cut off'));
      expect(() => withInterface((i) => i['reportDescriptor'] = 'A1 01 75 08 95 01 81 02'), rejects('never closed'));
      expect(() => withInterface((i) => i['reportDescriptor'] = 'C0'), rejects('End Collection'));
      expect(() => withInterface((i) => i['reportDescriptor'] = 'A1 01 75 03 95 01 81 02 C0'), rejects('whole number'));
      expect(() => withInterface((i) => i['reportDescriptor'] = 'zz'), rejects('hex'));
    });
    test('report and packet sizes', () {
      expect(() => withInterface((i) => i['reportDescriptor'] = 'A1 01 75 08 95 41 81 02 C0'), rejects('over 64'));
      expect(() => withInterface((i) => i['reportDescriptor'] = 'A1 01 75 08 95 10 81 02 C0'), rejects('does not fit'));
      expect(() => withInterface((i) => i['neutralReports'] = ['00']), rejects('wrong length'));
      expect(() => withInterface((i) => i['neutralReports'] = <String>[]), rejects('neutral report'));
    });
    test('report IDs count towards the size', () {
      final p = withInterface((i) {
        i['reportDescriptor'] = 'A1 01 85 01 75 08 95 02 81 02 85 02 95 03 81 02 C0';
        i['neutralReports'] = ['01 00 00', '02 00 00 00'];
      });
      expect(p.interfaces.single.layout.input, {1: 3, 2: 4});
      expect(p.interfaces.single.layout.acceptsInput([2, 0, 0]), isFalse);
    });
    test('a serial port takes any bytes and stands alone', () {
      final p = Profile.fromJson(json('../profiles/gps.json'));
      expect([for (final n in [0, 1, 64, 65]) p.interfaces.single.layout.acceptsInput(List.filled(n, 0))], [false, true, true, false]);
      final j = keyboardJson();
      j['interfaces'] = [...j['interfaces'] as List, {'type': 'serial'}];
      expect(() => Profile.fromJson(j), rejects('only interface'));
    });
    test('missing fields and unknown types', () {
      expect(() => Profile.fromJson({'schema': 1}), rejects('missing'));
      expect(() => withInterface((i) => i['type'] = 'midi'), rejects('midi'));
    });
    test('truncated binary profiles never crash', () {
      final full = Profile.fromJson(keyboardJson()).encode();
      for (var n = 0; n < full.length; n++) {
        expect(() => Profile.decode(full.sublist(0, n)), throwsA(isA<ProfileException>()), reason: '$n bytes');
      }
    });
  });

  test('recorder starts at zero and keeps gaps', () {
    var now = 5000;
    final r = MacroRecorder(() => now)..add(0, [1]);
    now = 17000;
    r.add(0, [0]);
    expect(r.steps.map((s) => s.delayUs), [0, 12000]);
  });

  test('US keymap', () {
    expect(keyFor('a'), (0, 0x04));
    expect(keyFor('Z'), (Mod.shift, 0x1D));
    expect(keyFor('0'), (0, 0x27));
    expect(keyFor('#'), (Mod.shift, 0x20));
    expect(keyFor('?'), (Mod.shift, 0x38));
    expect(keyFor('~'), (Mod.shift, 0x35));
    expect(keyFor('é'), isNull);
    for (var c = 0x20; c < 0x7F; c++) {
      expect(keyFor(String.fromCharCode(c)), isNotNull, reason: String.fromCharCode(c));
    }
    final keys = {for (var c = 0x20; c < 0x7F; c++) keyFor(String.fromCharCode(c))};
    expect(keys, hasLength(0x7F - 0x20), reason: 'every character needs its own key');
  });
}
