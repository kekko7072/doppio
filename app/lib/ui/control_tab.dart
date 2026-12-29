import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/bytes.dart';
import '../core/keymap.dart';
import '../core/profile.dart' show SerialLayout;
import '../device/client.dart';
import '../device/phone.dart';
import 'connect_page.dart' show showError;
import 'gps_panel.dart';
import 'scan_page.dart';
import 'theme.dart';

class ControlTab extends StatelessWidget {
  const ControlTab({super.key, required this.client});
  final DongleClient client;

  @override
  Widget build(BuildContext context) => switch (client.profile?.id) {
        null => const Center(child: Text('Choose a profile first')),
        'keyboard' => KeyboardPanel(client: client),
        'mouse' => MousePanel(client: client),
        'gamepad' => GamepadPanel(client: client),
        'gps' => GpsPanel(client: client),
        final id => RawPanel(key: ValueKey(id), client: client),
      };
}

/// A button that reports press and release separately, so keys can be held.
class HoldButton extends StatefulWidget {
  const HoldButton({super.key, required this.label, required this.onChanged, this.round = false, this.latched = false});
  final String label;

  /// Shown as pressed although no finger is on it.
  final bool latched;
  final ValueChanged<bool> onChanged;
  final bool round;
  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> {
  bool _down = false;

  void _set(bool down) {
    if (down == _down) return;
    setState(() => _down = down);
    widget.onChanged(down);
  }

  @override
  void dispose() {
    if (_down) widget.onChanged(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme, lit = _down || widget.latched;
    return Semantics(
      button: true,
      label: widget.label,
      child: Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: Container(
          height: 52,
          constraints: const BoxConstraints(minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: lit ? c.primary : c.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(widget.round ? 26 : 14),
          ),
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                widget.label,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: lit ? c.onPrimary : c.onSurface),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class KeyboardPanel extends StatefulWidget {
  const KeyboardPanel({super.key, required this.client});
  final DongleClient client;
  @override
  State<KeyboardPanel> createState() => _KeyboardPanelState();
}

class _KeyboardPanelState extends State<KeyboardPanel> {
  static const _mods = {'Ctrl': Mod.ctrl, 'Shift': Mod.shift, 'Alt': Mod.alt, 'Win / Cmd': Mod.gui};
  /// Rows of keys: label, code and relative width. Use plain-text direction
  /// names rather than Unicode arrows that may be missing in web fonts.
  static final _rows = <List<(String, int, int)>>[
    [('Esc', HidKey.escape, 2), ('Tab', HidKey.tab, 2), ('Caps', HidKey.capsLock, 2), ('Delete', HidKey.delete, 2)],
    [('Space', HidKey.space, 4), ('Backspace', HidKey.backspace, 2), ('Enter', HidKey.enter, 2)],
    [('Left', HidKey.left, 2), ('Up', HidKey.up, 2), ('Down', HidKey.down, 2), ('Right', HidKey.right, 2)],
    for (final first in [0, 6]) [for (var i = first; i < first + 6; i++) ('F${i + 1}', 0x3A + i, 1)],
  ];
  final _text = TextEditingController();
  final _held = <int>{};
  int _mod = 0;
  bool _typing = false;

  @override
  void dispose() {
    _typing = false;
    _text.dispose();
    super.dispose();
  }

  void _send() => widget.client.input(keyboardReport(_mod, _held));

  /// The scanned text waits in the box: nothing is typed before the person has seen it.
  Future<void> _scan() async {
    final text = await Navigator.of(context).push(MaterialPageRoute<String>(builder: (_) => const ScanPage()));
    if (text != null && mounted) _text.text = text;
  }

  Future<void> _type() async {
    final text = _text.text;
    final skipped = text.characters.where((c) => keyFor(c) == null).toSet();
    if (skipped.isNotEmpty) showError(context, 'Not on a US keyboard, skipped: ${skipped.join(' ')}');
    setState(() => _typing = true);
    for (final char in text.characters) {
      final key = keyFor(char);
      if (key == null) continue;
      if (!_typing || !widget.client.ready) break;
      widget.client.input(keyboardReport(key.$1 | _mod, [key.$2]));
      await Future<void>.delayed(const Duration(milliseconds: 12));
      widget.client.input(keyboardReport());
      await Future<void>.delayed(const Duration(milliseconds: 12));
    }
    if (mounted) setState(() => _typing = false);
  }

  @override
  Widget build(BuildContext context) {
    final leds = widget.client.hostReports[0]?.firstOrNull ?? 0;
    final t = Theme.of(context).textTheme, c = Theme.of(context).colorScheme;
    return PageList(children: [
      TextField(
        controller: _text,
        minLines: 2,
        maxLines: 5,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          hintText: Phone.instance.isPhone ? 'Write, dictate, paste or scan' : 'Write or paste',
          suffixIcon: Phone.instance.isPhone
              ? IconButton(tooltip: 'Scan a code', icon: const Icon(Icons.qr_code_scanner), onPressed: _scan)
              : null,
        ),
      ),
      const SizedBox(height: 12),
      Row(children: [
        FilledButton(
          onPressed: _typing ? () => setState(() => _typing = false) : (widget.client.ready ? _type : null),
          child: Text(_typing ? 'Stop' : 'Type it'),
        ),
        const SizedBox(width: 14),
        Expanded(child: Text('The other device must use a US keyboard layout.', style: t.bodySmall)),
      ]),
      const SizedBox(height: 28),
      _row([
        for (final m in _mods.entries)
          (
            1,
            GestureDetector(
              onTap: () {
                setState(() => _mod ^= m.value);
                _send();
              },
              child: HoldButton(label: m.key, latched: _mod & m.value != 0, onChanged: (_) {}),
            ),
          ),
      ]),
      for (final keys in _rows)
        _row([
          for (final (label, code, width) in keys)
            (
              width,
              HoldButton(
                label: label,
                onChanged: (down) {
                  down ? _held.add(code) : _held.remove(code);
                  _send();
                },
              ),
            ),
        ]),
      const SizedBox(height: 12),
      Wrap(spacing: 20, runSpacing: 8, children: [
        for (final (i, name) in ['Num', 'Caps', 'Scroll'].indexed)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(leds >> i & 1 == 1 ? Icons.circle : Icons.circle_outlined, size: 12, color: c.primary),
            const SizedBox(width: 6),
            Text('$name Lock ${leds >> i & 1 == 1 ? 'on' : 'off'}', style: t.bodySmall),
          ]),
      ]),
    ]);
  }

  static Widget _row(List<(int, Widget)> keys) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          for (final (i, (width, key)) in keys.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(flex: width, child: key),
          ],
        ]),
      );
}

