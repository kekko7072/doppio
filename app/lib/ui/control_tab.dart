import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/bytes.dart';
import '../core/keymap.dart';
import '../device/client.dart';
import 'connect_page.dart' show showError;

class ControlTab extends StatelessWidget {
  const ControlTab({super.key, required this.client});
  final DongleClient client;

  @override
  Widget build(BuildContext context) => switch (client.profile?.id) {
        null => const Center(child: Text('Choose a profile first')),
        'keyboard' => KeyboardPanel(client: client),
        'mouse' => MousePanel(client: client),
        'gamepad' => GamepadPanel(client: client),
        final id => RawPanel(key: ValueKey(id), client: client),
      };
}

/// A button that reports press and release separately, so keys can be held.
class HoldButton extends StatefulWidget {
  const HoldButton({super.key, required this.label, required this.onChanged, this.round = false});
  final String label;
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
    final c = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: widget.label,
      child: Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _down ? c.primary : c.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(widget.round ? 24 : 10),
          ),
          child: ExcludeSemantics(
            child: Text(widget.label, style: TextStyle(color: _down ? c.onPrimary : c.onSurface)),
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
  static const _mods = {'Ctrl': Mod.ctrl, 'Shift': Mod.shift, 'Alt': Mod.alt, 'Win / ⌘': Mod.gui};
  static final _keys = {
    'Esc': HidKey.escape, 'Tab': HidKey.tab, 'Caps': HidKey.capsLock, 'Space': HidKey.space,
    'Enter': HidKey.enter, 'Backspace': HidKey.backspace, 'Delete': HidKey.delete,
    '←': HidKey.left, '↑': HidKey.up, '↓': HidKey.down, '→': HidKey.right,
    for (var i = 0; i < 12; i++) 'F${i + 1}': 0x3A + i,
  };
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
    return ListView(padding: const EdgeInsets.all(16), children: [
      TextField(
        controller: _text,
        minLines: 2,
        maxLines: 5,
        autocorrect: false,
        enableSuggestions: false,
        decoration: const InputDecoration(
          labelText: 'Text to type on the host',
          helperText: 'The host must use a US keyboard layout',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: _typing ? () => setState(() => _typing = false) : (widget.client.ready ? _type : null),
        child: Text(_typing ? 'Stop' : 'Type it'),
      ),
      const SizedBox(height: 16),
      Wrap(spacing: 8, children: [
        for (final m in _mods.entries)
          FilterChip(
            label: Text(m.key),
            selected: _mod & m.value != 0,
            onSelected: (_) {
              setState(() => _mod ^= m.value);
              _send();
            },
          ),
      ]),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in _keys.entries)
          IntrinsicWidth(
            child: HoldButton(
              label: k.key,
              onChanged: (down) {
                down ? _held.add(k.value) : _held.remove(k.value);
                _send();
              },
            ),
          ),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        for (final (i, name) in ['Num', 'Caps', 'Scroll'].indexed)
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Text('${leds >> i & 1 == 1 ? '●' : '○'} $name Lock'),
          ),
      ]),
    ]);
  }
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

  @override
  void dispose() {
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
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(label),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Expanded(
            child: Row(children: [
              Expanded(child: _surface('Trackpad', (d) => _move(d.delta.dx * 1.5, d.delta.dy * 1.5, 0), _click)),
              const SizedBox(width: 12),
              SizedBox(width: 56, child: _surface('Scroll', (d) => _move(0, 0, -d.delta.dy / 12))),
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

  /// Hat values run clockwise from up = 1. Zero means released.
  int get _hat {
    final x = (_dpad.contains('→') ? 1 : 0) - (_dpad.contains('←') ? 1 : 0);
    final y = (_dpad.contains('↓') ? 1 : 0) - (_dpad.contains('↑') ? 1 : 0);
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

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          Stick(label: 'Left stick', onChanged: (o) {
            _left = o;
            _send();
          }),
          Stick(label: 'Right stick', onChanged: (o) {
            _right = o;
            _send();
          }),
        ]),
        const SizedBox(height: 24),
        Column(children: [
          _arrow('↑'),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _arrow('←'),
            const SizedBox(width: 56),
            _arrow('→'),
          ]),
          _arrow('↓'),
        ]),
        const SizedBox(height: 24),
        Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 12, children: [
          for (var n = 1; n <= 16; n++) IntrinsicWidth(child: _button(n)),
        ]),
      ]);
}

/// Analog stick. Reports a position from -1 to 1 on each axis and recentres on release.
class Stick extends StatefulWidget {
  const Stick({super.key, required this.label, required this.onChanged});
  final String label;
  final ValueChanged<Offset> onChanged;
  @override
  State<Stick> createState() => _StickState();
}

class _StickState extends State<Stick> {
  static const _size = 140.0, _range = 45.0;
  Offset _pos = Offset.zero;

  void _set(Offset p) {
    final o = p / max(1, p.distance);
    if (o == _pos) return;
    setState(() => _pos = o);
    widget.onChanged(o);
  }

  void _touch(Offset local) => _set((local - const Offset(_size / 2, _size / 2)) / _range);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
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
              alignment: Alignment(_pos.dx * .7, _pos.dy * .7),
              child: CircleAvatar(radius: 26, backgroundColor: c.primary),
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(widget.label),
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
    for (final i in widget.client.profile!.interfaces) TextEditingController(text: toHex(i.neutral.first)),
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
        throw FormatException('Expected ${layout.input.values.toSet().join(' or ')} bytes');
      }
      widget.client.input(report, i);
    } on FormatException catch (e) {
      showError(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        for (final (i, f) in _fields.indexed) ...[
          TextField(
            controller: f,
            autocorrect: false,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: InputDecoration(
              labelText: 'Interface $i, input report (hex)',
              border: const OutlineInputBorder(),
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
