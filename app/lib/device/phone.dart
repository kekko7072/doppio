import 'package:flutter/foundation.dart';
import 'package:geolocator_android/geolocator_android.dart' show AndroidSettings;
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../core/motion.dart';
import '../core/nmea.dart';

/// What the phone itself can add. Replaced in tests.
class Phone {
  const Phone();
  static Phone instance = const Phone();

  bool get isPhone =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  bool get hasPosition =>
      kIsWeb || isPhone || defaultTargetPlatform == TargetPlatform.macOS;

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

  /// The phone's position, about once a second. Asks for permission the first time.
  Stream<Fix> position() async* {
    if (!hasPosition) throw StateError('This computer cannot share a position');
    final gps = GeolocatorPlatform.instance;
    if (!await gps.isLocationServiceEnabled()) throw StateError('Turn on location on this phone');
    var allowed = await gps.checkPermission();
    if (allowed == LocationPermission.denied) allowed = await gps.requestPermission();
    if (allowed == LocationPermission.denied || allowed == LocationPermission.deniedForever) {
      throw StateError('Allow location for Doppio in the settings');
    }
    final settings = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(accuracy: LocationAccuracy.best, intervalDuration: const Duration(seconds: 1), useMSLAltitude: true)
        : const LocationSettings(accuracy: LocationAccuracy.best);
    yield* gps.getPositionStream(locationSettings: settings).map((p) => Fix(
          latitude: p.latitude, longitude: p.longitude, time: p.timestamp,
          altitude: p.altitude, accuracy: p.accuracy, speed: p.speed, heading: p.heading,
        ));
  }

  /// Stick position while the phone is tilted.
  Stream<(double, double)> stick() =>
      accelerometerEventStream(samplingPeriod: const Duration(milliseconds: 30)).map((e) => Motion.stick(e.x, e.y, e.z));
}
