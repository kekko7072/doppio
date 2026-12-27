import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';

import '../device/ble_link.dart';
import '../device/client.dart';
import '../device/library.dart';
import '../device/link.dart';
import '../device/sim_dongle.dart';
import 'home_page.dart';

void showError(BuildContext context, Object error) {
  final text = error is StateError ? error.message : '$error';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, required this.library});
  final Library library;
  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  final _found = <String, BleDevice>{};
  StreamSubscription<BleDevice>? _scan;
  Timer? _timeout;
  bool _scanning = false, _connecting = false;

  @override
  void dispose() {
    _stopScan();
    super.dispose();
  }

  Future<void> _startScan() async {
    setState(() {
      _found.clear();
      _scanning = true;
    });
    _scan = BleLink.results.listen((d) => setState(() => _found[d.deviceId] = d));
    try {
      await BleLink.startScan();
      _timeout = Timer(const Duration(seconds: 15), _stopScan);
    } catch (e) {
      _stopScan();
      if (mounted) showError(context, e);
    }
  }

  void _stopScan() {
    if (!_scanning) return;
    _timeout?.cancel();
    _scan?.cancel();
    BleLink.stopScan().ignore();
    _scanning = false;
    if (mounted) setState(() {});
  }

  Future<void> _connect(Future<DongleLink> Function() open) async {
    _stopScan();
    setState(() => _connecting = true);
    DongleClient? client;
    try {
      client = DongleClient(await open());
      await client.start();
      await client.setProfile(widget.library.builtIn.first);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => HomePage(client: client!, library: widget.library),
      ));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      await client?.disconnect();
      client?.dispose();
      if (mounted) setState(() => _connecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, c = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 32),
            Text('Doppio', style: t.displayMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -2)),
            Text('The Universal USB', style: t.titleLarge?.copyWith(color: c.primary)),
            const SizedBox(height: 4),
            Text('by vezz.io', style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: 40),
            FilledButton.icon(
              onPressed: _connecting || _scanning ? null : _startScan,
              icon: const Icon(Icons.bluetooth_searching),
              label: Text(_scanning ? 'Searching…' : 'Find my dongle'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _connecting ? null : () => _connect(() async => SimulatedDongle()),
              icon: const Icon(Icons.developer_board),
              label: const Text('Try without hardware'),
            ),
            const SizedBox(height: 16),
            if (_scanning || _connecting) const LinearProgressIndicator(),
            for (final d in _found.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.usb),
                title: Text(d.name ?? 'Doppio'),
                subtitle: const Text('Tap to connect'),
                onTap: _connecting ? null : () => _connect(() => BleLink.connect(d)),
              ),
            const SizedBox(height: 16),
            Text(
              'First time? Press the PAIR button on the dongle, then connect within 60 seconds.\n\n'
              'Use Doppio only on devices you own or are allowed to control, at your own risk.',
              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
