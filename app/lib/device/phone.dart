import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../core/motion.dart';

/// What the phone itself can add. Replaced in tests.
class Phone {
  const Phone();
  static Phone instance = const Phone();

  bool get isPhone =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  /// Pointer movement while the phone is turned in the hand.
  Stream<(double, double)> pointer() {
    const period = Duration(milliseconds: 20);
    DateTime? last;
    return gyroscopeEventStream(samplingPeriod: period).map((e) {
      // Phones do not keep the asked period exactly. After a gap, do not jump.
      final seconds = last == null ? .02 : e.timestamp.difference(last!).inMicroseconds / 1e6;
      last = e.timestamp;
      return Motion.pointer(e.x, e.z, seconds.clamp(0, .1));
    });
  }

  /// Stick position while the phone is tilted.
  Stream<(double, double)> stick() =>
      accelerometerEventStream(samplingPeriod: const Duration(milliseconds: 30)).map((e) => Motion.stick(e.x, e.y, e.z));
}
