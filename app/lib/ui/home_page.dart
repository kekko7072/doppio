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
import 'port_dialog.dart';
import 'profiles_tab.dart';
import 'theme.dart';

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
        final started = await _startAgent();
        if (started == null) return;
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

  int get _agentPort => widget.library.agentPort ?? AgentServer.defaultPort;

  /// Asks for another port as long as the chosen one is taken. Null when the user gives up.
  Future<AgentServer?> _startAgent() async {
    var port = _agentPort;
    while (true) {
      try {
        final started = await AgentServer.start(widget.client, widget.library, port: port);
        if (port != _agentPort) await widget.library.setAgentPort(port);
        return started;
      } on PortInUse {
        final suggested = await AgentServer.freePortAfter(port);
        if (!mounted) return null;
        final picked = await askPort(context, suggested: suggested, taken: port);
        if (picked == null || !mounted) return null;
        port = picked;
      }
    }
  }

  Future<void> _changePort() async {
    final picked = await askPort(context, suggested: _agentPort);
    if (picked == null) return;
    await widget.library.setAgentPort(picked);
    if (mounted) setState(() {});
  }

  Future<void> _open(String title, WidgetBuilder body) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (context) => Scaffold(appBar: AppBar(title: Text(title)), body: SafeArea(child: body(context))),
      ));

  Future<void> _moreDevices() async {
    await _open(
      'Devices',
      (_) => ListenableBuilder(
        listenable: widget.client,
        builder: (_, _) => ProfilesTab(client: widget.client, library: widget.library),
      ),
    );
    if (mounted) setState(() {}); // a custom device may be new or gone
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
              titleSpacing: 0,
              title: const Row(children: [Mark(height: 18), SizedBox(width: 10), Text('Doppio')]),
              actions: [
                _Status(client: c),
                IconButton(
                  tooltip: 'Log',
                  icon: const Icon(Icons.receipt_long_outlined),
                  onPressed: () => _open('Log', (_) => ListenableBuilder(listenable: c, builder: (_, _) => LogTab(client: c))),
                ),
              ],
              bottom: _tab == 0 ? _DeviceSwitch(client: c, library: widget.library, onError: (e) => showError(context, e), onMore: _moreDevices) : null,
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
                    1 => MacrosTab(client: c, library: widget.library),
                    _ => AgentTab(
                        client: widget.client,
                        server: _agent,
                        busy: _agentBusy,
                        port: _agentPort,
                        onChangePort: _changePort,
                        onToggle: c.connected || _agent != null ? _toggleAgent : null,
                      ),
                  },
                ),
              ]),
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.keyboard_outlined), label: 'Control'),
                NavigationDestination(icon: Icon(Icons.replay), label: 'Sequences'),
                NavigationDestination(icon: Icon(Icons.smart_toy_outlined), label: 'Agent'),
              ],
            ),
          );
        },
      );
}

class _Status extends StatelessWidget {
  const _Status({required this.client});
  final DongleClient client;

  @override
  Widget build(BuildContext context) {
    final c = client;
    return Row(children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.ready ? Brand.connected : null,
          border: Border.all(color: Colors.white, width: 1.5),
        ),
      ),
      const SizedBox(width: 8),
      Text(
        !c.connected ? 'Disconnected' : c.usb == UsbState.configured ? 'Ready' : 'USB ${c.usb.name}',
        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ]);
  }
}

/// What the host sees, one tap away while controlling it.
class _DeviceSwitch extends StatelessWidget implements PreferredSizeWidget {
  const _DeviceSwitch({required this.client, required this.library, required this.onError, required this.onMore});
  final DongleClient client;
  final Library library;
  final ValueChanged<Object> onError;
  final VoidCallback onMore;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 60,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          children: [
            for (final p in [...library.builtIn, ...library.custom])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _pill(p.name, p.id == client.profile?.id, () {
                  client.setProfile(p).catchError(onError);
                }),
              ),
            IconButton(tooltip: 'More devices', color: Colors.white, icon: const Icon(Icons.add), onPressed: onMore),
          ],
        ),
      );

  Widget _pill(String name, bool chosen, VoidCallback choose) => Semantics(
        selected: chosen,
        child: TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 44),
            padding: const EdgeInsets.symmetric(horizontal: 13),
            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -.2),
            shape: const StadiumBorder(),
            backgroundColor: chosen ? Colors.white : Colors.white.withValues(alpha: .14),
            foregroundColor: chosen ? Brand.blue : Colors.white,
          ),
          onPressed: chosen || !client.connected ? () {} : choose,
          child: Text(name),
        ),
      );
}
