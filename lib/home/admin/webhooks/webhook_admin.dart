import '../../../generated/cvc/transcription/util/problem.pb.dart';
import '../../../generated/cvc/transcription/webhook/v1/webhook.pbgrpc.dart';
import '../../../generated/cvc/transcription/webhook/v1/types.pb.dart';
import '../../../session.dart';

/// The requests for webhooks. Only admins can use them, the server checks that they are
/// one.
///
/// All of them throw a [RequestException] if they don't work, except [watch].
class WebhookAdmin {
  WebhookAdmin(this._session);

  final Session _session;

  Future<T> _request<T>(
    String failure,
    Future<T> Function(WebhookAdminClient client) call,
  ) => _session.request(
    (channel, options) => call(
      WebhookAdminClient(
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

  /// Every webhook, and then all of them again every time one changes or is called.
  /// Ends like [Session.watch].
  Stream<List<Webhook>> watch() => _session
      .watch(
        (channel) => WebhookAdminClient(
          channel,
          interceptors: _session.interceptors,
        ).watchWebhooks(WatchWebhooksRequest()),
      )
      .map((response) => response.webhooks);

  /// Without a room or a [verb], the server says that they are missing
  Future<Webhook> add({required String roomUuid, WebhookVerb? verb}) async {
    const failure = 'Unable to add the webhook';
    final response = await _request(
      failure,
      (client) =>
          client.addWebhook(AddWebhookRequest(roomUuid: roomUuid, verb: verb)),
    );
    _check(response.hasWebhook(), response.problems.problems, failure);
    return response.webhook;
  }

  /// Leaves the ones that are null as they are
  Future<Webhook> edit(
    String uuid, {
    String? roomUuid,
    WebhookVerb? verb,
    WebhookState? state,
  }) async {
    const failure = 'Unable to save';
    final response = await _request(
      failure,
      (client) => client.editWebhook(
        EditWebhookRequest(
          webhookUuid: uuid,
          roomUuid: roomUuid,
          verb: verb,
          state: state,
        ),
      ),
    );
    _check(response.hasWebhook(), response.problems.problems, failure);
    return response.webhook;
  }

  /// Can't be undone
  Future<void> delete(String uuid) async {
    const failure = 'Unable to delete the webhook';
    final response = await _request(
      failure,
      (client) => client.deleteWebhook(DeleteWebhookRequest(webhookUuid: uuid)),
    );
    _check(!response.hasProblem(), [response.problem], failure);
  }
}
