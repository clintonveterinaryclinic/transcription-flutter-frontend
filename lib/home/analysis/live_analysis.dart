import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:grpc/grpc.dart';

import '../../generated/cvc/transcription/analysis/v1/types.pb.dart';
import 'analyses.dart';

/// An analysis and its answers, kept up to date by the server
class LiveAnalysis extends ChangeNotifier {
  /// [initial] is shown until the server sends it
  LiveAnalysis(this._analyses, Analysis initial) : _analysis = initial {
    _start();
  }

  static const _retryDelay = Duration(seconds: 5);

  final Analyses _analyses;
  StreamSubscription<Analysis>? _subscription;
  Timer? _retry;

  Analysis get analysis => _analysis;
  Analysis _analysis;

  /// If the server sent it, so the questions are there
  bool get isLoaded => _isLoaded;
  bool _isLoaded = false;

  /// If it can't be updated right now. Keeps trying by itself.
  bool get isDisconnected => _isDisconnected;
  bool _isDisconnected = false;

  /// It doesn't exist on the server
  bool get isGone => _isGone;
  bool _isGone = false;

  /// How often the server sent it
  int _received = 0;
  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    _retry?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  /// Makes a request that changes it, and shows the result right away. Otherwise someone
  /// could copy the old answers before the server sends the new ones.
  Future<void> change(Future<Analysis> Function() request) async {
    final received = _received;
    final changed = await request();
    // What came in the meantime can be newer
    if (_isDisposed || _received != received || changed.questions.isEmpty) {
      return;
    }
    _analysis = changed;
    notifyListeners();
  }

  void _start() {
    _subscription = _analyses
        .watch(_analysis.uuid)
        .listen(
          (analysis) {
            _received++;
            _analysis = analysis;
            _isLoaded = true;
            _isDisconnected = false;
            notifyListeners();
          },
          onError: (Object e) {
            debugPrint('Unable to watch an analysis: $e');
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

  void _startAgainLater() {
    _isDisconnected = true;
    _retry = Timer(_retryDelay, _start);
    notifyListeners();
  }
}
