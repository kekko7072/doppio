// Runs the real app on a phone or simulator: flutter test integration_test -d DEVICE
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
    for (final name in ['Mouse', 'Gamepad']) {
      await tester.tap(find.text(name)); // the switch in the top bar
      await settle();
      await tab('Control');
      expect(tester.takeException(), isNull);
    }
    await tab('Agent');
    await tester.tap(find.text('Start MCP server'));
    await settle();
    expect(find.textContaining('/mcp'), findsWidgets);
    await tester.tap(find.byTooltip('Log'));
    await settle();
    expect(find.textContaining('device → host'), findsWidgets);
  });
}
