import 'package:doppio/core/agent_access.dart';
import 'package:doppio/device/client.dart';
import 'package:doppio/device/sim_dongle.dart';
import 'package:doppio/ui/dongle_agent_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Wi-Fi settings are checked and encoded', () {
    expect(DongleAgent.join('ab', 'password'), [1, 2, 0x61, 0x62, 8, ...'password'.codeUnits]);
    expect(DongleAgent.join('ab', ''), [1, 2, 0x61, 0x62, 0]);
    for (final (name, password) in [('', ''), ('x' * 33, ''), ('ab', 'short'), ('ab', 'x' * 64)]) {
      expect(() => DongleAgent.join(name, password), throwsFormatException);
    }
  });

  Future<DongleClient> show(WidgetTester tester, {required bool hasServer}) async {
    final client = DongleClient(SimulatedDongle(enumerationDelay: Duration.zero, hasAgentServer: hasServer));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: DongleAgentCard(client: client))),
    ));
    await tester.pumpAndSettle();
    return client;
  }

  testWidgets('turn the server in the dongle on and off', (tester) async {
    final client = await show(tester, hasServer: true);
    await tester.enterText(find.byType(TextField).first, 'home');
    await tester.enterText(find.byType(TextField).last, 'password');
    await tester.tap(find.text('Turn on in the dongle'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('http://192.0.2.1/mcp'), findsOneWidget);
    await tester.ensureVisible(find.text('Turn off and forget the network'));
    await tester.tap(find.text('Turn off and forget the network'));
    await tester.pumpAndSettle();
    expect(find.text('Turn on in the dongle'), findsOneWidget);
    await client.disconnect();
  });

  testWidgets('nothing is offered when the dongle has no server', (tester) async {
    final client = await show(tester, hasServer: false);
    expect(find.byType(Text), findsNothing);
    await client.disconnect();
  });
}
