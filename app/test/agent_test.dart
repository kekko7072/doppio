import 'dart:convert';
import 'dart:io';

import 'package:doppio/device/agent_server.dart';
import 'package:doppio/device/client.dart';
import 'package:doppio/device/library.dart';
import 'package:doppio/device/sim_dongle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mcp_dart/mcp_dart.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DongleClient dongle;
  late AgentServer server;
  late McpClient client;
  Future<(bool, String)> call(String name, [Map<String, dynamic> args = const {}]) async {
    final r = await client.callTool(CallToolRequest(name: name, arguments: args));
    return (r.isError, (r.content.single as TextContent).text);
  }

  Iterable<String> sent() => dongle.log.where((e) => e.kind == LogKind.sent).map((e) => e.text);

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null; // the test really uses the network stack
    SharedPreferences.setMockInitialValues({});
    final library = await Library.load();
    dongle = DongleClient(SimulatedDongle(enumerationDelay: Duration.zero));
    await dongle.start();
    server = await AgentServer.start(dongle, library, localOnly: true, port: 0);
    client = McpClient(const Implementation(name: 'test', version: '1.0.0'));
    await client.connect(StreamableHttpClientTransport(
      Uri.parse(server.url),
      opts: StreamableHttpClientTransportOptions(requestInit: {
        'headers': {'Authorization': 'Bearer ${server.token}'},
      }),
    ));
  });
  tearDown(() async {
    await client.close();
    await server.stop();
    await dongle.disconnect();
  });

  test('refuses requests without the right key', () async {
    for (final key in [null, 'Bearer wrong', 'Bearer ${server.token}x']) {
      final request = await HttpClient().postUrl(Uri.parse(server.url));
      request.headers.contentType = ContentType.json;
      if (key != null) request.headers.set('Authorization', key);
      request.write(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/list'}));
      expect((await request.close()).statusCode, 403, reason: '$key');
    }
  });

  test('an agent can type, click and use the gamepad', () async {
    expect(await call('type_text', {'text': 'Hi'}), (false, 'Typed 2 characters.'));
    expect(sent(), contains('#0 02 00 0B 00 00 00 00 00'));
    expect(sent().last, '#0 00 00 00 00 00 00 00 00');
    expect((await call('click_mouse')).$1, isFalse);
    expect((await call('gamepad', {'buttons': [1, 16], 'left_x': -1})).$1, isFalse);
    expect(sent(), contains('#0 01 80 00 81 00 00 00'));
  });

  test('errors are explained, not hidden', () async {
    expect((await call('type_text', {'text': 'è'})).$2, contains('cannot type'));
    expect((await call('set_profile', {'id': 'nope'})).$2, contains('Unknown profile'));
    expect((await call('press_keys')).$2, contains('at least one'));
  });

  test('emergency stop interrupts a held key', () async {
    await call('set_profile', {'id': 'keyboard'});
    final clock = Stopwatch()..start();
    final held = call('press_keys', {'keys': ['a'], 'hold_ms': 5000});
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await call('release_all');
    await held;
    expect(clock.elapsedMilliseconds, lessThan(2000));
    expect(sent().last, '#0 00 00 00 00 00 00 00 00');
  });

  test('a port in use is reported, and another one is suggested', () async {
    final taken = Uri.parse(server.url).port;
    await expectLater(
      AgentServer.start(dongle, await Library.load(), localOnly: true, port: taken),
      throwsA(isA<PortInUse>().having((e) => e.port, 'port', taken)),
    );
    final free = await AgentServer.freePortAfter(taken);
    expect(free, isNot(taken));
    final other = await AgentServer.start(dongle, await Library.load(), localOnly: true, port: free);
    expect(Uri.parse(other.url).port, free);
    await other.stop();
  });

  test('the key dies with the server', () async {
    final url = Uri.parse(server.url);
    await server.stop();
    await expectLater(HttpClient().postUrl(url).then((r) => r.close()), throwsA(isA<SocketException>()));
  });
}
