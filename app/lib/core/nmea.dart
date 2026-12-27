import 'dart:convert';
import 'dart:typed_data';

/// One position from the phone. Angles in degrees, lengths in metres, speed in m/s.
class Fix {
  const Fix({
    required this.latitude, required this.longitude, required this.time,
    this.altitude = 0, this.accuracy = 5, this.speed = 0, this.heading = 0,
  });
  final double latitude, longitude, altitude, accuracy, speed, heading;
  final DateTime time;

  String get _clock {
    final t = time.toUtc();
    return '${_two(t.hour)}${_two(t.minute)}${_two(t.second)}.${_two(t.millisecond ~/ 10)}';
  }

  /// The two NMEA 0183 sentences every GPS program understands: position, and speed with date.
  String get nmea {
    final t = time.toUtc();
    final at = '${_angle(latitude, 2, 'N', 'S')},${_angle(longitude, 3, 'E', 'W')}';
    // Phones report accuracy in metres. A receiver's dilution is about a fifth of it.
    final dilution = (accuracy / 5).clamp(.5, 99.9).toStringAsFixed(1);
    final date = '${_two(t.day)}${_two(t.month)}${_two(t.year % 100)}';
    final knots = (speed < 0 ? 0 : speed * 3600 / 1852).toStringAsFixed(1), course = (heading < 0 ? 0 : heading).toStringAsFixed(1);
    // The number of satellites and the geoid height stay empty: phones do not tell.
    return _sentence('GPGGA,$_clock,$at,1,,$dilution,${altitude.toStringAsFixed(1)},M,,M,,') +
        _sentence('GPRMC,$_clock,A,$at,$knots,$course,$date,,,A');
  }

  /// [nmea] in pieces that fit one INPUT message.
  Iterable<Uint8List> get packets sync* {
    final bytes = ascii.encode(nmea);
    for (var i = 0; i < bytes.length; i += 64) {
      yield Uint8List.sublistView(bytes, i, i + 64 < bytes.length ? i + 64 : bytes.length);
    }
  }

  static String _two(int n) => '$n'.padLeft(2, '0');

  static String _sentence(String body) {
    final sum = ascii.encode(body).fold(0, (a, b) => a ^ b);
    return '\$$body*${sum.toRadixString(16).toUpperCase().padLeft(2, '0')}\r\n';
  }

  /// Degrees and minutes. Works in whole ten-thousandths of a minute, so 59.99999 never becomes "60".
  static String _angle(double v, int digits, String positive, String negative) {
    final total = (v.abs() * 600000).round(), minutes = total % 600000;
    return '${'${total ~/ 600000}'.padLeft(digits, '0')}${_two(minutes ~/ 10000)}.${'${minutes % 10000}'.padLeft(4, '0')}'
        ',${v < 0 ? negative : positive}';
  }
}
