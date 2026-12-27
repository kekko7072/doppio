import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../device/agent_server.dart';
import '../device/client.dart';
import 'access_details.dart';
import 'dongle_agent_card.dart';

/// Starts the MCP server and shows what to give to the agent.
class AgentTab extends StatelessWidget {
  const AgentTab({super.key, required this.client, required this.server, required this.busy, required this.onToggle});
  final DongleClient client;
  final AgentServer? server;
  final bool busy;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, s = server;
    if (kIsWeb) {
      return ListView(padding: const EdgeInsets.all(32), children: [
        const Text('Browsers cannot run a server. Install the phone or desktop app to connect an AI agent.'),
        DongleAgentCard(client: client),
      ]);
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Let an AI agent use this USB device', style: t.titleLarge),
      const SizedBox(height: 8),
      const Text('The app becomes an MCP server on your local network. Give these details to your agent and keep the app open.'),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: busy ? null : onToggle,
        icon: Icon(s == null ? Icons.play_arrow : Icons.stop),
        label: Text(s == null ? 'Start MCP server' : 'Stop and release all keys'),
      ),
      if (s != null) AccessDetails(s.access),
      DongleAgentCard(client: client),
    ]);
  }
}
