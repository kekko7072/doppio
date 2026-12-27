import 'dart:typed_data';

/// Moves whole protocol frames to and from a dongle.
abstract interface class DongleLink {
  String get name;

  /// Encoded frames from the dongle. Closes when the connection drops.
  Stream<Uint8List> get frames;
  Future<void> send(Uint8List frame);
  Future<void> close();
}
