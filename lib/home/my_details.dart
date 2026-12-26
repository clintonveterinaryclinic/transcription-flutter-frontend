import 'dart:async';

import 'package:flutter/foundation.dart';

import '../generated/cvc/transcription/user/v1/types.pb.dart';
import '../generated/cvc/transcription/user/v1/user.pb.dart';
import '../session.dart';

/// Details of the logged in user, kept up to date by the server
class MyDetails extends ChangeNotifier {
  MyDetails(this._session) {
    _watch();
  }

  static const _retryDelay = Duration(seconds: 5);

  final Session _session;
  StreamSubscription<WatchMyDetailsResponse>? _subscription;
  Timer? _retry;

  /// Null until the server sends them
  User? get user => _user;
  User? _user;

  /// What the AI should know about them in a chat, written by themselves. Blank if
  /// there isn't anything.
  String get llmContext => _llmContext;
  String _llmContext = '';

  /// If [user] can't be updated right now. Keeps trying by itself.
  bool get isDisconnected => _isDisconnected;
  bool _isDisconnected = false;

  /// Or higher
  bool get isStaff => (_user?.privileges.value ?? 0) >= Privileges.STAFF.value;

  /// Or higher
  bool get isDoctor =>
      (_user?.privileges.value ?? 0) >= Privileges.DOCTOR.value;

  bool get isAdmin => _user?.privileges == Privileges.ADMIN;

  @override
  void dispose() {
    _retry?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  void _watch() {
    _subscription = _session.watchMyDetails().listen(
      (response) {
        _user = response.details;
        _llmContext = response.llmContext;
        _isDisconnected = false;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Unable to watch my details: $e');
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
