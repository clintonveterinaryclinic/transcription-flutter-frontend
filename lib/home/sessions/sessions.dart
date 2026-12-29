import '../../generated/cvc/transcription/auth/v1/auth.pbgrpc.dart';
import '../../generated/cvc/transcription/auth/v1/types.pb.dart' as auth;
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../session.dart';

void _check(bool hasProblem, Problem problem, String failure) {
  if (!hasProblem) return;
  throw RequestException.fromProblems([problem], fallback: failure);
}

/// The requests for your own sessions, one for each device where you are logged in.
///
/// All of them throw a [RequestException] if they don't work, except [watch].
class MySessions {
  MySessions(this._session);

  final Session _session;

  /// All of them, and then again every time one changes or expires. The one that expires
  /// first is at the top. Ends like [Session.watch].
  Stream<List<auth.Session>> watch() => _session
      .watch(
        (channel) => AuthClient(
          channel,
          interceptors: _session.interceptors,
        ).watchSessions(GetSessionsRequest()),
      )
      .map((response) => response.sessions);

  /// Ends one of them
  Future<void> logout(String uuid) async {
    const failure = 'Unable to log out';
    final response = await _session.request(
      (channel, options) =>
          AuthClient(
            channel,
            interceptors: _session.interceptors,
          ).logoutSomewhere(
            LogoutSomewhereRequest(sessionUuid: uuid),
            options: options,
          ),
      failure: failure,
    );
    _check(response.hasProblem(), response.problem, failure);
  }

  /// Ends all of them, also this one
  Future<void> logoutEverywhere() async {
    const failure = 'Unable to log out';
    final response = await _session.request(
      (channel, options) => AuthClient(
        channel,
        interceptors: _session.interceptors,
      ).logoutEverywhere(LogoutEverywhereRequest(), options: options),
      failure: failure,
    );
    _check(response.hasProblem(), response.problem, failure);
  }
}

/// The requests for the sessions of every user. Only admins can use them, the server
/// checks that they are one.
///
/// All of them throw a [RequestException] if they don't work, except [watch].
class SessionAdmin {
  SessionAdmin(this._session);

  final Session _session;

  Future<T> _request<T>(
    String failure,
    Future<T> Function(SessionAdminClient client) call,
  ) => _session.request(
    (channel, options) => call(
      SessionAdminClient(
        channel,
        options: options,
        interceptors: _session.interceptors,
      ),
    ),
    failure: failure,
  );

  /// Everyone who is logged in somewhere, sorted by username, and then again every time
  /// something changes. Ends like [Session.watch].
  Stream<List<auth.UserSessions>> watch() => _session
      .watch(
        (channel) => SessionAdminClient(
          channel,
          interceptors: _session.interceptors,
        ).watchSessions(WatchAllSessionsRequest()),
      )
      .map((response) => response.users);

  /// Ends one session of a user
  Future<void> logout(String userUuid, String sessionUuid) async {
    const failure = 'Unable to log out this device';
    final response = await _request(
      failure,
      (client) => client.logoutSession(
        LogoutSessionRequest(userUuid: userUuid, sessionUuid: sessionUuid),
      ),
    );
    _check(response.hasProblem(), response.problem, failure);
  }

  /// Ends all sessions of a user
  Future<void> logoutUser(String userUuid) async {
    const failure = 'Unable to log out this user';
    final response = await _request(
      failure,
      (client) => client.logoutUser(LogoutUserRequest(userUuid: userUuid)),
    );
    _check(response.hasProblem(), response.problem, failure);
  }
}
