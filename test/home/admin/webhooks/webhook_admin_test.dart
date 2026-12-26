import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/generated/cvc/transcription/webhook/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/webhook/v1/webhook.pbgrpc.dart';
import 'package:frontend/home/admin/webhooks/webhook_admin.dart';
import 'package:frontend/session.dart';

class FakeNoAuth extends NoAuthServiceBase {
  @override
  Future<LoginResponse> login(ServiceCall call, LoginRequest request) async =>
      LoginResponse(sessionToken: 'abc');
}

class FakeWebhooks extends WebhookAdminServiceBase {
  final webhooks = StreamController<WatchWebhooksResponse>();

  AddWebhookRequest? added;
  EditWebhookRequest? edited;
  DeleteWebhookRequest? deleted;

  /// What every request answers
  Problem? problem;
  ProblemList? get _problems =>
      problem == null ? null : ProblemList(problems: [problem!]);

  @override
  Stream<WatchWebhooksResponse> watchWebhooks(
    ServiceCall call,
    WatchWebhooksRequest request,
  ) => webhooks.stream;

  @override
  Future<AddWebhookResponse> addWebhook(
    ServiceCall call,
    AddWebhookRequest request,
  ) async {
    added = request;
    return problem == null
        ? AddWebhookResponse(webhook: Webhook(uuid: 'new'))
        : AddWebhookResponse(problems: _problems);
  }

  @override
  Future<EditWebhookResponse> editWebhook(
    ServiceCall call,
    EditWebhookRequest request,
  ) async {
    edited = request;
    return problem == null
        ? EditWebhookResponse(webhook: Webhook(uuid: request.webhookUuid))
        : EditWebhookResponse(problems: _problems);
  }

  @override
  Future<DeleteWebhookResponse> deleteWebhook(
    ServiceCall call,
    DeleteWebhookRequest request,
  ) async {
    deleted = request;
    return DeleteWebhookResponse(problem: problem);
  }
}

void main() {
  late FakeWebhooks webhooks;
  late WebhookAdmin admin;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    webhooks = FakeWebhooks();
    final server = Server.create(services: [FakeNoAuth(), webhooks]);
    await server.serve(address: '127.0.0.1', port: 0);
    addTearDown(server.shutdown);
    final session = Session();
    await session.login(
      host: '127.0.0.1:${server.port}',
      username: 'alex',
      password: 'right',
    );
    admin = WebhookAdmin(session);
  });

  test('gets every webhook on every change', () async {
    webhooks.webhooks
      ..add(WatchWebhooksResponse())
      ..add(WatchWebhooksResponse(webhooks: [Webhook(uuid: 'a')]));
    await expectLater(
      admin.watch().map((all) => [for (final webhook in all) webhook.uuid]),
      emitsInOrder([
        isEmpty,
        ['a'],
      ]),
    );
  });

  test('adds a webhook', () async {
    final added = await admin.add(roomUuid: 'room', verb: WebhookVerb.PAUSE);
    expect(added.uuid, 'new');
    expect(webhooks.added!.roomUuid, 'room');
    expect(webhooks.added!.verb, WebhookVerb.PAUSE);
  });

  test('only sends what is edited', () async {
    await admin.edit('a', state: WebhookState.DISABLED);
    expect(webhooks.edited!.webhookUuid, 'a');
    expect(webhooks.edited!.state, WebhookState.DISABLED);
    expect(webhooks.edited!.hasRoomUuid(), isFalse);
    expect(webhooks.edited!.hasVerb(), isFalse);

    await admin.edit('a', roomUuid: 'room', verb: WebhookVerb.STOP);
    expect(webhooks.edited!.roomUuid, 'room');
    expect(webhooks.edited!.verb, WebhookVerb.STOP);
    expect(webhooks.edited!.hasState(), isFalse);
  });

  test('deletes a webhook', () async {
    await admin.delete('a');
    expect(webhooks.deleted!.webhookUuid, 'a');
  });

  test('throws the problems', () async {
    webhooks.problem = Problem(field_3: Field.VERB, message: 'Required');
    for (final request in [
      () => admin.add(roomUuid: 'room'),
      () => admin.edit('a', roomUuid: 'room'),
      () => admin.delete('a'),
    ]) {
      await expectLater(
        request(),
        throwsA(
          isA<RequestException>()
              .having((e) => e.message, 'message', 'Required')
              .having((e) => e.problems.single.field_3, 'field', Field.VERB),
        ),
      );
    }
  });
}
