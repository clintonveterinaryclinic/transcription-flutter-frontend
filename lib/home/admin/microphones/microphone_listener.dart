import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../audio/audio_format.dart';
import '../../../audio/audio_player.dart';
import '../../../audio/lateness.dart';
import '../../../audio/level_meter.dart';
import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import '../../../session.dart';
import 'microphone_admin.dart';

/// What was heard last, for the level meter
typedef Heard = ({AudioLevel level, bool isLosingAudio});

/// Plays what a microphone hears, one microphone at a time. Nothing is saved.
class MicrophoneListener extends ChangeNotifier {
  /// [now] is the time since some moment, from a clock that is never changed
  MicrophoneListener(this._admin, this._player, {Duration Function()? now})
    : _now = now ?? _stopwatch();

  static Duration Function() _stopwatch() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsed;
  }

  // Chunks are at most 100 ms, so something is wrong after this
  static const _stalledAfter = Duration(seconds: 2);

  // Audio that is later than this isn't live anymore
  static const _maxLateness = Duration(seconds: 1);

  // Starting again gets rid of everything that is on its way
  static const _restartAfter = Duration(seconds: 5);

  static const _showLost = 3 * sampleRate;

  final MicrophoneAdmin _admin;
  final AudioPlayer _player;
  final Duration Function() _now;
  StreamSubscription<AudioChunk>? _subscription;
  Timer? _stalled;

  /// The microphone that is listened to, or null if there isn't one
  MicrophoneId? get current => _current;
  MicrophoneId? _current;

  /// Name of [current], or of the last one if it's null
  String get name => _name;
  String _name = '';

  /// Why it stopped, unless that was on purpose
  String? get stoppedBecause => _stoppedBecause;
  String? _stoppedBecause;

  /// Changes with every chunk, so it isn't part of this notifier. Null if there
  /// isn't any audio coming in.
  ValueListenable<Heard?> get heard => _heard;
  final _heard = ValueNotifier<Heard?>(null);

  @override
  void dispose() {
    _close();
    _heard.dispose();
    super.dispose();
  }

  /// Stops listening to the other one first
  void start(MicrophoneId id, String name) {
    _close();
    _name = name;
    _stoppedBecause = null;
    try {
      // Before the request, so the microphone isn't opened for nothing
      _player.start();
      _current = id;
      _listen(id);
    } on AudioPlayerException catch (e) {
      _stoppedBecause = '$e';
    }
    notifyListeners();
  }

  /// Without [because], it also clears the last reason
  void stop({String? because}) {
    _close();
    _stoppedBecause = because;
    notifyListeners();
  }

  void _listen(MicrophoneId id) {
    final meter = LevelMeter();
    final lateness = Lateness(_now);
    var expected = 0;
    var lostUntil = 0;
    Duration? lateSince;

    void onChunk(AudioChunk chunk) {
      final samples = decodeSamples(chunk.samples);
      final firstSample = chunk.firstSample.toInt();

      final isLate = lateness.measure(firstSample) > _maxLateness;
      if (isLate) {
        lateSince ??= _now();
        if (_now() - lateSince! >= _restartAfter) {
          _cancel();
          _listen(id);
          return;
        }
      } else {
        lateSince = null;
      }

      final wasPlayed = !isLate && _player.add(samples);
      if (firstSample > expected || !wasPlayed) {
        lostUntil = firstSample + _showLost;
      }
      expected = firstSample + samples.length;

      _stalled?.cancel();
      _stalled = Timer(_stalledAfter, () => _heard.value = null);
      _heard.value = (
        level: meter.add(samples),
        isLosingAudio: firstSample < lostUntil,
      );
    }

    _subscription = _admin
        .streamAudio(id)
        .listen(
          onChunk,
          onError: (Object e) => stop(
            because: e is RequestException ? e.message : 'Unable to listen: $e',
          ),
          onDone: () => stop(because: 'The server stopped sending audio'),
          cancelOnError: true,
        );
  }

  void _cancel() {
    _subscription?.cancel().catchError(
      (Object e) => debugPrint('Unable to stop the audio stream: $e'),
    );
    _subscription = null;
    _stalled?.cancel();
    _heard.value = null;
  }

  void _close() {
    if (_current == null) return;
    _current = null;
    _cancel();
    _player.stop();
  }
}
