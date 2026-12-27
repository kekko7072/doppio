import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../device/client.dart';

class LogTab extends StatelessWidget {
  const LogTab({super.key, required this.client});
  final DongleClient client;

  static String _line(LogEntry e) {
    final t = e.time.toIso8601String().substring(11, 23);
    final arrow = switch (e.kind) {
      LogKind.sent => 'device → host',
      LogKind.host => 'host → device',
      LogKind.info => 'info',
      LogKind.error => 'error',
    };
    return '$t  $arrow  ${e.text}';
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
        child: Row(children: [
        const Spacer(),
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: client.log.map(_line).join('\n'))),
          child: const Text('Copy'),
        ),
        TextButton(onPressed: client.clearLog, child: const Text('Clear')),
      ]),
      ),
      Expanded(
        child: ListView.builder(
          reverse: true,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: client.log.length,
          itemBuilder: (_, i) {
            final e = client.log[client.log.length - 1 - i];
            return Text(
              _line(e),
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                height: 1.6,
                color: switch (e.kind) {
                  LogKind.error => c.error,
                  LogKind.host => c.primary,
                  _ => c.onSurface,
                },
              ),
            );
          },
        ),
      ),
    ]);
  }
}
