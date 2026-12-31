import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:mcp_dart/mcp_dart.dart';

import '../core/agent_access.dart';
import '../core/bytes.dart';
import '../core/keymap.dart';
import '../core/macro.dart';
import 'client.dart';
import 'library.dart';

/// Another program already uses the port the MCP server asked for.
class PortInUse implements Exception {
  const PortInUse(this.port);
  final int port;

  @override
  String toString() => 'Port $port is in use';
}

/// Lets an AI agent on the same network use the connected dongle through MCP.
/// The phone or computer running the app is the server; nothing goes through a cloud.
class AgentServer {
  AgentServer._(this._client, this._library, this._http, this.token, this._hosts);

  static const defaultPort = 8765;
  final DongleClient _client;
  final Library _library;
  final StreamableMcpServer _http;
  final List<String> _hosts;

  /// New for every start, so an old key stops working when the server stops.
  final String token;
  Future<void> _queue = Future.value();

  String get url => 'http://${_hosts.first}:${_http.boundPort}/mcp';

  AgentAccess get access => AgentAccess(url, token);

  static Future<AgentServer> start(
    DongleClient client,
    Library library, {
    bool localOnly = false,
    int port = defaultPort,
  }) async {
    final random = Random.secure();
    final token = base64Url.encode(List.generate(24, (_) => random.nextInt(256)));
    final hosts = localOnly ? ['127.0.0.1'] : await _addresses();
    if (hosts.isEmpty) throw StateError('Connect this device to Wi-Fi first');
    final expected = utf8.encode('Bearer $token');
    late final AgentServer self;
    final http = StreamableMcpServer(
      serverFactory: (_) => self._build(),
      host: localOnly ? '127.0.0.1' : '0.0.0.0',
      port: port,
      allowedHosts: {...hosts, 'localhost', '127.0.0.1'},
      enableJsonResponse: true,
      authenticator: (request) =>
          _same(utf8.encode(request.headers.value(HttpHeaders.authorizationHeader) ?? ''), expected),
    );
    self = AgentServer._(client, library, http, token, hosts);
    try {
      await http.start();
    } on SocketException catch (e) {
      // "Address already in use" on Apple systems, Linux and Android, and Windows.
      // Dart has its own message, without a code, when this same process holds the port.
      final os = e.osError;
      if (const [48, 98, 10048].contains(os?.errorCode) || (os?.message.contains('shared flag') ?? false)) {
        throw PortInUse(port);
      }
      rethrow;
    }
    return self;
  }

  Future<void> stop() async {
    await _http.stop();
    if (!_client.connected) return;
    await _client.stopMacro();
    await _client.releaseAll();
  }

  /// The first free port after [taken], to suggest to the user.
  static Future<int> freePortAfter(int taken) async {
    for (var port = taken + 1; port <= min(taken + 50, 65535); port++) {
      try {
        await (await ServerSocket.bind(InternetAddress.anyIPv4, port)).close();
        return port;
      } on SocketException {
        continue;
      }
    }
    final any = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    final port = any.port;
    await any.close();
    return port;
  }

  static Future<List<String>> _addresses() async {
    final all = [
      for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
        for (final a in i.addresses)
          if (!a.isLoopback && !a.isLinkLocal) (i.name, a.address),
    ];
    // Wi-Fi and Ethernet first: mobile and VPN addresses are rarely reachable.
    int rank((String, String) x) => RegExp(r'^(en|wlan|eth|wi-?fi|ethernet)', caseSensitive: false).hasMatch(x.$1) ? 0 : 1;
    all.sort((a, b) => rank(a) - rank(b));
    return [for (final a in all) a.$2];
  }

