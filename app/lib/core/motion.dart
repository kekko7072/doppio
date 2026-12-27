import 'dart:math';

/// Turns the phone's movement into pointer movement and stick positions.
/// Axes: x to the right of the screen, y to its top, z towards the face.
abstract final class Motion {
  /// Pointer movement for a turn rate in radians per second, like a laser pointer.
  /// Very slow turns are the hand trembling, so they are ignored.
  static (double, double) pointer(double x, double z, double seconds) {
    double part(double rate) => rate.abs() < .02 ? 0 : -rate * 900 * seconds;
    return (part(z), part(x));
  }

  /// Stick position from gravity in m/s². Held flat is centred; 35 degrees is fully over.
  static (double, double) stick(double x, double y, double z) {
    final g = sqrt(x * x + y * y + z * z);
    if (g < 1) return (0, 0);
    double part(double v) {
      final angle = asin((v / g).clamp(-1, 1)) * 180 / pi;
      return angle.abs() < 3 ? 0 : (angle / 35).clamp(-1, 1).toDouble();
    }

    return (part(-x), part(y));
  }
}