int _i8(num v) => v.round().clamp(-127, 127) & 0xFF;

class MousePanel extends StatefulWidget {
  const MousePanel({super.key, required this.client});
  final DongleClient client;
  @override
  State<MousePanel> createState() => _MousePanelState();
}

class _MousePanelState extends State<MousePanel> {
  int _buttons = 0;
  double _dx = 0, _dy = 0, _wheel = 0;
  Timer? _flush;
  StreamSubscription<(double, double)>? _aim;

  void _setAim(bool on) {
    _aim?.cancel();
    _aim = on
        ? Phone.instance.pointer().listen((m) => _move(m.$1, m.$2, 0), onError: (_) {
          if (mounted) showError(context, 'This phone has no gyroscope');
        })
        : null;
  }

  @override
  void dispose() {
    _aim?.cancel();
    _flush?.cancel();
    super.dispose();
  }

  void _report([int dx = 0, int dy = 0, int wheel = 0]) =>
      widget.client.input([_buttons, _i8(dx), _i8(dy), _i8(wheel)]);

  /// Merges touch events into at most one report every 10 ms. Movement that does
  /// not fit is kept for the next report.
  void _move(double dx, double dy, double wheel) {
    _dx += dx;
    _dy += dy;
    _wheel += wheel;
    _flush ??= Timer.periodic(const Duration(milliseconds: 10), (_) {
      final x = _dx.truncate().clamp(-127, 127), y = _dy.truncate().clamp(-127, 127);
      final w = _wheel.truncate().clamp(-127, 127);
      if (x == 0 && y == 0 && w == 0) {
        _flush?.cancel();
        _flush = null;
        return;
      }
      _dx -= x;
      _dy -= y;
      _wheel -= w;
      _report(x, y, w);
    });
  }

