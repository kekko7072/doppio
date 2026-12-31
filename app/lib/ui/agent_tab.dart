import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../device/agent_server.dart';
import '../device/client.dart';
import 'access_details.dart';
import 'dongle_agent_card.dart';
import 'theme.dart';

/// Starts the MCP server and shows what to give to the agent.
class AgentTab extends StatelessWidget {
  const AgentTab({
    super.key,
    required this.client,
    required this.server,
    required this.busy,
    required this.port,
    required this.onToggle,
    required this.onChangePort,
  });
  final DongleClient client;
  final AgentServer? server;
  final bool busy;
  final int port;
  final VoidCallback? onToggle;
  final VoidCallback onChangePort;

  @override
  Widget build(BuildContext context) {
    final s = server;
    if (kIsWeb) {
      return PageList(title: 'Your AI agent', children: [
        const Text('Browsers cannot run a server. Install the phone or desktop app to connect an AI agent.'),
        DongleAgentCard(client: client),
      ]);
    }
    return PageList(title: 'Your AI agent', children: [
      const Text('Let an agent use this USB device. The app becomes an MCP server on your local network: '
          'give your agent the details below and keep the app open.'),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: busy ? null : onToggle,
        icon: Icon(s == null ? Icons.play_arrow : Icons.stop),
        label: Text(s == null ? 'Start MCP server' : 'Stop and release all keys'),
      ),
      if (s == null)
        TextButton(onPressed: busy ? null : onChangePort, child: Text('Port $port'))
      else
        AccessDetails(s.access),
      DongleAgentCard(client: client),
    ]);
  }
}
