import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:grpc/grpc.dart';

import 'generated/cvc/transcription/auth/v1/auth.pbgrpc.dart';
import 'generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'generated/cvc/transcription/util/problem.pb.dart';
import 'util/channel.dart';
import 'util/device.dart';
import 'util/secure_store.dart';
import 'util/session_token_interceptor.dart';

/// Why a login didn't work, in words that can be shown to the user
class LoginException implements Exception {
  const LoginException(this.message, {this.problems = const []});

  /// Everything that went wrong
  final String message;

  /// What the server didn't accept, to show next to the inputs. Empty if it
  /// failed for another reason, like not reaching the server.
  final List<Problem> problems;

  @override
  String toString() => message;
}

/// Who is logged in and to which server. Kept on disk between launches.
class Session extends ChangeNotifier {
  static const _store = SecureStore();
  static const _hostKey = 'host';
  static const _tokenKey = 'session_token';

  static const _timeout = Duration(seconds: 10);

  /// Server that was last used, or null if there hasn't been one
  String? get host => _host;
  String? _host;

  String? _token;
  bool get isLoggedIn => _token != null;

  /// Pass these to every gRPC client, so its requests have the session token
  late final List<ClientInterceptor> interceptors = List.unmodifiable([
    SessionTokenInterceptor(() => _token),
  ]);

  /// Loads what was saved by the last launch
  Future<void> load() async {
    try {
      _host = await _store.get(_hostKey);
      _token = await _store.get(_tokenKey);
    } on PlatformException catch (e) {
      // Start logged out. Logging in will tell the user about it.
      debugPrint('Unable to read the saved session: $e');
    }
    notifyListeners();
  }

  /// Logs in with either [username] or [userCode], the server rejects both.
  ///
  /// Throws a [LoginException] if it doesn't work.
  Future<void> login({
    required String host,
    String? username,
    int? userCode,
    required String password,
  }) async {
    try {
      // Before logging in, so broken storage doesn't use up a session
      await _store.set(_hostKey, host);
      _host = host;

      final response = await _call(
        host,
        (channel) => NoAuthClient(channel, interceptors: interceptors).login(
          LoginRequest(
            username: username,
            userCode: userCode,
            password: password,
            device: deviceName(),
          ),
          options: CallOptions(timeout: _timeout),
        ),
      );
      if (!response.hasSessionToken()) {
        // A wrong password has the same message for both fields
        final problems = response.problems.problems;
        final messages = {for (final p in problems) p.message};
        throw LoginException(
          messages.isEmpty ? 'Unable to log in' : messages.join('\n'),
          problems: problems,
        );
      }

      await _store.set(_tokenKey, response.sessionToken);
      _token = response.sessionToken;
    } on FormatException {
      throw LoginException('$host is not a valid server');
    } on GrpcError catch (e) {
      debugPrint('Login failed: $e');
      throw LoginException(switch (e.code) {
        StatusCode.unavailable ||
        StatusCode.deadlineExceeded => 'Unable to reach the server at $host',
        _ => 'Unable to log in: ${e.message ?? e.codeName}',
      });
    } on PlatformException catch (e) {
      debugPrint('Unable to save the session: $e');
      throw const LoginException(
        'Unable to use secure storage on this device, so you can\'t be logged in',
      );
    }
    notifyListeners();
  }

  /// Ends the session on the server, and forgets it on this device
  Future<void> logout() async {
    final host = _host;
    if (host == null || !isLoggedIn) return;

    try {
      await _call(
        host,
        (channel) => AuthClient(channel, interceptors: interceptors).logoutHere(
          LogoutHereRequest(),
          options: CallOptions(timeout: _timeout),
        ),
      );
    } on GrpcError catch (e) {
      // Still log out here. The session expires on the server by itself.
      debugPrint('Unable to end the session on the server: $e');
    }

    await _store.remove(_tokenKey);
    _token = null;
    notifyListeners();
  }

  static Future<T> _call<T>(
    String host,
    Future<T> Function(ClientChannel channel) call,
  ) async {
    final channel = makeChannel(host);
    try {
      return await call(channel);
    } finally {
      await channel.shutdown();
    }
  }
}
