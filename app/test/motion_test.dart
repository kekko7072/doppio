import 'dart:async';

import 'package:doppio/core/motion.dart';
import 'package:doppio/core/nmea.dart';
import 'package:doppio/device/client.dart';
import 'package:doppio/device/library.dart';
import 'package:doppio/device/phone.dart';
import 'package:doppio/device/sim_dongle.dart';
import 'package:doppio/ui/control_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePhone extends Phone {
  final fixes = StreamController<Fix>.broadcast();
  final moves = StreamController<(double, double)>.broadcast(), tilts = StreamController<(double, double)>.broadcast();
  @override
  bool get isPhone => true;
  @override
  Stream<(double, double)> pointer() => moves.stream;
  @override
  Stream<(double, double)> stick() => tilts.stream;
  @override
  Stream<Fix> position() => fixes.stream;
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

  test('positions become NMEA sentences', () {
    // The example position of the NMEA documentation: 48 07.038 N, 11 31.000 E, 22.4 knots.
    final fix = Fix(
        latitude: 48.1173, longitude: 11.516667, altitude: 545.4, accuracy: 4.5, speed: 11.5236, heading: 84.4,
        time: DateTime.utc(1994, 3, 23, 12, 35, 19));
    final lines = fix.nmea.split('\r\n');
    expect(lines[0], startsWith('\$GPGGA,123519.00,4807.0380,N,01131.0000,E,1,,0.9,545.4,M,,M,,*'));
    expect(lines[1], startsWith('\$GPRMC,123519.00,A,4807.0380,N,01131.0000,E,22.4,84.4,230394,,,A*'));
    expect(lines[2], isEmpty);
    expect(fix.packets.every((p) => p.length <= 64), isTrue);
    expect(String.fromCharCodes(fix.packets.expand((p) => p)), fix.nmea);
    final south = Fix(latitude: -0.99999999, longitude: -179.99999999, time: DateTime.utc(2026));
    expect(south.nmea, contains('0100.0000,S,18000.0000,W'));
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
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: ListenableBuilder(listenable: client, builder: (_, _) => ControlTab(client: client)),
      )));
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

    testWidgets('the position is sent only while sharing', (tester) async {
      await show(tester, 'gps');
      final fix = Fix(latitude: 1, longitude: 2, time: DateTime.utc(2026));
      phone.fixes.add(fix);
      await tester.pump();
      expect(sent(), isEmpty);
      await tester.tap(find.text('Share my position'));
      await tester.pump();
      phone.fixes.add(fix);
      await tester.pump();
      await tester.pump();
      expect(sent(), hasLength(fix.packets.length));
      expect(find.text('1.00000, 2.00000'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump();
      expect(sent(), hasLength(2 * fix.packets.length)); // repeated while standing still
      phone.fixes.addError(StateError('Allow location for Doppio in the settings'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Share my position'), findsOneWidget);
      expect(find.text('Allow location for Doppio in the settings'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(sent(), hasLength(2 * fix.packets.length));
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
