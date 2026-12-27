import 'dart:async';
import 'dart:typed_data';

import '../core/bytes.dart';
import '../core/keymap.dart';
import '../core/macro.dart';
import '../core/profile.dart';
import '../core/protocol.dart';
import 'link.dart';

/// A software dongle plus a pretend host computer. It goes through the same encoded
/// frames as real hardware, so it doubles as a reference for the firmware's behaviour.
class SimulatedDongle implements DongleLink {
  SimulatedDongle({this.enumerationDelay = const Duration(milliseconds: 300), this.hasAgentServer = false});

  /// Only for tests: pretends that joining Wi-Fi always works. The demo has no server to offer.
  final bool hasAgentServer;
  var _agent = <int>[0, 0, 0, 0, 0, 80, 0, 0];

  static const macroSlots = 4;
  final Duration enumerationDelay;
  final _out = StreamController<Uint8List>.broadcast();
  final _clock = Stopwatch()..start();
  final _macros = <int, List<MacroStep>>{};
  Profile? _profile;
  UsbState _usb = UsbState.detached;
  int? _playing;
  int _leds = 0;
  bool _capsHeld = false;
  Timer? _macroTimer, _usbTimer;

  @override
  String get name => 'Simulated dongle';
  @override
  Stream<Uint8List> get frames => _out.stream;

  @override
  Future<void> send(Uint8List data) async {
    if (_out.isClosed) throw StateError('Disconnected');
    final Frame f;
    try {
      f = Frame.decode(data);
    } on FormatException {
      return _emit(Msg.error, [Status.badFrame.index]);
    }
    if (f.type == Msg.input) {
      final status = f.payload.isEmpty ? Status.badReport : _sendReport(f.payload[0], f.payload.sublist(1));
      if (status != Status.ok) _emit(Msg.error, [status.index]);
      return;
    }
    var data0 = <int>[];
    Status status;
    try {
      status = Status.ok;
      switch (f.type) {
        case Msg.hello:
          data0 = [protocolVersion, 0, 0, 0, macroSlots];
        case Msg.profileSet:
          _activate(Profile.decode(f.payload));
        case Msg.releaseAll:
          _release();
        case Msg.macroSet:
          status = _storeMacro(f.payload);
        case Msg.macroPlay:
          final r = ByteReader(f.payload);
          status = _play(r.u8(), r.u16());
        case Msg.macroStop:
          _stopMacro();
        case Msg.statusGet:
          data0 = _status();
        case Msg.agentGet when hasAgentServer:
          data0 = _agent;
          if (_agent[0] == 1) _agent = [2, ..._agent.skip(1)];
        case Msg.agentSet when hasAgentServer:
          _agent = f.payload[0] == 0 ? [0, 0, 0, 0, 0, 80, 0, 0] : [1, 192, 0, 2, 1, 80, 0, 2, 0x61, 0x62];
        default:
          status = Status.unsupported;
      }
    } on ProfileException catch (e) {
      status = e.tooManyEndpoints ? Status.tooManyEndpoints : Status.badProfile;
    } on FormatException {
      status = f.type == Msg.macroSet ? Status.badMacro : Status.badFrame;
    }
    _emit(Msg.response, [status.index, ...data0], f.seq);
  }

  @override
  Future<void> close() async {
    if (_out.isClosed) return;
    _stopMacro();
    _release();
    _usbTimer?.cancel();
    await _out.close();
  }

  void _emit(int type, List<int> payload, [int seq = 0]) {
    if (!_out.isClosed) _out.add(Frame(type, seq, payload).encode());
  }

  List<int> _status() => [_usb.index, _profile == null ? 0 : 1, _playing ?? 0xFF];
  void _emitStatus() => _emit(Msg.status, _status());

  void _emitReport(int type, int interface, List<int> report) {
    final w = ByteWriter()
      ..u32(_clock.elapsedMicroseconds)
      ..u8(interface)
      ..bytes(report);
    _emit(type, w.take());
  }

  void _activate(Profile p) {
    _stopMacro();
    _release();
    _macros.clear();
    _leds = 0;
    _profile = p;
    _usb = UsbState.detached;
    _emitStatus();
    _usbTimer?.cancel();
    _usbTimer = Timer(enumerationDelay, () {
      _usb = UsbState.configured;
      _emitStatus();
    });
  }

  Status _sendReport(int interface, Uint8List report) {
    final p = _profile;
    if (p == null) return Status.noProfile;
    if (interface >= p.interfaces.length || !p.interfaces[interface].layout.acceptsInput(report)) {
      return Status.badReport;
    }
    if (_usb != UsbState.configured) return Status.usbNotReady;
    _emitReport(Msg.reportSent, interface, report);
    // The pretend host toggles the Caps Lock LED, like a real operating system.
    if (p.interfaces[interface].boot == 1) {
      final caps = report.skip(2).contains(HidKey.capsLock);
      if (caps && !_capsHeld) _emitReport(Msg.hostReport, interface, [_leds ^= 0x02]);
      _capsHeld = caps;
    }
    return Status.ok;
  }

  void _release() {
    final p = _profile;
    if (p == null) return;
    for (final (i, face) in p.interfaces.indexed) {
      for (final r in face.neutral) {
        _sendReport(i, r);
      }
    }
  }

  Status _storeMacro(Uint8List payload) {
    final (slot, steps) = Macro.decode(payload);
    final p = _profile;
    if (p == null) return Status.noProfile;
    if (_playing == slot) return Status.busy;
    final fits = steps.every((s) =>
        s.interface < p.interfaces.length && p.interfaces[s.interface].layout.acceptsInput(s.report));
    if (slot >= macroSlots || !fits) return Status.badMacro;
    _macros[slot] = steps;
    return Status.ok;
  }

  Status _play(int slot, int repeat) {
    final steps = _macros[slot];
    if (steps == null) return Status.badMacro;
    if (_usb != UsbState.configured) return Status.usbNotReady;
    if (_playing != null) return Status.busy;
    _playing = slot;
    _emitStatus();
    // Deadlines are absolute, so small timer delays never add up.
    var i = 0, round = 1, due = _clock.elapsedMicroseconds + steps[0].delayUs;
    void schedule() {
      final wait = due - _clock.elapsedMicroseconds;
      _macroTimer = Timer(Duration(microseconds: wait < 0 ? 0 : wait), () {
        _sendReport(steps[i].interface, steps[i].report);
        if (++i == steps.length) {
          if (repeat != 0 && round++ >= repeat) return _stopMacro();
          i = 0;
          // Guarantees progress to other work even if every delay is zero.
          due += 1000;
        }
        due += steps[i].delayUs;
        schedule();
      });
    }

    schedule();
    return Status.ok;
  }

  void _stopMacro() {
    _macroTimer?.cancel();
    if (_playing == null) return;
    _playing = null;
    _release();
    _emitStatus();
  }
}
