import 'dart:convert';
import 'dart:typed_data';

import 'bytes.dart';

/// What an agent needs to connect to an MCP server, in the app or on the dongle.
class AgentAccess {
  const AgentAccess(this.url, this.key);
  final String url, key;

  /// Settings block understood by most MCP clients.
  String get configJson => const JsonEncoder.withIndent('  ').convert({
        'mcpServers': {
          'doppio': {
            'type': 'http',
            'url': url,
            'headers': {'Authorization': 'Bearer $key'},
          },
        },
      });

  String get claudeCommand => 'claude mcp add --transport http doppio $url --header "Authorization: Bearer $key"';
}

enum DongleAgentPhase { off, connecting, ready, failed }

/// The MCP server that runs on the dongle itself, over Wi-Fi.
class DongleAgent {
  const DongleAgent(this.phase, [this.access]);

  /// Response data of AGENT_GET.
  factory DongleAgent.decode(Uint8List data) {
    final r = ByteReader(data), phase = r.u8(), ip = r.bytes(4).join('.'), port = r.u16();
    final key = ascii.decode(r.shortBytes());
    if (phase >= DongleAgentPhase.values.length) throw const FormatException('Unknown agent state');
    final p = DongleAgentPhase.values[phase], where = port == 80 ? ip : '$ip:$port';
    return DongleAgent(p, p == DongleAgentPhase.ready ? AgentAccess('http://$where/mcp', key) : null);
  }

  final DongleAgentPhase phase;
  final AgentAccess? access;

  /// Payload of AGENT_SET that stores a network and turns the server on.
  static Uint8List join(String network, String password) {
    final n = utf8.encode(network), p = utf8.encode(password);
    if (n.isEmpty || n.length > 32) throw const FormatException('Check the Wi-Fi name');
    if (p.isNotEmpty && (p.length < 8 || p.length > 63)) throw const FormatException('A Wi-Fi password has 8 to 63 characters');
    return (ByteWriter()
          ..u8(1)
          ..u8(n.length)
          ..bytes(n)
          ..u8(p.length)
          ..bytes(p))
        .take();
  }
}