  /// Compares in constant time, so response timing reveals nothing about the key.
  static bool _same(List<int> a, List<int> b) {
    var diff = a.length ^ b.length;
    for (var i = 0; i < a.length && i < b.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// One action at a time: two sequences must never mix on the same USB device.
  Future<T> _exclusive<T>(Future<T> Function() work) {
    final job = _queue.then((_) => work());
    _queue = job.then((_) {}, onError: (_) {});
    return job;
  }

  Future<void> _use(String id) async {
    if (_client.profile?.id == id) return;
    final p = [..._library.builtIn, ..._library.custom].where((p) => p.id == id).firstOrNull;
    if (p == null) throw DongleException('Unknown profile "$id"');
    await _client.setProfile(p);
    await _client.waitFor(() => _client.ready, const Duration(seconds: 10));
  }

  McpServer _build() {
    final server = McpServer(
      const Implementation(name: 'doppio', version: '0.6.0'),
      options: const McpServerOptions(
        instructions: 'Doppio is a physical USB device plugged into a host computer. These tools press real keys '
            'and move a real pointer on that host, and you cannot see its screen here. Switching profile unplugs '
            'and replugs the device. Call release_all if anything goes wrong. Only act on machines the user owns '
            'or may test, and confirm before anything destructive.',
      ),
    );

    void tool(
      String name,
      String description,
      Map<String, JsonSchema> properties,
      List<String> required,
      Future<Object> Function(Map<String, dynamic> a) run, {
      bool readOnly = false,
    }) {
      server.registerTool(
        name,
        description: description,
        inputSchema: JsonSchema.object(properties: properties, required: required),
        annotations: ToolAnnotations(readOnlyHint: readOnly, destructiveHint: !readOnly, openWorldHint: !readOnly),
        callback: (args, _) async {
          try {
            final out = await run(args);
            return CallToolResult(content: [TextContent(text: out is String ? out : jsonEncode(out))]);
          } on Exception catch (e) {
            final text = e is FormatException ? e.message : '$e';
            return CallToolResult(content: [TextContent(text: text)], isError: true);
          }
        },
      );
    }

    MacroStep step(List<int> report, [num delayMs = 0, int interface = 0]) =>
        MacroStep((delayMs * 1000).round(), interface, report);
    int i8(num v) => v.round() & 0xFF;

    tool('get_status', 'USB state, active profile, last report from the host, and available profiles.', {}, [], (_) async => {
          'connected': _client.connected,
          'usb': _client.usb.name,
          'activeProfile': _client.profile?.id,
          'hostReports': {for (final r in _client.hostReports.entries) '${r.key}': toHex(r.value, '')},
          'profiles': [
            for (final p in [..._library.builtIn, ..._library.custom])
              {'id': p.id, 'name': p.name, 'description': p.description},
          ],
        }, readOnly: true);

    tool('get_log', 'Recent USB traffic and errors.', {'limit': JsonSchema.integer(minimum: 1, maximum: 500)}, [], (a) async {
      final log = _client.log, n = (a['limit'] as num? ?? 50).toInt();
      return [
        for (final e in log.skip(max(0, log.length - n)))
          {'time': e.time.toIso8601String(), 'kind': e.kind.name, 'text': e.text},
      ];
    }, readOnly: true);

    tool('set_profile', 'Become a different USB device. The host sees an unplug and a replug.',
        {'id': JsonSchema.string()}, ['id'], (a) => _exclusive(() async {
              await _use(a['id'] as String);
              return 'The host now sees "${_client.profile!.name}".';
            }));

    tool('type_text', 'Type text on the host as a keyboard. US layout only.', {
      'text': JsonSchema.string(minLength: 1, maxLength: 500),
      'interval_ms': JsonSchema.number(minimum: 2, maximum: 500),
    }, ['text'], (a) => _exclusive(() async {
          final chars = (a['text'] as String).split(''), gap = a['interval_ms'] as num? ?? 12;
          final bad = chars.where((c) => keyFor(c) == null).toSet();
          if (bad.isNotEmpty) throw DongleException('A US keyboard cannot type: ${bad.join(' ')}');
          await _use('keyboard');
          await _client.playToEnd([
            for (final (mod, key) in chars.map((c) => keyFor(c)!)) ...[
              step(keyboardReport(mod, [key]), gap),
              step(keyboardReport(), gap),
            ],
          ]);
          return 'Typed ${chars.length} characters.';
        }));

    const mods = {'ctrl': Mod.ctrl, 'shift': Mod.shift, 'alt': Mod.alt, 'gui': Mod.gui};
    tool('press_keys', 'Press a key combination and release it. Keys: single characters, or ${namedKeys.keys.join(', ')}.', {
      'keys': JsonSchema.array(items: JsonSchema.string(), maxItems: 6),
      'modifiers': JsonSchema.array(items: JsonSchema.string(enumValues: mods.keys.toList())),
      'hold_ms': JsonSchema.number(minimum: 1, maximum: 10000),
    }, [], (a) => _exclusive(() async {
          var mod = 0;
          for (final m in a['modifiers'] as List? ?? const []) {
            mod |= mods[m]!;
          }
          final keys = <int>[];
          for (final k in (a['keys'] as List? ?? const []).cast<String>()) {
            final named = namedKeys[k.toLowerCase()], found = named == null ? keyFor(k) : (0, named);
            if (found == null) throw DongleException('Unknown key "$k"');
            mod |= found.$1;
            keys.add(found.$2);
          }
          if (mod == 0 && keys.isEmpty) throw DongleException('Give at least one key or modifier');
          await _use('keyboard');
          await _client.playToEnd([step(keyboardReport(mod, keys)), step(keyboardReport(), a['hold_ms'] as num? ?? 40)]);
          return 'Pressed and released.';
        }));

    tool('move_mouse', 'Move the pointer by a relative distance and/or scroll (positive scrolls up).', {
      'dx': JsonSchema.integer(minimum: -5000, maximum: 5000),
      'dy': JsonSchema.integer(minimum: -5000, maximum: 5000),
      'wheel': JsonSchema.integer(minimum: -100, maximum: 100),
    }, [], (a) => _exclusive(() async {
          final dx = a['dx'] as num? ?? 0, dy = a['dy'] as num? ?? 0, wheel = a['wheel'] as num? ?? 0;
          await _use('mouse');
          final n = max(1, (max(dx.abs(), dy.abs()) / 100).ceil());
          int part(num v, int i) => (v * (i + 1) / n).round() - (v * i / n).round();
          await _client.playToEnd([
            for (var i = 0; i < n; i++) step([0, i8(part(dx, i)), i8(part(dy, i)), i == 0 ? i8(wheel) : 0], 4),
          ]);
          return 'Moved.';
        }));

    const buttons = {'left': 1, 'right': 2, 'middle': 4};
    tool('click_mouse', 'Click a mouse button at the current pointer position.', {
      'button': JsonSchema.string(enumValues: buttons.keys.toList()),
      'count': JsonSchema.integer(minimum: 1, maximum: 3),
    }, [], (a) => _exclusive(() async {
          await _use('mouse');
          await _client.playToEnd([
            for (var i = 0; i < (a['count'] as num? ?? 1); i++) ...[
              step([buttons[a['button'] ?? 'left']!, 0, 0, 0], 40),
              step([0, 0, 0, 0], 40),
            ],
          ]);
          return 'Clicked.';
        }));

    const hat = ['none', 'up', 'up_right', 'right', 'down_right', 'down', 'down_left', 'left', 'up_left'];
    final axis = JsonSchema.number(minimum: -1, maximum: 1);
    tool('gamepad', 'Hold a gamepad state for a while, then release it.', {
      'buttons': JsonSchema.array(items: JsonSchema.integer(minimum: 1, maximum: 16)),
      'dpad': JsonSchema.string(enumValues: hat),
      for (final k in ['left_x', 'left_y', 'right_x', 'right_y']) k: axis,
      'hold_ms': JsonSchema.number(minimum: 1, maximum: 10000),
    }, [], (a) => _exclusive(() async {
          await _use('gamepad');
          final bits = (a['buttons'] as List? ?? const []).fold(0, (b, n) => b | 1 << ((n as num).toInt() - 1));
          await _client.playToEnd([
            step([
              bits & 0xFF, bits >> 8, hat.indexOf(a['dpad'] as String? ?? 'none'),
              for (final k in ['left_x', 'left_y', 'right_x', 'right_y']) i8((a[k] as num? ?? 0) * 127),
            ]),
            step(List.filled(7, 0), a['hold_ms'] as num? ?? 100),
          ]);
          return 'Done.';
        }));

    tool('load_custom_profile', 'Check a custom HID profile and save it in the app. Then use set_profile.',
        {'profile': JsonSchema.object()}, ['profile'], (a) async {
      final p = await _library.addProfile(jsonEncode(a['profile']));
      return 'Profile "${p.id}" is valid and saved.';
    });

    tool('play_reports', 'Send raw HID input reports with exact timing, for any profile. Everything is released at the end.', {
      'steps': JsonSchema.array(
        minItems: 1,
        maxItems: 1000,
        items: JsonSchema.object(properties: {
          'report': JsonSchema.string(description: 'Hex bytes, report ID first if the profile uses IDs'),
          'delay_ms': JsonSchema.number(minimum: 0, maximum: 60000, description: 'Wait before sending'),
          'interface': JsonSchema.integer(minimum: 0, maximum: 3),
        }, required: ['report']),
      ),
    }, ['steps'], (a) => _exclusive(() async {
          final steps = (a['steps'] as List).cast<Map<String, dynamic>>();
          await _client.playToEnd([
            for (final s in steps)
              step(Uint8List.fromList(fromHex(s['report'] as String)), s['delay_ms'] as num? ?? 0,
                  (s['interface'] as num? ?? 0).toInt()),
          ]);
          return 'Sent ${steps.length} reports.';
        }));

    // Deliberately skips the queue: it must work while something else is running.
    tool('release_all', 'Emergency stop: ends any running sequence and releases every key and button.', {}, [], (_) async {
      await _client.stopMacro();
      await _client.releaseAll();
      return 'Everything is released.';
    });
    return server;
  }
}
