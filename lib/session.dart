import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:grpc/grpc.dart';

import 'generated/cvc/transcription/auth/v1/auth.pbgrpc.dart';
import 'generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'generated/cvc/transcription/user/v1/types.pb.dart';
import 'generated/cvc/transcription/user/v1/user.pbgrpc.dart';
import 'generated/cvc/transcription/util/problem.pb.dart';
import 'util/channel.dart';
import 'util/device.dart';
import 'util/secure_store.dart';
import 'util/session_token_interceptor.dart';

/// Why a request didn't work, in words that can be shown to the user
class RequestException implements Exception {
  const RequestException(this.message, {this.problems = const []});

  /// [fallback] is the message if the server didn't say what's wrong
  factory RequestException.fromProblems(
    List<Problem> problems, {
    required String fallback,
  }) {
    // A problem about two fields is sent once for each
    final messages = {for (final p in problems) p.message};
    return RequestException(
      messages.isEmpty ? fallback : messages.join('\n'),
      problems: problems,
    );
  }

  /// [failure] is what didn't work, like Unable to log in
  factory RequestException.fromGrpc(
    GrpcError e, {
    required String host,
    required String failure,
  }) {
    // Only errors that the server sent have details, even if it's an empty list.
    // It also uses UNAVAILABLE, like for a microphone that is unplugged.
    final isFromServer = e.details != null;
    final message = e.message ?? '';
    return RequestException(switch (e.code) {
      StatusCode.deadlineExceeded => 'Unable to reach the server at $host',
      StatusCode.unavailable || StatusCode.unknown
          when !isFromServer || message.isEmpty =>
        'Unable to reach the server at $host',
      _ => '$failure: ${message.isEmpty ? e.codeName : message}',
    });
  }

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
  /// Throws a [RequestException] if it doesn't work.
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
        throw RequestException.fromProblems(
          response.problems.problems,
          fallback: 'Unable to log in',
        );
      }

      await _store.set(_tokenKey, response.sessionToken);
      _token = response.sessionToken;
    } on FormatException {
      throw RequestException('$host is not a valid server');
    } on GrpcError catch (e) {
      debugPrint('Login failed: $e');
      throw RequestException.fromGrpc(
        e,
        host: host,
        failure: 'Unable to log in',
      );
    } on PlatformException catch (e) {
      debugPrint('Unable to save the session: $e');
      throw const RequestException(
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

    await _forget();
  }

  Future<void> _forget() async {
    await _store.remove(_tokenKey);
    _token = null;
    notifyListeners();
  }

  /// Forgets the session if [error] says that the server ended it. [token] is
  /// the one the request was made with, they may have logged in again since.
  void _forgetIfEnded(Object error, String? token) {
    if (error is! GrpcError || error.code != StatusCode.unauthenticated) return;
    if (token != _token) return;
    _forget().catchError(
      (Object e) => debugPrint('Unable to forget session: $e'),
    );
  }

  /// Makes a request as the logged in user. Pass the options and [interceptors]
  /// to the client.
  ///
  /// Throws a [RequestException] that starts with [failure] if the server can't
  /// be reached or refuses it. The problems in the response are up to the caller.
  Future<T> request<T>(
    Future<T> Function(ClientChannel channel, CallOptions options) call, {
    required String failure,
  }) async {
    final host = _host!;
    final token = _token;
    try {
      return await _call(
        host,
        (channel) => call(channel, CallOptions(timeout: _timeout)),
      );
    } on GrpcError catch (e) {
      debugPrint('$failure: $e');
      _forgetIfEnded(e, token);
      throw RequestException.fromGrpc(e, host: host, failure: failure);
    }
  }

  /// Changes the details of the logged in user. Leaves the ones that are null as
  /// they are, and a blank [alias] or [llmContext] removes it.
  ///
  /// The new details are sent to [watchMyDetails]. Throws a [RequestException]
  /// if it doesn't work, then nothing was changed.
  Future<void> updateMyDetails({
    String? firstName,
    String? lastName,
    String? alias,
    String? llmContext,
  }) async {
    const failure = 'Unable to save';
    final response = await request(
      (channel, options) =>
          UserServiceClient(
            channel,
            interceptors: interceptors,
          ).updateMyDetails(
            UpdateMyDetailsRequest(
              firstName: firstName,
              lastName: lastName,
              alias: alias,
              llmContext: llmContext,
            ),
            options: options,
          ),
      failure: failure,
    );
    if (!response.hasUser()) {
      throw RequestException.fromProblems(
        response.problems.problems,
        fallback: failure,
      );
    }
  }

  /// Finds users that have every word of [query] in their name, username, alias
  /// or user code. A blank one matches everyone, but the server limits how many
  /// it sends.
  ///
  /// Needs at least the STAFF privileges. Only admins find users who aren't
  /// active. Throws a [RequestException] if it doesn't work.
  Future<List<User>> searchForUsers(String query) async {
    final response = await request(
      (channel, options) => UserServiceClient(
        channel,
        interceptors: interceptors,
      ).searchForUser(SearchForUserRequest(query: query), options: options),
      failure: 'Unable to search',
    );
    return response.users;
  }

  /// The details of the logged in user, and then again every time they change.
  /// Ends like [watch].
  Stream<WatchMyDetailsResponse> watchMyDetails() => watch(
    (channel) => UserServiceClient(
      channel,
      interceptors: interceptors,
    ).watchMyDetails(WatchMyDetailsRequest()),
  );

  /// Makes a request that keeps getting responses, as the logged in user. Pass
  /// the [interceptors] to the client. It's sent once someone listens, and
  /// canceling that also ends it on the server.
  ///
  /// Ends with an error if the connection is lost. If that's because the server
  /// ended this session, it's also forgotten on this device.
  Stream<T> watch<T>(ResponseStream<T> Function(ClientChannel channel) call) {
    final token = _token;
    late final ClientChannel channel;
    late final StreamSubscription<T> subscription;

    // Not async*, that can't be canceled while it waits for the next response
    late final StreamController<T> responses;
    responses = StreamController(
      onListen: () {
        channel = makeChannel(_host!);
        subscription = call(channel).listen(
          responses.add,
          onError: (Object e) {
            _forgetIfEnded(e, token);
            responses.addError(e);
          },
          onDone: responses.close,
        );
      },
      onCancel: () async {
        await subscription.cancel();
        await channel.terminate();
      },
    );
    return responses.stream;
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