  void _button(int bit, bool down) {
    _buttons = down ? _buttons | bit : _buttons & ~bit;
    _report();
  }

  Future<void> _click() async {
    _button(1, true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    if (mounted) _button(1, false);
  }

  Widget _surface(String label, void Function(DragUpdateDetails) onDrag, [VoidCallback? onTap]) => GestureDetector(
        onPanUpdate: onDrag,
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          Expanded(
            child: Row(children: [
              Expanded(child: _surface('Trackpad', (d) => _move(d.delta.dx * 1.5, d.delta.dy * 1.5, 0), _click)),
              const SizedBox(width: 12),
              SizedBox(width: 64, child: _surface('Scroll', (d) => _move(0, 0, -d.delta.dy / 12))),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            for (final (label, bit) in [('Left', 1), ('Middle', 4), ('Right', 2)])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: HoldButton(label: label, onChanged: (d) => _button(bit, d)),
                ),
              ),
          ]),
          if (Phone.instance.isPhone) ...[
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: HoldButton(label: 'Hold and point with the phone', onChanged: _setAim)),
          ],
        ]),
      );
}

class GamepadPanel extends StatefulWidget {
  const GamepadPanel({super.key, required this.client});
  final DongleClient client;
  @override
  State<GamepadPanel> createState() => _GamepadPanelState();
}

class _GamepadPanelState extends State<GamepadPanel> {
  int _buttons = 0;
  final _dpad = <String>{};
  Offset _left = Offset.zero, _right = Offset.zero;

  StreamSubscription<(double, double)>? _tilt;

  void _setTilt(bool on) {
    _tilt?.cancel();
    setState(() {
      _tilt = on
          ? Phone.instance.stick().listen((p) {
              final next = Offset(p.$1, p.$2);
              if ((next - _left).distance < .01) return;
              setState(() => _left = next);
              _send();
            }, onError: (_) {
          if (mounted) showError(context, 'This phone has no motion sensor');
        })
          : null;
      _left = Offset.zero;
    });
    _send();
  }

  @override
  void dispose() {
    if (_tilt != null) {
      _tilt!.cancel();
      _left = Offset.zero;
      _send();
    }
    super.dispose();
  }

  /// Hat values run clockwise from up = 1. Zero means released.
  int get _hat {
    final x = (_dpad.contains('Right') ? 1 : 0) - (_dpad.contains('Left') ? 1 : 0);
    final y = (_dpad.contains('Down') ? 1 : 0) - (_dpad.contains('Up') ? 1 : 0);
    return const [
      [8, 1, 2],
      [7, 0, 3],
      [6, 5, 4],
    ][y + 1][x + 1];
  }

  void _send() => widget.client.input([
        _buttons & 0xFF, _buttons >> 8, _hat,
        _i8(_left.dx * 127), _i8(_left.dy * 127), _i8(_right.dx * 127), _i8(_right.dy * 127),
      ]);

  Widget _button(int n) => HoldButton(
        label: '$n',
        round: true,
        onChanged: (down) {
          _buttons = down ? _buttons | 1 << (n - 1) : _buttons & ~(1 << (n - 1));
          _send();
        },
      );

  Widget _arrow(String a) => HoldButton(
        label: a,
        onChanged: (down) {
          down ? _dpad.add(a) : _dpad.remove(a);
          _send();
        },
      );

