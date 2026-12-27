import 'dart:async';

import 'package:doppio/core/motion.dart';
import 'package:doppio/device/client.dart';
import 'package:doppio/device/library.dart';
import 'package:doppio/device/phone.dart';
import 'package:doppio/device/sim_dongle.dart';
import 'package:doppio/ui/control_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePhone extends Phone {
  final moves = StreamController<(double, double)>.broadcast(), tilts = StreamController<(double, double)>.broadcast();
  @override
  bool get isPhone => true;
  @override
  Stream<(double, double)> pointer() => moves.stream;
  @override
  Stream<(double, double)> stick() => tilts.stream;
}

void main() {
  test('turning right and up moves the pointer right and up; trembling does nothing', () {
    final (x, y) = Motion.pointer(1, -1, .02);
    expect((x, y), (18, -18));
    expect(Motion.pointer(.01, -.01, .02), (0, 0));
  });

  test('tilt becomes a stick position', () {
    expect(Motion.stick(0, 0, 9.81), (0, 0));
    expect(Motion.stick(-9.81, 0, 0), (1, 0)); // right side down
    expect(Motion.stick(0, 9.81, 0), (0, 1)); // near side down
    expect(Motion.stick(0, 0, 0), (0, 0)); // falling: no gravity to measure
  });

  group('on screen', () {
    late FakePhone phone;
    late DongleClient client;
    Future<void> show(WidgetTester tester, String id) async {
      SharedPreferences.setMockInitialValues({});
      phone = FakePhone();
      Phone.instance = phone;
      final library = (await tester.runAsync(Library.load))!;
      client = DongleClient(SimulatedDongle(enumerationDelay: Duration.zero));
      await client.setProfile(library.builtIn.firstWhere((p) => p.id == id));
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ControlTab(client: client))));
      await tester.pump(const Duration(milliseconds: 10));
      client.clearLog();
    }

    Iterable<String> sent() => client.log.where((e) => e.kind == LogKind.sent).map((e) => e.text);
    tearDown(() => Phone.instance = const Phone());

    testWidgets('the pointer follows the phone only while the button is held', (tester) async {
      await show(tester, 'mouse');
      final finger = await tester.startGesture(tester.getCenter(find.text('Hold and point with the phone')));
      phone.moves.add((5, -3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(sent(), ['#0 00 05 FD 00']);
      await finger.up();
      phone.moves.add((50, 50));
      await tester.pump(const Duration(milliseconds: 30));
      expect(sent(), hasLength(1));
      await client.disconnect();
    });

    testWidgets('leaving the gamepad while steering centres the stick', (tester) async {
      await show(tester, 'gamepad');
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pump();
      phone.tilts.add((1, 0));
      await tester.pump();
      expect(sent().last, '#0 00 00 00 7F 00 00 00');
      await tester.pumpWidget(const SizedBox());
      expect(sent().last, '#0 00 00 00 00 00 00 00');
      await client.disconnect();
    });
  });
}
