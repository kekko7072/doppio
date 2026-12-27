import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/nmea.dart';
import '../device/client.dart';
import '../device/phone.dart';
import 'connect_page.dart' show showError;
import 'theme.dart';

/// Makes the other device see a USB GPS receiver at this phone's position.
class GpsPanel extends StatefulWidget {
  const GpsPanel({super.key, required this.client});
  final DongleClient client;
  @override
  State<GpsPanel> createState() => _GpsPanelState();
}

class _GpsPanelState extends State<GpsPanel> {
  StreamSubscription<Fix>? _sharing;
  Timer? _repeat;
  Fix? _last;

  /// Receivers report every second, also when they do not move. A repeated position
  /// keeps its own time, so the other device can tell how old it is.
  void _send() {
    _repeat?.cancel();
    if (widget.client.ready) _last?.packets.forEach(widget.client.input);
    _repeat = Timer(const Duration(milliseconds: 1100), _send);
  }

  void _stop() {
    _repeat?.cancel();
    _sharing?.cancel();
    setState(() => _sharing = _last = null);
  }

  void _start() => setState(() {
        _sharing = Phone.instance.position().listen((fix) {
          setState(() => _last = fix);
          _send();
        }, onError: (Object e) {
          if (!mounted) return;
          _stop();
          showError(context, e);
        });
      });

  @override
  void dispose() {
    _repeat?.cancel();
    _sharing?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, fix = _last;
    return PageList(title: 'Be a GPS receiver', children: [
      const Text('The other device sees a USB GPS receiver with the position of this phone.'),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: _sharing != null ? _stop : (widget.client.ready ? _start : null),
        icon: Icon(_sharing != null ? Icons.stop : Icons.my_location),
        label: Text(_sharing != null ? 'Stop sharing' : 'Share my position'),
      ),
      const SizedBox(height: 20),
      if (_sharing != null)
        Tile(
          leading: Icon(Icons.location_on_outlined, color: Theme.of(context).colorScheme.primary),
          title: fix == null ? 'Looking for your position…' : '${fix.latitude.toStringAsFixed(5)}, ${fix.longitude.toStringAsFixed(5)}',
          subtitle: fix == null ? null : 'Accurate to ${fix.accuracy.round()} m',
        ),
      Text('Your position goes only to the dongle, while this screen is open.', style: t.bodySmall),
    ]);
  }
}