  /// Four buttons placed around an empty centre.
  Widget _cross(Widget up, Widget left, Widget right, Widget down) => SizedBox(
        width: 156,
        child: Column(children: [
          SizedBox(width: 52, child: up),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            SizedBox(width: 52, child: left),
            SizedBox(width: 52, child: right),
          ]),
          SizedBox(width: 52, child: down),
        ]),
      );

  @override
  Widget build(BuildContext context) => PageList(children: [
        Wrap(alignment: WrapAlignment.spaceBetween, runSpacing: 24, children: [
          _cross(_arrow('Up'), _arrow('Left'), _arrow('Right'), _arrow('Down')),
          _cross(_button(4), _button(3), _button(2), _button(1)),
        ]),
        const SizedBox(height: 24),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Stick(label: 'Left stick', position: _tilt == null ? null : _left, onChanged: (o) {
            _left = o;
            _send();
          }),
          Stick(label: 'Right stick', onChanged: (o) {
            _right = o;
            _send();
          }),
        ]),
        if (Phone.instance.isPhone)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Steer by tilting the phone', style: Theme.of(context).textTheme.titleMedium),
            value: _tilt != null,
            onChanged: _setTilt,
          ),
        const SizedBox(height: 16),
        for (final first in [5, 11])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              for (var n = first; n < first + 6; n++) ...[
                if (n > first) const SizedBox(width: 8),
                Expanded(child: _button(n)),
              ],
            ]),
          ),
      ]);
}

/// Analog stick. Reports a position from -1 to 1 on each axis and recentres on release.
class Stick extends StatefulWidget {
  const Stick({super.key, required this.label, required this.onChanged, this.position});
  final String label;

  /// Shown instead of the touch position while something else moves the stick.
  final Offset? position;
  final ValueChanged<Offset> onChanged;
  @override
  State<Stick> createState() => _StickState();
}

class _StickState extends State<Stick> {
  static const _size = 140.0, _range = 45.0;
  Offset _pos = Offset.zero;

  void _set(Offset p) {
    if (widget.position != null) return;
    final o = p / max(1, p.distance);
    if (o == _pos) return;
    setState(() => _pos = o);
    widget.onChanged(o);
  }

  void _touch(Offset local) => _set((local - const Offset(_size / 2, _size / 2)) / _range);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme, at = widget.position ?? _pos;
    // An eager recogniser keeps the surrounding list from stealing vertical drags.
    return Column(children: [
      GestureDetector(
        onVerticalDragStart: (d) => _touch(d.localPosition),
        onVerticalDragUpdate: (d) => _touch(d.localPosition),
        onVerticalDragEnd: (_) => _set(Offset.zero),
        onVerticalDragCancel: () => _set(Offset.zero),
        child: Listener(
          onPointerDown: (e) => _touch(e.localPosition),
          onPointerMove: (e) => _touch(e.localPosition),
          onPointerUp: (_) => _set(Offset.zero),
          onPointerCancel: (_) => _set(Offset.zero),
          child: Container(
            width: _size,
            height: _size,
            decoration: BoxDecoration(color: c.surfaceContainerHighest, shape: BoxShape.circle),
            child: Align(
              alignment: Alignment(at.dx * .7, at.dy * .7),
              child: CircleAvatar(radius: 26, backgroundColor: c.primary),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(widget.label, style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}

/// Sends hand-written reports. Used for custom profiles.
class RawPanel extends StatefulWidget {
  const RawPanel({super.key, required this.client});
  final DongleClient client;
  @override
  State<RawPanel> createState() => _RawPanelState();
}

class _RawPanelState extends State<RawPanel> {
  late final _fields = [
    for (final i in widget.client.profile!.interfaces) TextEditingController(text: toHex(i.neutral.firstOrNull ?? const [])),
  ];

  @override
  void dispose() {
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  void _send(int i) {
    try {
      final report = fromHex(_fields[i].text), layout = widget.client.profile!.interfaces[i].layout;
      if (!layout.acceptsInput(report)) {
        throw FormatException(layout is SerialLayout
            ? 'Expected 1 to 64 bytes'
            : 'Expected ${layout.input.values.toSet().join(' or ')} bytes');
      }
      widget.client.input(report, i);
    } on FormatException catch (e) {
      showError(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) => PageList(children: [
        for (final (i, f) in _fields.indexed) ...[
          TextField(
            controller: f,
            autocorrect: false,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: InputDecoration(
              labelText: 'Interface $i, input report (hex)',
              suffixIcon: IconButton(
                tooltip: 'Send report',
                icon: const Icon(Icons.send),
                onPressed: widget.client.ready ? () => _send(i) : null,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        OutlinedButton(
          onPressed: widget.client.connected
              ? () => widget.client.releaseAll().catchError((Object e) {
                    if (context.mounted) showError(context, e);
                  })
              : null,
          child: const Text('Release everything'),
        ),
      ]);
}
