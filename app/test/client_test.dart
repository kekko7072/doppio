import 'dart:convert';
import 'dart:io';

import 'package:doppio/core/macro.dart';
import 'package:doppio/core/profile.dart';
import 'package:doppio/core/protocol.dart';
import 'package:doppio/device/client.dart';
import 'package:doppio/device/sim_dongle.dart';
import 'package:flutter_test/flutter_test.dart';

Profile load(String id) =>
    Profile.fromJson(jsonDecode(File('../profiles/$id.json').readAsStringSync()) as Map<String, dynamic>);

Future<void> settle([int ms = 5]) => Future<void>.delayed(Duration(milliseconds: ms));
const a = [0, 0, 4, 0, 0, 0, 0, 0], none = [0, 0, 0, 0, 0, 0, 0, 0], caps = [0, 0, 0x39, 0, 0, 0, 0, 0];

void main() {
  late DongleClient c;
  Iterable<String> of(LogKind k) => c.log.where((e) => e.kind == k).map((e) => e.text);

  setUp(() async {
    c = DongleClient(SimulatedDongle(enumerationDelay: Duration.zero));
    await c.start();
    await c.setProfile(load('keyboard'));
    await settle();
  });
  tearDown(() => c.disconnect());

  test('reaches configured and logs reports', () async {
    expect(c.usb, UsbState.configured);
    c.input(a);
    await settle();
    expect(of(LogKind.sent).last, '#0 00 00 04 00 00 00 00 00');
  });

  test('host answers Caps Lock with an LED report', () async {
    c
      ..input(caps)
      ..input(caps)
      ..input(none);
    await settle();
    expect(c.hostReports[0], [0x02]);
    c.input(caps);
    await settle();
    expect(c.hostReports[0], [0x00]);
  });

  test('refuses reports that do not fit the profile', () async {
    c.input([1, 2]);
    await settle();
    expect(of(LogKind.error).single, Status.badReport.message);
  });

  test('records and replays with the recorded timing', () async {
    c.startRecording();
    c.input(a);
    await settle(60);
    c.input(none);
    final m = c.stopRecording('m')!;
    expect(m.steps[1].delayUs, greaterThanOrEqualTo(55000));
    await settle(); // let the last live report arrive before counting
    c.clearLog();
    final clock = Stopwatch()..start();
    await c.play(m);
    expect(c.playingSlot, 0);
    while (c.playingSlot != null) {
      await settle(2);
    }
    expect(clock.elapsedMilliseconds, greaterThanOrEqualTo(55));
    expect(of(LogKind.sent).take(2), ['#0 00 00 04 00 00 00 00 00', '#0 00 00 00 00 00 00 00 00']);
  });

  test('stopping a looping macro releases the keys', () async {
    await c.play(Macro(name: 'm', profileId: 'keyboard', steps: [MacroStep(1000, 0, a)]), repeat: 0);
    await settle(20);
    await c.stopMacro();
    expect(c.playingSlot, isNull);
    expect(of(LogKind.sent).last, '#0 00 00 00 00 00 00 00 00');
    final count = c.log.length;
    await settle(20);
    expect(c.log.length, count, reason: 'nothing may be sent after stop');
  });

  test('a macro from another profile is refused', () {
    final m = Macro(name: 'm', profileId: 'mouse', steps: [MacroStep(0, 0, [0, 0, 0, 0])]);
    expect(c.play(m), throwsA(isA<DongleException>()));
  });

  test('disconnect releases keys, stops macros and fails later commands', () async {
    c.input(a);
    await c.play(Macro(name: 'm', profileId: 'keyboard', steps: [MacroStep(1000, 0, a)]), repeat: 0);
    await c.disconnect();
    await settle();
    expect(c.connected, isFalse);
    expect(of(LogKind.sent).last, '#0 00 00 00 00 00 00 00 00');
    expect(c.releaseAll(), throwsA(isA<DongleException>()));
  });

  test('switching profile detaches from USB first', () async {
    c.clearLog();
    await c.setProfile(load('gamepad'));
    await settle();
    expect(of(LogKind.info), ['USB detached', 'Profile "Gamepad" active', 'USB configured']);
  });
}
