import 'package:material_ui/material_ui.dart';

import '../core/protocol.dart';
import '../device/agent_server.dart';
import '../device/client.dart';
import '../device/library.dart';
import 'agent_tab.dart';
import 'connect_page.dart' show showError;
import 'control_tab.dart';
import 'log_tab.dart';
import 'macros_tab.dart';
import 'profiles_tab.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.client, required this.library});
  final DongleClient client;
  final Library library;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int _tab = 0;
  AgentServer? _agent;
  bool _agentBusy = false;

  Future<void> _toggleAgent() async {
    setState(() => _agentBusy = true);
    try {
      final running = _agent;
      if (running == null) {
        final started = await AgentServer.start(widget.client, widget.library);
        if (!mounted) return await started.stop();
        _agent = started;
      } else {
        _agent = null;
        await running.stop();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _agentBusy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _agent?.stop().ignore();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Never leave a key held down while the app is in the background.
    if (state == AppLifecycleState.paused && widget.client.connected) {
      widget.client.releaseAll().ignore();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.client,
        builder: (context, _) {
          final c = widget.client;
          return Scaffold(
            appBar: AppBar(
              title: Text(c.profile?.name ?? 'No profile'),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Row(children: [
                    Icon(c.ready ? Icons.usb : Icons.usb_off, size: 18, color: c.ready ? Colors.green : Colors.orange),
                    const SizedBox(width: 6),
                    Text(!c.connected ? 'Disconnected' : c.usb == UsbState.configured ? 'Ready' : 'USB ${c.usb.name}'),
                  ]),
                ),
              ],
            ),
            body: SafeArea(
              child: Column(children: [
                if (!c.connected)
                  MaterialBanner(
                    content: const Text('The dongle disconnected. All keys were released.'),
                    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Reconnect'))],
                  ),
                Expanded(
                  child: switch (_tab) {
                    0 => ControlTab(client: c),
                    1 => ProfilesTab(client: c, library: widget.library),
                    2 => MacrosTab(client: c, library: widget.library),
                    3 => AgentTab(
                        client: widget.client,
                        server: _agent,
                        busy: _agentBusy,
                        onToggle: c.connected || _agent != null ? _toggleAgent : null,
                      ),
                    _ => LogTab(client: c),
                  },
                ),
              ]),
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.gamepad_outlined), label: 'Control'),
                NavigationDestination(icon: Icon(Icons.usb), label: 'Profiles'),
                NavigationDestination(icon: Icon(Icons.fiber_manual_record_outlined), label: 'Macros'),
                NavigationDestination(icon: Icon(Icons.smart_toy_outlined), label: 'Agent'),
                NavigationDestination(icon: Icon(Icons.list), label: 'Log'),
              ],
            ),
          );
        },
      );
}
