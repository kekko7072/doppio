import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/agent_access.dart';

/// Everything to give to an agent, ready to copy.
class AccessDetails extends StatelessWidget {
  const AccessDetails(this.access, {super.key});
  final AgentAccess access;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 16),
        _Copy(label: 'Address', value: access.url),
        _Copy(label: 'Access key', value: access.key),
        _Copy(label: 'Claude Code command', value: access.claudeCommand),
        _Copy(label: 'Settings for other agents (JSON)', value: access.configJson),
        const SizedBox(height: 8),
        Text(
          'Anyone with the access key can type on the connected computer. The connection is not encrypted, so use a '
          'network you trust. Turning the server off cancels the key.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
        ),
      ]);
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
