import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_ble/universal_ble.dart';
import 'package:url_launcher/url_launcher.dart';

import '../device/ble_link.dart';
import '../device/client.dart';
import '../device/library.dart';
import '../device/link.dart';
import '../device/sim_dongle.dart';
import 'home_page.dart';
import 'theme.dart';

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
  static final _buildGuide = Uri.parse('https://github.com/kekko7072/doppio/blob/main/docs/hardware.md');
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

  Future<void> _openBuildGuide() async {
    if (!await launchUrl(_buildGuide, mode: LaunchMode.externalApplication) && mounted) {
      showError(context, 'Could not open the D1001 build guide');
    }
  }

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    final t = Theme.of(context).textTheme, wide = MediaQuery.sizeOf(context).width > 720;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Brand.blue,
        body: Stack(children: [
          Positioned(
            right: -120,
            bottom: -70,
            child: ExcludeSemantics(child: Mark(height: wide ? 420 : 280, color: white.withValues(alpha: .08))),
          ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: ListView(padding: EdgeInsets.fromLTRB(24, 20, 24, wide ? 40 : 24), children: [
                  Row(children: [
                    const Mark(),
                    const SizedBox(width: 10),
                    Text('Doppio', style: t.titleLarge?.copyWith(color: white)),
                    const Spacer(),
                    Text('by vezz.io', style: t.bodySmall?.copyWith(color: white)),
                  ]),
                  SizedBox(height: wide ? 96 : 72),
                  Text(
                    'The universal USB',
                    style: TextStyle(
                        color: white, fontSize: wide ? 76 : 48, height: 1.02, fontWeight: FontWeight.w700, letterSpacing: wide ? -3.4 : -2),
                  ),
                  const SizedBox(height: 18),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Text(
                      'Your phone becomes a real wired keyboard, trackpad or gamepad for the machine Doppio is plugged into.',
                      style: t.bodyLarge?.copyWith(color: white, fontSize: wide ? 21 : 18),
                    ),
                  ),
                  const SizedBox(height: 32),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: white,
                        foregroundColor: Brand.blue,
                        disabledBackgroundColor: white.withValues(alpha: .7),
                        disabledForegroundColor: Brand.blue,
                      ),
                      onPressed: _connecting || _scanning ? null : _startScan,
                      icon: const Icon(Icons.bluetooth_searching),
                      label: Text(_scanning ? 'Searching…' : 'Find my Doppio'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: white,
                        disabledForegroundColor: white,
                        side: const BorderSide(color: white, width: 2),
                      ),
                      onPressed: _connecting ? null : () => _connect(() async => SimulatedDongle()),
                      child: const Text('Try without hardware'),
                    ),
                  ]),
                  SizedBox(
                    height: 36,
                    child: _scanning || _connecting
                        ? const Align(
                            alignment: Alignment.centerLeft,
                            child: SizedBox(
                              width: 180,
                              child: LinearProgressIndicator(color: white, backgroundColor: Colors.white24),
                            ),
                          )
                        : null,
                  ),
                  for (final d in _found.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Material(
                        color: white,
                        borderRadius: BorderRadius.circular(20),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: const Icon(Icons.usb, color: Brand.blue),
                          title: Text(d.name ?? 'Doppio', style: t.titleMedium?.copyWith(color: Brand.ink)),
                          subtitle: Text('Tap to connect', style: t.bodySmall?.copyWith(color: Brand.grey)),
                          onTap: _connecting ? null : () => _connect(() => BleLink.connect(d)),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Meet the D1001', style: t.titleMedium?.copyWith(color: white)),
                      const SizedBox(height: 6),
                      Text(
                        'A small Bluetooth-to-USB dongle for machines that cannot pair with a phone. '
                        'This is a design render; the first boards are still being built.',
                        style: t.bodyMedium?.copyWith(color: white),
                      ),
                      const SizedBox(height: 8),
                      Image.asset('assets/hardware/d1001-render.png', height: wide ? 250 : 170, fit: BoxFit.contain,
                          semanticLabel: 'Design render of the D1001 dongle with USB connectors and pair button'),
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: white),
                        onPressed: _openBuildGuide,
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Build the D1001 from the repository'),
                      ),
                    ]),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Text(
                      'First time? Press the PAIR button on the dongle, then connect within 60 seconds.\n\n'
                      'Use Doppio only on devices you own or are allowed to control, at your own risk.',
                      style: t.bodySmall?.copyWith(color: white),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
