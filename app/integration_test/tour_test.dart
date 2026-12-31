// Runs the real app on a phone or simulator: flutter test integration_test -d DEVICE
// On an iOS simulator, first allow the camera: xcrun simctl privacy DEVICE grant camera io.vezz.doppio
import 'package:doppio/device/library.dart';
import 'package:doppio/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('every device and tab works with the simulated dongle', (tester) async {
    Future<void> settle() => tester.pump(const Duration(milliseconds: 1500));
    Future<void> tab(String name) async {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(name)));
      await settle();
    }

    await tester.pumpWidget(DoppioApp(library: await Library.load()));
    await settle();
    await tester.tap(find.text('Try without hardware'));
    await settle();
    expect(find.text('Ready'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Hi');
    await tester.tap(find.text('Type it'));
    await settle();
    await tester.tap(find.byTooltip('Scan a code'));
    await settle();
    expect(find.text('Scan a code'), findsOneWidget);
    await tester.pageBack();
    await settle();

    await tester.tap(find.text('Mouse'));
    await settle();
    expect(find.text('Trackpad'), findsOneWidget);
    await tab('Sequences');
    await tester.tap(find.text('Record'));
    await settle();
    await tab('Control');
    await tester.drag(find.text('Trackpad'), const Offset(40, 20));
    await settle();
    await tab('Sequences');
    await tester.tap(find.textContaining('Stop recording'));
    await settle();
    expect(find.text('Sequence 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Play Sequence 1'));
    await settle();
    await tester.tap(find.byTooltip('Delete Sequence 1'));
    await settle();

    await tab('Control');
    await tester.tap(find.text('Gamepad'));
    await settle();
    expect(find.text('Left stick'), findsOneWidget);
    await tester.ensureVisible(find.text('Steer by tilting the phone'));
    await tester.tap(find.text('Steer by tilting the phone'));
    await settle();
    await tester.tap(find.text('Steer by tilting the phone'));
    await settle();
    await tester.tap(find.text('GPS'));
    await settle();
    expect(find.text('Share my position'), findsOneWidget);
    await tester.tap(find.byTooltip('More devices'));
    await settle();
    expect(find.text('Devices'), findsOneWidget);
    await tester.pageBack();
    await settle();
    expect(tester.takeException(), isNull);

    await tab('Agent');
    await tester.tap(find.text('Start MCP server'));
    await settle();
    if (find.textContaining('is in use').evaluate().isNotEmpty) {
      await tester.tap(find.text('Start')); // a simulator shares the computer's ports: take the suggested one
      await settle();
    }
    expect(find.textContaining('/mcp'), findsWidgets);
    await tester.tap(find.byTooltip('Log'));
    await settle();
    expect(find.textContaining('device → host'), findsWidgets);
  });
}
