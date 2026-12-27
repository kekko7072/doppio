import 'package:material_ui/material_ui.dart';

import '../device/client.dart';
import '../device/library.dart';
import 'connect_page.dart' show showError;
import 'theme.dart';

class MacrosTab extends StatefulWidget {
  const MacrosTab({super.key, required this.client, required this.library});
  final DongleClient client;
  final Library library;
  @override
  State<MacrosTab> createState() => _MacrosTabState();
}

class _MacrosTabState extends State<MacrosTab> {
  bool _loop = false;

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _toggleRecording() async {
    if (!widget.client.recording) {
      widget.client.startRecording();
      return showError(context, 'Recording. Go to Control, do your thing, then come back to stop.');
    }
    final m = widget.client.stopRecording('Sequence ${widget.library.macros.length + 1}');
    if (m == null) return showError(context, 'Nothing was recorded');
    await widget.library.addMacro(m);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.client;
    return PageList(title: 'Record and replay', children: [
      FilledButton.icon(
        onPressed: c.ready || c.recording ? _toggleRecording : null,
        icon: Icon(c.recording ? Icons.stop : Icons.fiber_manual_record),
        label: Text(c.recording ? 'Stop recording (${c.recordedSteps} steps)' : 'Record'),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('Repeat until stopped', style: Theme.of(context).textTheme.titleMedium),
        value: _loop,
        onChanged: (v) => setState(() => _loop = v),
      ),
      if (c.playingSlot != null)
        OutlinedButton.icon(
          onPressed: () => _try(c.stopMacro),
          icon: const Icon(Icons.stop),
          label: const Text('Stop playback'),
        ),
      const SizedBox(height: 8),
      if (widget.library.macros.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('Record what you do on the Control tab, then replay it with the same timing.'),
        ),
      for (final m in widget.library.macros)
        Tile(
          title: m.name,
          subtitle: '${m.profileId}, ${m.steps.length} steps, ${(m.duration.inMilliseconds / 1000).toStringAsFixed(2)} s',
          leading: IconButton.filled(
            tooltip: 'Play ${m.name}',
            icon: const Icon(Icons.play_arrow),
            onPressed: c.ready && c.playingSlot == null && !c.recording
                ? () => _try(() => c.play(m, repeat: _loop ? 0 : 1))
                : null,
          ),
          trailing: IconButton(
            tooltip: 'Delete ${m.name}',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              await widget.library.removeMacro(m);
              if (mounted) setState(() {});
            },
          ),
        ),
    ]);
  }
}
