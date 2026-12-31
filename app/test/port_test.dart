import 'dart:io';

import 'package:doppio/device/client.dart';
import 'package:doppio/device/library.dart';
import 'package:doppio/device/sim_dongle.dart';
import 'package:doppio/ui/home_page.dart';
import 'package:doppio/ui/port_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a port in use is explained and another can be picked', (tester) async {
    final results = <int?>[];
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(await askPort(context, suggested: 8766, taken: 8765)),
          child: const Text('ask'),
        ),
      ),
    ));
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    expect(find.text('Port 8765 is in use'), findsOneWidget);
    expect(find.widgetWithText(TextField, '8766'), findsOneWidget);
    for (final bad in ['', '80', '70000', '8765']) {
      await tester.enterText(find.byType(TextField), bad);
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(results, isEmpty, reason: bad);
    }
    await tester.enterText(find.byType(TextField), '9000');
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(results, [9000]);
  });

  testWidgets('the app asks for another port, starts there and remembers it', (tester) async {
    final other = (await tester.runAsync(() => ServerSocket.bind(InternetAddress.anyIPv4, 0)))!;
    SharedPreferences.setMockInitialValues({'agentPort': other.port});
    final library = (await tester.runAsync(Library.load))!;
    final client = DongleClient(SimulatedDongle(enumerationDelay: Duration.zero));
    await tester.runAsync(client.start);
    await tester.pumpWidget(MaterialApp(home: HomePage(client: client, library: library)));

    // Real sockets need real time.
    Future<void> until(Finder f) async {
      for (var i = 0; i < 50 && f.evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(f, findsWidgets);
    }

    await tester.tap(find.text('Agent'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Start MCP server'));
    await until(find.text('Port ${other.port} is in use'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Start'));
    await until(find.textContaining('/mcp'));
    expect(library.agentPort, isNot(other.port));
    expect(find.textContaining(':${library.agentPort}/mcp'), findsWidgets);

    await tester.tap(find.text('Stop and release all keys'));
    await until(find.text('Port ${library.agentPort}'));
    await tester.runAsync(other.close);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(client.disconnect);
  });
}
