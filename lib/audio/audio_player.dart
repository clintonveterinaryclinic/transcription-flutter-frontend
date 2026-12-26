import 'package:flutter/foundation.dart';
import 'package:mp_audio_stream/mp_audio_stream.dart';

import 'audio_format.dart';
import 'jitter_buffer.dart';

/// Audio can't be played on this device
class AudioPlayerException implements Exception {
  const AudioPlayerException();

  @override
  String toString() => 'Unable to play audio on this device';
}

/// Plays audio while it's still coming in. Never saves it.
abstract interface class AudioPlayer {
  /// Opens the speaker. Throws an [AudioPlayerException] if it doesn't work.
  void start();

  /// Plays these after what was added before. False if they are dropped, because
  /// too much is waiting already.
  bool add(Float32List samples);

  /// Closes the speaker. Can be started again.
  void stop();
}

/// Plays on the default speaker of the system. There can only be one at a time,
/// they would share the same buffer.
class SpeakerPlayer implements AudioPlayer {
  // More than the jitter buffer allows, so this only fills up if the clock of the
  // speaker is slower than ours
  static const _speakerBuffer = Duration(milliseconds: 400);

  final _speaker = getAudioStream();
  final _clock = Stopwatch()..start();
  late JitterBuffer _buffer;

  @override
  void start() {
    _buffer = JitterBuffer(now: () => _clock.elapsed);
    final int result;
    try {
      result = _speaker.init(
        bufferMilliSec: _speakerBuffer.inMilliseconds,
        waitingBufferMilliSec: _buffer.delay.inMilliseconds,
        sampleRate: sampleRate,
        fadeOnExhaust: true,
      );
    } on ArgumentError catch (e) {
      // The library is missing
      debugPrint('Unable to load the audio library: $e');
      throw const AudioPlayerException();
    }
    if (result != 0) {
      debugPrint('Unable to open the speaker: $result');
      throw const AudioPlayerException();
    }
    _speaker.resume();
  }

  @override
  bool add(Float32List samples) {
    if (!_buffer.add(lengthOf(samples.length))) return false;
    if (_speaker.push(samples) == 0) return true;
    _buffer.onSpeakerFull();
    return false;
  }

  @override
  void stop() => _speaker.uninit();
}
