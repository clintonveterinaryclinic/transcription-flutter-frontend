import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import 'microphone_admin.dart';

/// Every microphone server with its microphones, kept up to date by the server
class MicrophoneServers extends ChangeNotifier {
  MicrophoneServers(this._admin) {
    _watch();
  }

  static const _retryDelay = Duration(seconds: 5);

  final MicrophoneAdmin _admin;
  StreamSubscription<List<MicrophoneServer>>? _subscription;
  Timer? _retry;

  /// Null until the server sends them
  List<MicrophoneServer>? get all => _all;
  List<MicrophoneServer>? _all;

  /// If [all] can't be updated right now. Keeps trying by itself.
  bool get isDisconnected => _isDisconnected;
  bool _isDisconnected = false;

  @override
  void dispose() {
    _retry?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  void _watch() {
    _subscription = _admin.watchServers().listen(
      (servers) {
        _all = servers;
        _isDisconnected = false;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Unable to watch the microphone servers: $e');
        _watchAgainLater();
      },
      onDone: _watchAgainLater,
      cancelOnError: true,
    );
  }

  void _watchAgainLater() {
    _isDisconnected = true;
    _retry = Timer(_retryDelay, _watch);
    notifyListeners();
  }
}
