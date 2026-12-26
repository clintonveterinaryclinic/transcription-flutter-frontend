import 'dart:async';

import 'package:flutter/foundation.dart';

/// A list that the server keeps up to date, like every room. It sends all of it
/// again on every change.
class LiveList<T> extends ChangeNotifier {
  /// [watch] makes the request. It's called again when the connection is lost.
  LiveList(this._watch) {
    _start();
  }

  static const _retryDelay = Duration(seconds: 5);

  final Stream<List<T>> Function() _watch;
  StreamSubscription<List<T>>? _subscription;
  Timer? _retry;

  /// Null until the server sends them
  List<T>? get all => _all;
  List<T>? _all;

  /// If [all] can't be updated right now. Keeps trying by itself.
  bool get isDisconnected => _isDisconnected;
  bool _isDisconnected = false;

  @override
  void dispose() {
    _retry?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  void _start() {
    _subscription = _watch().listen(
      (all) {
        _all = all;
        _isDisconnected = false;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Unable to watch the list of $T: $e');
        _startAgainLater();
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
