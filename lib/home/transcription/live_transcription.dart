import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:grpc/grpc.dart';

import '../../generated/cvc/transcription/transcription/v1/transcription.pb.dart';
import '../../generated/cvc/transcription/transcription/v1/types.pb.dart';
import 'recorder.dart';

/// A transcription and its text, kept up to date by the server
class LiveTranscription extends ChangeNotifier {
  /// [initial] is shown until the server sends it
  LiveTranscription(this._recorder, Transcription initial)
    : _transcription = initial {
    _start();
  }

  static const _retryDelay = Duration(seconds: 5);

  final Recorder _recorder;
  StreamSubscription<WatchTranscriptionResponse>? _subscription;
  Timer? _retry;

  Transcription get transcription => _transcription;
  Transcription _transcription;

  /// In the order it was said. Null until the server sends it.
  List<TranscriptionChunk>? get chunks => _chunks;
  List<TranscriptionChunk>? _chunks;

  /// What is being said right now, can still change completely. Null if there isn't
  /// anything.
  TranscriptionChunk? get draft => _draft;
  TranscriptionChunk? _draft;

  /// If it can't be updated right now. Keeps trying by itself.
  bool get isDisconnected => _isDisconnected;
  bool _isDisconnected = false;

  /// It doesn't exist on the server
  bool get isGone => _isGone;
  bool _isGone = false;

  @override
  void dispose() {
    _retry?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  void _start() {
    // The first response has all of it, also after connecting again
    var isFirst = true;
    _subscription = _recorder
        .watch(_transcription.uuid)
        .listen(
          (response) {
            _transcription = response.transcription;
            _chunks = [if (!isFirst) ...?_chunks];
            isFirst = false;
            response.newChunks.forEach(_insert);
            _draft = response.hasDraft() ? response.draft : null;
            _isDisconnected = false;
            notifyListeners();
          },
          onError: (Object e) {
            debugPrint('Unable to watch a transcription: $e');
            if (e is GrpcError && e.code == StatusCode.notFound) {
              _isGone = true;
              notifyListeners();
            } else {
              _startAgainLater();
            }
          },
          onDone: _startAgainLater,
          cancelOnError: true,
        );
  }

  /// Around a pause, the last text can come after the first text that follows it
  void _insert(TranscriptionChunk chunk) {
    final chunks = _chunks!;
    var index = chunks.length;
    while (index > 0 && chunks[index - 1].timeDiffMs > chunk.timeDiffMs) {
      index--;
    }
    chunks.insert(index, chunk);
  }

  void _startAgainLater() {
    _isDisconnected = true;
    // It isn't being said anymore by the time we are back
    _draft = null;
    _retry = Timer(_retryDelay, _start);
    notifyListeners();
  }
}
