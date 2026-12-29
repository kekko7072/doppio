import 'package:doppio/device/client.dart';
import 'package:doppio/device/library.dart';
import 'package:doppio/main.dart';
import 'package:doppio/ui/control_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('full tour with the simulated dongle', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final library = (await tester.runAsync(Library.load))!;
    await tester.pumpWidget(DoppioApp(library: library));
    expect(find.text('The universal USB'), findsOneWidget);

    await tester.tap(find.text('Try without hardware'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ready'), findsOneWidget);
    for (final label in ['Left', 'Up', 'Down', 'Right', 'Win / Cmd']) {
      expect(find.text(label), findsOneWidget);
    }

    Future<void> checkDirection(DongleClient client, String label, String pressed, String released) async {
      final before = client.log.length;
      await tester.tap(find.text(label));
      await tester.pump();
      final reports = client.log.skip(before).where((entry) => entry.kind == LogKind.sent).map((entry) => entry.text);
      expect(reports, [pressed, released]);
    }

    final keyboard = tester.widget<KeyboardPanel>(find.byType(KeyboardPanel)).client;
    await checkDirection(keyboard, 'Left', '#0 00 00 50 00 00 00 00 00', '#0 00 00 00 00 00 00 00 00');

    Future<void> tab(String name) async {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(name)));
      await tester.pump(const Duration(seconds: 1));
    }

    await tab('Sequences');
    await tester.tap(find.text('Record'));
    await tester.pump();
    await tab('Control');
    await tester.enterText(find.byType(TextField), 'Hi');
    await tester.tap(find.text('Type it'));
    await tester.pump(const Duration(milliseconds: 15));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 15));
    }
    await tab('Sequences');
    await tester.tap(find.textContaining('Stop recording'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(library.macros.single.steps, hasLength(4));

    await tab('Control');
    for (final name in ['Mouse', 'Gamepad']) {
      await tester.tap(find.text(name)); // the switch in the top bar
      await tester.pump(const Duration(seconds: 1));
      await tab('Control');
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Left stick'), findsOneWidget);
    for (final direction in ['Left', 'Up', 'Down', 'Right']) {
      expect(find.text(direction), findsOneWidget);
    }
    final gamepad = tester.widget<GamepadPanel>(find.byType(GamepadPanel)).client;
    await checkDirection(gamepad, 'Right', '#0 00 00 03 00 00 00 00', '#0 00 00 00 00 00 00 00');
    await tester.tap(find.byTooltip('Log'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('device → host'), findsWidgets);

    await tester.tap(find.byType(BackButton).last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Try without hardware'), findsOneWidget);
  });

  test('custom profiles are checked, stored and reloaded', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final lib = await Library.load();
    const good = '{"schema":1,"id":"knob","name":"Knob","usb":{"vid":"0x1209","pid":"0x0004",'
        '"manufacturer":"me","product":"Knob"},"interfaces":[{"type":"hid",'
        '"reportDescriptor":"05 01 09 08 A1 01 75 08 95 01 81 02 C0","neutralReports":["00"]}]}';
    await lib.addProfile(good);
    expect((await Library.load()).custom.single.name, 'Knob');
    expect(() => lib.addProfile(good.replaceFirst('knob', 'mouse')), throwsException);
    expect(() => lib.addProfile('nope'), throwsException);
  });
}
