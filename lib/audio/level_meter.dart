import 'dart:math';
import 'dart:typed_data';

import 'audio_format.dart';

/// How loud the audio is right now
class AudioLevel {
  const AudioLevel(
    this.decibels, {
    this.isTooLoud = false,
    this.isSilent = false,
  });

  /// From [LevelMeter.minDecibels] to 0, which is the loudest it can be
  final double decibels;

  /// If it's as loud as it can be, so it sounds distorted
  final bool isTooLoud;

  /// If there hasn't been any sound for a while
  final bool isSilent;
}

/// Measures how loud audio is. Everything is timed with the audio itself, not
/// with a clock.
class LevelMeter {
  static const minDecibels = -60.0;

  /// The microphone server limits audio that gets too loud, so it doesn't have to
  /// reach 0
  static const _tooLoudDecibels = -1.0;

  // So it can still be seen when it was only one sample
  static const _showTooLoud = 1.0;

  // People pause when they talk
  static const _silentAfter = 2.0;

  // Falls slower than the audio, so it can be read
  static const _fallPerSecond = 40.0;

  double _decibels = minDecibels;

  // In seconds
  double _sinceTooLoud = double.infinity;
  double _sinceSound = 0;

  AudioLevel add(Float32List samples) {
    var peak = 0.0;
    for (final sample in samples) {
      peak = max(peak, sample.abs());
    }
    final decibels = peak == 0 ? minDecibels : 20 * log(peak) / ln10;

    final seconds = samples.length / sampleRate;
    _decibels = max(decibels, _decibels - _fallPerSecond * seconds);
    _decibels = _decibels.clamp(minDecibels, 0);
    _sinceTooLoud = decibels >= _tooLoudDecibels ? 0 : _sinceTooLoud + seconds;
    _sinceSound = decibels > minDecibels ? 0 : _sinceSound + seconds;
    return AudioLevel(
      _decibels,
      isTooLoud: _sinceTooLoud < _showTooLoud,
      isSilent: _sinceSound >= _silentAfter,
    );
  }
}
