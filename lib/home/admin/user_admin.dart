import '../../generated/cvc/transcription/user/v1/types.pb.dart';
import '../../generated/cvc/transcription/user/v1/user.pbgrpc.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../session.dart';

/// The requests that only admins can make. The server checks that they are one.
/// Searching isn't here, Session.searchForUsers also finds every user for admins.
///
/// All of them throw a [RequestException] if they don't work.
class UserAdmin {
  UserAdmin(this._session);

  final Session _session;

  Future<T> _request<T>(
    String failure,
    Future<T> Function(UserAdminClient client) call,
  ) => _session.request(
    (channel, options) => call(
      UserAdminClient(
        channel,
        options: options,
        interceptors: _session.interceptors,
      ),
    ),
    failure: failure,
  );

  static void _check(bool worked, ProblemList problems, String failure) {
    if (worked) return;
    throw RequestException.fromProblems(problems.problems, fallback: failure);
  }

  /// Adds a user, who can log in right away. The server refuses it without
  /// [privileges].
  Future<User> register({
    required String username,
    required String firstName,
    required String lastName,
    String? alias,
    int? userCode,
    required Privileges? privileges,
    required String password,
  }) async {
    const failure = 'Unable to add the user';
    final response = await _request(
      failure,
      (client) => client.registerUser(
        RegisterUserRequest(
          username: username,
          firstName: firstName,
          lastName: lastName,
          alias: alias,
          userCode: userCode,
          privileges: privileges,
          password: password,
        ),
      ),
    );
    _check(response.hasUser(), response.problems, failure);
    return response.user;
  }

  /// Leaves the ones that are null as they are, and a blank [alias] removes it
  Future<User> updateDetails(
    String uuid, {
    String? firstName,
    String? lastName,
    String? alias,
  }) async {
    const failure = 'Unable to save';
    final response = await _request(
      failure,
      (client) => client.updateUser(
        UpdateUserRequest(
          userUuid: uuid,
          firstName: firstName,
          lastName: lastName,
          alias: alias,
        ),
      ),
    );
    _check(response.hasUser(), response.problems, failure);
    return response.user;
  }

  /// Also logs them out everywhere, and unlocks them
  Future<void> changePassword(String uuid, String password) async {
    const failure = 'Unable to change the password';
    final response = await _request(
      failure,
      (client) => client.changeUserPassword(
        ChangeUserPasswordRequest(userUuid: uuid, password: password),
      ),
    );
    _check(!response.hasProblems(), response.problems, failure);
  }

  /// Unlocks a user who used the wrong password too many times
  Future<void> resetPasswordAttempts(String uuid) async {
    const failure = 'Unable to reset the password attempts';
    final response = await _request(
      failure,
      (client) => client.resetPasswordAttempts(
        ResetPasswordAttemptsRequest(userUuid: uuid),
      ),
    );
    _check(!response.hasProblems(), response.problems, failure);
  }

  /// Also logs them out everywhere
  Future<User> updateState(String uuid, State state) async {
    const failure = 'Unable to change the state';
    final response = await _request(
      failure,
      (client) => client.updateUserState(
        UpdateUserStateRequest(userUuid: uuid, state: state),
      ),
    );
    _check(response.hasUser(), response.problems, failure);
    return response.user;
  }

  Future<User> updatePrivileges(String uuid, Privileges privileges) async {
    const failure = 'Unable to change the privileges';
    final response = await _request(
      failure,
      (client) => client.updateUserPermissions(
        UpdateUserPermissionsRequest(userUuid: uuid, privileges: privileges),
      ),
    );
    _check(response.hasUser(), response.problems, failure);
    return response.user;
  }
}
