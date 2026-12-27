import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../device/agent_server.dart';

/// Starts the MCP server and shows what to give to the agent.
class AgentTab extends StatelessWidget {
  const AgentTab({super.key, required this.server, required this.busy, required this.onToggle});
  final AgentServer? server;
  final bool busy;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, s = server;
    if (kIsWeb) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text('Browsers cannot run a server. Install the phone or desktop app to connect an AI agent.'),
        ),
      );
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
      if (s != null) ...[
        const SizedBox(height: 16),
        _Copy(label: 'Address', value: s.url),
        _Copy(label: 'Access key', value: s.token),
        _Copy(label: 'Claude Code command', value: s.claudeCommand),
        _Copy(label: 'Settings for other agents (JSON)', value: s.configJson),
        const SizedBox(height: 8),
        Text(
          'Anyone with the access key can type on the connected computer. The connection is not encrypted, so use a '
          'network you trust. Stopping the server cancels the key.',
          style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
        ),
      ],
    ]);
  }
}

class _Copy extends StatelessWidget {
  const _Copy({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: SelectableText(value, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        trailing: IconButton(
          tooltip: 'Copy ${label.toLowerCase()}',
          icon: const Icon(Icons.copy),
          onPressed: () => Clipboard.setData(ClipboardData(text: value)),
        ),
      );
}
