import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/profile.dart';
import '../device/client.dart';
import '../device/library.dart';
import 'connect_page.dart' show showError;
import 'theme.dart';

String _id(int v) => '0x${v.toRadixString(16).padLeft(4, '0').toUpperCase()}';

class ProfilesTab extends StatefulWidget {
  const ProfilesTab({super.key, required this.client, required this.library});
  final DongleClient client;
  final Library library;
  @override
  State<ProfilesTab> createState() => _ProfilesTabState();
}

class _ProfilesTabState extends State<ProfilesTab> {
  Future<void> _activate(Profile p) async {
    try {
      await widget.client.setProfile(p);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _edit([Profile? p]) async {
    final start = p == null ? await rootBundle.loadString('assets/profiles/keyboard.json') : widget.library.source(p)!;
    if (!mounted) return;
    final saved = await Navigator.of(context).push(MaterialPageRoute<Profile>(
      fullscreenDialog: true,
      builder: (_) => ProfileEditor(
        library: widget.library,
        initial: p == null ? start.replaceFirst('"id": "keyboard"', '"id": "my-device"') : start,
      ),
    ));
    if (saved != null && mounted) setState(() {});
  }

  static const _icons = {'keyboard': Icons.keyboard, 'mouse': Icons.mouse, 'gamepad': Icons.sports_esports, 'gps': Icons.my_location};

  @override
  Widget build(BuildContext context) => PageList(children: [
        for (final p in [...widget.library.builtIn, ...widget.library.custom])
          Tile(
            leading: Icon(_icons[p.id] ?? Icons.usb, size: 28, color: Theme.of(context).colorScheme.primary),
            title: p.name,
            subtitle: '${p.description.isEmpty ? p.product : p.description}\nVID ${_id(p.vid)}  PID ${_id(p.pid)}',
            chosen: widget.client.profile?.id == p.id,
            onTap: widget.client.connected ? () => _activate(p) : null,
            trailing: widget.library.source(p) == null
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(p)),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await widget.library.removeProfile(p);
                        if (mounted) setState(() {});
                      },
                    ),
                  ]),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: _edit, icon: const Icon(Icons.add), label: const Text('Add custom profile')),
      ]);
}

class ProfileEditor extends StatefulWidget {
  const ProfileEditor({super.key, required this.library, required this.initial});
  final Library library;
  final String initial;
  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  late final _text = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      final p = await widget.library.addProfile(_text.text);
      if (mounted) Navigator.pop(context, p);
    } on ProfileException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Custom profile'),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: _save,
              child: const Text('Save'),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            Expanded(
              child: TextField(
                controller: _text,
                expands: true,
                maxLines: null,
                autocorrect: false,
                enableSuggestions: false,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: const InputDecoration(filled: false, border: InputBorder.none, focusedBorder: InputBorder.none),
              ),
            ),
          ]),
        ),
      );
}
