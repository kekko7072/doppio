import 'package:material_ui/material_ui.dart';

import '../core/agent_access.dart';
import '../device/client.dart';
import 'access_details.dart';

/// Turns on the MCP server inside the dongle, so an agent works without this app open.
/// Shows nothing when the dongle does not have one.
class DongleAgentCard extends StatefulWidget {
  const DongleAgentCard({super.key, required this.client});
  final DongleClient client;

  @override
  State<DongleAgentCard> createState() => _DongleAgentCardState();
}

class _DongleAgentCardState extends State<DongleAgentCard> {
  final _network = TextEditingController(), _password = TextEditingController();
  DongleAgent? _agent;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run(() async {});
  }

  @override
  void dispose() {
    _network.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() change) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await change();
      do {
        final a = await widget.client.dongleAgent();
        if (!mounted) return;
        setState(() => _agent = a);
        if (a?.phase != DongleAgentPhase.connecting) break;
        await Future<void>.delayed(const Duration(seconds: 1));
      } while (mounted);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = e is FormatException ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _agent, t = Theme.of(context).textTheme;
    if (a == null) return const SizedBox.shrink();
    final off = a.phase == DongleAgentPhase.off || a.phase == DongleAgentPhase.failed;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Divider(height: 48),
      Text('Without this app', style: t.titleLarge),
      const SizedBox(height: 8),
      const Text('The dongle can join your Wi-Fi and be the MCP server itself. The agent then works with the app closed.'),
      const SizedBox(height: 16),
      if (off) ...[
        if (a.phase == DongleAgentPhase.failed)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text('The dongle could not join. Check the name and password. It needs a 2.4 GHz network.',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        TextField(controller: _network, autocorrect: false, decoration: const InputDecoration(labelText: 'Wi-Fi name')),
        const SizedBox(height: 8),
        TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'Wi-Fi password')),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy
              ? null
              : () => _run(() async {
                    await widget.client.setDongleAgent(DongleAgent.join(_network.text.trim(), _password.text));
                    _password.clear();
                  }),
          child: const Text('Turn on in the dongle'),
        ),
      ],
      if (a.phase == DongleAgentPhase.connecting) const Text('Joining the Wi-Fi network…'),
      if (a.access case final access?) AccessDetails(access),
      if (a.phase != DongleAgentPhase.off)
        TextButton(
          onPressed: () => _run(() => widget.client.setDongleAgent(const [0])),
          child: const Text('Turn off and forget the network'),
        ),
      if (_error case final e?) Text(e, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ]);
  }
}
