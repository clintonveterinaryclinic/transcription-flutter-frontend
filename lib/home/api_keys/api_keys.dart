import 'package:fixnum/fixnum.dart';

import '../../generated/cvc/transcription/apikey/v1/apikey.pbgrpc.dart';
import '../../generated/cvc/transcription/apikey/v1/types.pb.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../session.dart';

/// The requests for API keys. A device or program uses one to make requests without
/// logging in.
///
/// All of them throw a [RequestException] if they don't work, except [watch].
class ApiKeys {
  /// Only their own ones
  ApiKeys.mine(this._session) : isForEveryone = false;

  /// The ones of every user. Only admins can use them, the server checks that they are
  /// one.
  ApiKeys.everyone(this._session) : isForEveryone = true;

  final Session _session;

  /// If these are the ones of every user, also their own
  final bool isForEveryone;

  /// Both services have the same requests, but the generated clients don't share a type
  Future<T> _request<T>(
    String failure, {
    required Future<T> Function(ApiKeyServiceClient client) mine,
    required Future<T> Function(ApiKeyAdminClient client) everyone,
  }) => _session.request(
    (channel, options) => isForEveryone
        ? everyone(
            ApiKeyAdminClient(
              channel,
              options: options,
              interceptors: _session.interceptors,
            ),
          )
        : mine(
            ApiKeyServiceClient(
              channel,
              options: options,
              interceptors: _session.interceptors,
            ),
          ),
    failure: failure,
  );

  static void _check(bool worked, List<Problem> problems, String failure) {
    if (worked) return;
    throw RequestException.fromProblems(problems, fallback: failure);
  }

  /// All of them, and then again every time one changes. Ends like [Session.watch].
  Stream<List<ApiKey>> watch() => _session
      .watch(
        (channel) => isForEveryone
            ? ApiKeyAdminClient(
                channel,
                interceptors: _session.interceptors,
              ).watchApiKeys(WatchApiKeysRequest())
            : ApiKeyServiceClient(
                channel,
                interceptors: _session.interceptors,
              ).watchApiKeys(WatchApiKeysRequest()),
      )
      .map((response) => response.apiKeys);

  /// Makes one for themselves, nobody can do that for someone else. The key in the
  /// response is only sent this once, so show it. Don't keep or log it.
  ///
  /// [expiration] is a Unix timestamp in seconds. Without it or [never], the server says
  /// that it's missing.
  Future<CreatedApiKey> create({
    required String name,
    String? description,
    Int64? expiration,
    bool never = false,
  }) async {
    const failure = 'Unable to create the API key';
    final response = await _session.request(
      (channel, options) =>
          ApiKeyServiceClient(
            channel,
            interceptors: _session.interceptors,
          ).createApiKey(
            CreateApiKeyRequest(
              name: name,
              description: description,
              expiration: expiration,
              never: never ? true : null,
            ),
            options: options,
          ),
      failure: failure,
    );
    _check(response.hasCreated(), response.problems.problems, failure);
    return response.created;
  }

  /// It stops working until it's resumed
  Future<void> pause(String uuid) async {
    const failure = 'Unable to pause the API key';
    final request = PauseApiKeyRequest(apiKeyUuid: uuid);
    final response = await _request(
      failure,
      mine: (client) => client.pauseApiKey(request),
      everyone: (client) => client.pauseApiKey(request),
    );
    _check(response.hasApiKey(), response.problems.problems, failure);
  }

  Future<void> resume(String uuid) async {
    const failure = 'Unable to resume the API key';
    final request = ResumeApiKeyRequest(apiKeyUuid: uuid);
    final response = await _request(
      failure,
      mine: (client) => client.resumeApiKey(request),
      everyone: (client) => client.resumeApiKey(request),
    );
    _check(response.hasApiKey(), response.problems.problems, failure);
  }

  /// Can't be undone
  Future<void> delete(String uuid) async {
    const failure = 'Unable to delete the API key';
    final request = DeleteApiKeyRequest(apiKeyUuid: uuid);
    final response = await _request(
      failure,
      mine: (client) => client.deleteApiKey(request),
      everyone: (client) => client.deleteApiKey(request),
    );
    _check(!response.hasProblem(), [response.problem], failure);
  }

  /// If [isForEveryone], this pauses the ones of every user
  Future<void> pauseAll() async {
    const failure = 'Unable to pause the API keys';
    final request = PauseAllApiKeysRequest();
    final response = await _request(
      failure,
      mine: (client) => client.pauseAllApiKeys(request),
      everyone: (client) => client.pauseAllApiKeys(request),
    );
    _check(!response.hasProblem(), [response.problem], failure);
  }

  /// If [isForEveryone], this deletes the ones of every user. Can't be undone.
  Future<void> deleteAll() async {
    const failure = 'Unable to delete the API keys';
    final request = DeleteAllApiKeysRequest();
    final response = await _request(
      failure,
      mine: (client) => client.deleteAllApiKeys(request),
      everyone: (client) => client.deleteAllApiKeys(request),
    );
    _check(!response.hasProblem(), [response.problem], failure);
  }
}
