import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/agent_access.dart';
import '../core/bytes.dart';
import '../core/macro.dart';
import '../core/profile.dart';
import '../core/protocol.dart';
import 'link.dart';

class DongleException implements Exception {
  DongleException(this.message, [this.status]);
  final Status? status;
  final String message;
  @override
  String toString() => message;
}

enum LogKind { info, sent, host, error }

class LogEntry {
  LogEntry(this.kind, this.text) : time = DateTime.now();
  final LogKind kind;
  final String text;
  final DateTime time;
}

/// One connected dongle: commands, live state, macro recording and the log.
class DongleClient extends ChangeNotifier {
  DongleClient(this._link) {
    _sub = _link.frames.listen(_onFrame, onDone: _onClosed);
  }

  static const logLimit = 500;
  final DongleLink _link;
  late final StreamSubscription<Uint8List> _sub;
  final _pending = <int, Completer<Uint8List>>{};
  final log = <LogEntry>[];
  int _seq = 0;

  String get name => _link.name;
  bool connected = true;
  UsbState usb = UsbState.detached;
  Profile? profile;
  int? playingSlot;

  /// Last output report from the host per interface, for example keyboard LEDs.
  final hostReports = <int, Uint8List>{};
  MacroRecorder? _recorder;
  final _clock = Stopwatch()..start();
  bool get recording => _recorder != null;
  int get recordedSteps => _recorder?.steps.length ?? 0;
  bool get ready => connected && usb == UsbState.configured;

  Future<void> start() async {
    final hello = ByteReader(await _request(Msg.hello));
    final version = hello.u8();
    if (version != protocolVersion) throw DongleException('Unsupported protocol version $version');
    _applyStatus(await _request(Msg.statusGet));
  }

  Future<void> setProfile(Profile p) async {
    _recorder = null;
    await _request(Msg.profileSet, p.encode());
    profile = p;
    hostReports.clear();
    _note(LogKind.info, 'Profile "${p.name}" active');
  }

  /// Sends one input report. Failures come back as ERROR events and land in the log.
  void input(List<int> report, [int interface = 0]) {
    if (!connected) return;
    _recorder?.add(interface, report);
    _link.send(Frame(Msg.input, 0, [interface, ...report]).encode()).catchError((Object e) {
      _note(LogKind.error, 'Send failed: $e');
    });
    if (recording) notifyListeners();
  }

  Future<void> releaseAll() => _request(Msg.releaseAll);

  void startRecording() {
    _recorder = MacroRecorder(() => _clock.elapsedMicroseconds);
    notifyListeners();
  }

  /// Ends the recording, or returns null if nothing was sent.
  Macro? stopRecording(String name) {
    final steps = _recorder?.steps ?? [];
    _recorder = null;
    notifyListeners();
    return steps.isEmpty || profile == null ? null : Macro(name: name, profileId: profile!.id, steps: steps);
  }

  Future<void> play(Macro m, {int repeat = 1}) async {
    if (m.profileId != profile?.id) throw DongleException('This macro was recorded with another profile');
    await _request(Msg.macroSet, m.encode(0));
    await _request(Msg.macroPlay, (ByteWriter()..u8(0)..u16(repeat)).take());
  }

  /// Plays [steps] on the dongle's own clock and completes when they are done.
  Future<void> playToEnd(List<MacroStep> steps) async {
    final p = profile;
    if (p == null) throw DongleException('Choose a profile first');
    final fits = steps.every((s) =>
        s.interface < p.interfaces.length && p.interfaces[s.interface].layout.acceptsInput(s.report));
    if (!fits) throw DongleException('A report does not match the active profile');
    await play(Macro(name: '', profileId: p.id, steps: steps));
    final total = steps.fold(0, (sum, s) => sum + s.delayUs);
    await waitFor(() => playingSlot == null, Duration(microseconds: total, seconds: 5));
  }

  Future<void> waitFor(bool Function() done, Duration limit) async {
    final completer = Completer<void>();
    void look() {
      if (completer.isCompleted) return;
      if (!connected) {
        completer.completeError(DongleException('Disconnected'));
      } else if (done()) {
        completer.complete();
      }
    }

    addListener(look);
    look();
    try {
      await completer.future.timeout(limit);
    } on TimeoutException {
      throw DongleException('The dongle took too long');
    } finally {
      removeListener(look);
    }
  }

  Future<void> stopMacro() => _request(Msg.macroStop);
  Future<void> disconnect() => _link.close();

  /// The MCP server inside the dongle, or null if this dongle has none.
  Future<DongleAgent?> dongleAgent() async {
    try {
      return DongleAgent.decode(await _request(Msg.agentGet));
    } on DongleException catch (e) {
      if (e.status == Status.unsupported) return null;
      rethrow;
    }
  }

  Future<void> setDongleAgent(List<int> payload) => _request(Msg.agentSet, payload);

  void clearLog() {
    log.clear();
    notifyListeners();
  }

  Future<Uint8List> _request(int type, [List<int> payload = const []]) async {
    if (!connected) throw DongleException('Not connected');
    _seq = _seq % 255 + 1;
    final seq = _seq, done = Completer<Uint8List>();
    _pending[seq] = done;
    try {
      await _link.send(Frame(type, seq, payload).encode());
      return await done.future.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      throw DongleException('The dongle did not answer');
    } finally {
      _pending.remove(seq);
    }
  }

  void _onFrame(Uint8List data) {
    try {
      final f = Frame.decode(data), r = ByteReader(f.payload);
      switch (f.type) {
        case Msg.response:
          final status = Status.of(r.u8()), pending = _pending.remove(f.seq);
          if (pending == null) return;
          status == Status.ok
              ? pending.complete(r.rest())
              : pending.completeError(DongleException(status.message, status));
        case Msg.status:
          _applyStatus(f.payload);
        case Msg.reportSent:
          r.u32();
          final i = r.u8();
          _note(LogKind.sent, '#$i ${toHex(r.rest())}');
        case Msg.hostReport:
          r.u32();
          final i = r.u8(), report = r.rest();
          hostReports[i] = report;
          _note(LogKind.host, '#$i ${toHex(report)}');
        case Msg.error:
          _note(LogKind.error, Status.of(r.u8()).message);
      }
    } on FormatException catch (e) {
      _note(LogKind.error, 'Unreadable message: ${e.message}');
    }
  }

  void _applyStatus(Uint8List payload) {
    final r = ByteReader(payload), state = UsbState.of(r.u8());
    r.u8();
    final slot = r.u8();
    playingSlot = slot == 0xFF ? null : slot;
    if (state != usb) {
      usb = state;
      _note(LogKind.info, 'USB ${state.name}');
    } else {
      notifyListeners();
    }
  }

  void _note(LogKind kind, String text) {
    log.add(LogEntry(kind, text));
    if (log.length > logLimit) log.removeRange(0, log.length - logLimit);
    notifyListeners();
  }

  void _onClosed() {
    connected = false;
    usb = UsbState.detached;
    playingSlot = null;
    _recorder = null;
    for (final c in _pending.values) {
      c.completeError(DongleException('Disconnected'));
    }
    _pending.clear();
    _note(LogKind.info, 'Disconnected');
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
