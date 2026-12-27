import 'dart:typed_data';

import 'bytes.dart';
import 'protocol.dart';

class MacroStep {
  MacroStep(this.delayUs, this.interface, List<int> report) : report = Uint8List.fromList(report);
  final int delayUs, interface;
  final Uint8List report;
}

class Macro {
  Macro({required this.name, required this.profileId, required this.steps});

  factory Macro.fromJson(Map<String, dynamic> j) => Macro(
        name: j['name'] as String,
        profileId: j['profile'] as String,
        steps: [
          for (final s in (j['steps'] as List).cast<Map<String, dynamic>>())
            MacroStep(s['delayUs'] as int, s['interface'] as int, fromHex(s['report'] as String)),
        ],
      );

  final String name, profileId;
  final List<MacroStep> steps;

  Duration get duration => Duration(microseconds: steps.fold(0, (sum, s) => sum + s.delayUs));

  Map<String, dynamic> toJson() => {
        'name': name,
        'profile': profileId,
        'steps': [
          for (final s in steps)
            {'delayUs': s.delayUs, 'interface': s.interface, 'report': toHex(s.report, '')},
        ],
      };

  /// MACRO_SET payload.
  Uint8List encode(int slot) {
    if (steps.isEmpty || steps.length > 0xFFFF) throw const FormatException('A macro needs 1 to 65535 steps');
    final w = ByteWriter()
      ..u8(slot)
      ..u16(steps.length);
    for (final s in steps) {
      w
        ..u32(s.delayUs)
        ..u8(s.interface)
        ..shortBytes(s.report);
    }
    final out = w.take();
    if (out.length > maxPayload) throw const FormatException('This macro is too long for the dongle');
    return out;
  }

  static (int slot, List<MacroStep> steps) decode(Uint8List payload) {
    final r = ByteReader(payload);
    final slot = r.u8(), count = r.u16();
    final steps = [for (var i = 0; i < count; i++) MacroStep(r.u32(), r.u8(), r.shortBytes())];
    if (count == 0 || r.remaining != 0) throw const FormatException('Bad macro');
    return (slot, steps);
  }
}

/// Turns live reports into macro steps. The first step always starts at zero.
class MacroRecorder {
  MacroRecorder(this._nowUs);
  final int Function() _nowUs;
  final steps = <MacroStep>[];
  int? _last;

  void add(int interface, List<int> report) {
    final now = _nowUs();
    steps.add(MacroStep(_last == null ? 0 : now - _last!, interface, report));
    _last = now;
  }
}
