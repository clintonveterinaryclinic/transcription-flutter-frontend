import 'dart:typed_data';

import 'package:frontend/audio/audio_player.dart';

/// Remembers what it should play, without making any sound
class FakePlayer implements AudioPlayer {
  bool isOpen = false;
  final played = <Float32List>[];

  /// If there isn't a speaker
  bool isBroken = false;

  /// If too much is waiting
  bool isFull = false;

  @override
  void start() {
    if (isBroken) throw const AudioPlayerException();
    if (isOpen) throw StateError('It is already open');
    isOpen = true;
  }

  @override
  bool add(Float32List samples) {
    if (!isOpen) throw StateError('It is not open');
    if (isFull) return false;
    played.add(samples);
    return true;
  }

  @override
  void stop() => isOpen = false;
}
