import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Asks which port the MCP server should use. Returns null when cancelled.
/// [taken] is the port that another program already uses, if that is why we ask.
Future<int?> askPort(BuildContext context, {required int suggested, int? taken}) =>
    showDialog<int>(context: context, builder: (_) => _PortDialog(suggested: suggested, taken: taken));

class _PortDialog extends StatefulWidget {
  const _PortDialog({required this.suggested, this.taken});
  final int suggested;
  final int? taken;

  @override
  State<_PortDialog> createState() => _PortDialogState();
}

class _PortDialogState extends State<_PortDialog> {
  late final _port = TextEditingController(text: '${widget.suggested}');
  String? _error;

  @override
  void dispose() {
    _port.dispose();
    super.dispose();
  }

  void _done() {
    final port = int.tryParse(_port.text);
    // Lower ports are reserved for the system.
    if (port == null || port < 1024 || port > 65535) {
      setState(() => _error = 'Use a number from 1024 to 65535');
    } else if (port == widget.taken) {
      setState(() => _error = 'Port $port is in use');
    } else {
      Navigator.pop(context, port);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.taken == null ? 'MCP server port' : 'Port ${widget.taken} is in use'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.taken == null
              ? 'Your agent needs the new address after a change.'
              : 'Another program on this device is using it. Pick another port to start the MCP server.'),
          const SizedBox(height: 16),
          TextField(
            controller: _port,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: 'Port', errorText: _error),
            onSubmitted: (_) => _done(),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: _done, child: Text(widget.taken == null ? 'Save' : 'Start')),
        ],
      );
}
