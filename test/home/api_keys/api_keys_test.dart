import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/apikey/v1/apikey.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/apikey/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/api_keys/api_keys.dart';
import 'package:frontend/session.dart';

class FakeNoAuth extends NoAuthServiceBase {
  @override
  Future<LoginResponse> login(ServiceCall call, LoginRequest request) async =>
      LoginResponse(sessionToken: 'abc');
}

/// What both services got, and what they answer
class Backend {
  /// The service and what was asked for
  final requests = <(String, String)>[];

  /// The headers of the last request
  Map<String, String>? metadata;

  final created = <CreateApiKeyRequest>[];

  /// What every request answers
  Problem? problem;
  ProblemList? get problems =>
      problem == null ? null : ProblemList(problems: [problem!]);
  ApiKey? get apiKey => problem == null ? ApiKey(uuid: 'a') : null;

  void got(ServiceCall call, String service, String request) {
    metadata = call.clientMetadata;
    requests.add((service, request));
  }
}

class FakeMine extends ApiKeyServiceBase {
  FakeMine(this.backend);
  final Backend backend;

  void _got(ServiceCall call, String request) =>
      backend.got(call, 'mine', request);

  @override
  Future<CreateApiKeyResponse> createApiKey(
    ServiceCall call,
    CreateApiKeyRequest request,
  ) async {
    _got(call, 'create');
    backend.created.add(request);
    return backend.problem == null
        ? CreateApiKeyResponse(created: CreatedApiKey(key: 'a.secret'))
        : CreateApiKeyResponse(problems: backend.problems);
  }

  // The app has a session token, so it never asks for this
  @override
  Future<GetThisApiKeyDetailsResponse> getThisApiKeyDetails(
    ServiceCall call,
    GetThisApiKeyDetailsRequest request,
  ) => throw const GrpcError.permissionDenied();

  @override
  Stream<WatchApiKeysResponse> watchApiKeys(
    ServiceCall call,
    WatchApiKeysRequest request,
  ) => Stream.fromIterable([
    WatchApiKeysResponse(),
    WatchApiKeysResponse(apiKeys: [ApiKey(uuid: 'mine')]),
  ]);

  @override
  Future<PauseApiKeyResponse> pauseApiKey(
    ServiceCall call,
    PauseApiKeyRequest request,
  ) async {
    _got(call, 'pause ${request.apiKeyUuid}');
    return PauseApiKeyResponse(
      apiKey: backend.apiKey,
      problems: backend.problems,
    );
  }

  @override
  Future<PauseAllApiKeysResponse> pauseAllApiKeys(
    ServiceCall call,
    PauseAllApiKeysRequest request,
  ) async {
    _got(call, 'pause all');
    return PauseAllApiKeysResponse(problem: backend.problem);
  }

  @override
  Future<ResumeApiKeyResponse> resumeApiKey(
    ServiceCall call,
    ResumeApiKeyRequest request,
  ) async {
    _got(call, 'resume ${request.apiKeyUuid}');
    return ResumeApiKeyResponse(
      apiKey: backend.apiKey,
      problems: backend.problems,
    );
  }

  @override
  Future<DeleteApiKeyResponse> deleteApiKey(
    ServiceCall call,
    DeleteApiKeyRequest request,
  ) async {
    _got(call, 'delete ${request.apiKeyUuid}');
    return DeleteApiKeyResponse(problem: backend.problem);
  }

  @override
  Future<DeleteAllApiKeysResponse> deleteAllApiKeys(
    ServiceCall call,
    DeleteAllApiKeysRequest request,
  ) async {
    _got(call, 'delete all');
    return DeleteAllApiKeysResponse(problem: backend.problem);
  }
}

class FakeEveryone extends ApiKeyAdminServiceBase {
  FakeEveryone(this.backend);
  final Backend backend;

  void _got(ServiceCall call, String request) =>
      backend.got(call, 'everyone', request);

  @override
  Stream<WatchApiKeysResponse> watchApiKeys(
    ServiceCall call,
    WatchApiKeysRequest request,
  ) => Stream.fromIterable([
    WatchApiKeysResponse(),
    WatchApiKeysResponse(apiKeys: [ApiKey(uuid: 'everyone')]),
  ]);

  @override
  Future<PauseApiKeyResponse> pauseApiKey(
    ServiceCall call,
    PauseApiKeyRequest request,
  ) async {
    _got(call, 'pause ${request.apiKeyUuid}');
    return PauseApiKeyResponse(
      apiKey: backend.apiKey,
      problems: backend.problems,
    );
  }

  @override
  Future<PauseAllApiKeysResponse> pauseAllApiKeys(
    ServiceCall call,
    PauseAllApiKeysRequest request,
  ) async {
    _got(call, 'pause all');
    return PauseAllApiKeysResponse(problem: backend.problem);
  }

  @override
  Future<ResumeApiKeyResponse> resumeApiKey(
    ServiceCall call,
    ResumeApiKeyRequest request,
  ) async {
    _got(call, 'resume ${request.apiKeyUuid}');
    return ResumeApiKeyResponse(
      apiKey: backend.apiKey,
      problems: backend.problems,
    );
  }

  @override
  Future<DeleteApiKeyResponse> deleteApiKey(
    ServiceCall call,
    DeleteApiKeyRequest request,
  ) async {
    _got(call, 'delete ${request.apiKeyUuid}');
    return DeleteApiKeyResponse(problem: backend.problem);
  }

  @override
  Future<DeleteAllApiKeysResponse> deleteAllApiKeys(
    ServiceCall call,
    DeleteAllApiKeysRequest request,
  ) async {
    _got(call, 'delete all');
    return DeleteAllApiKeysResponse(problem: backend.problem);
  }
}

void main() {
  late Backend backend;
  late Session session;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    backend = Backend();
    final server = Server.create(
      services: [FakeNoAuth(), FakeMine(backend), FakeEveryone(backend)],
    );
    await server.serve(address: '127.0.0.1', port: 0);
    addTearDown(server.shutdown);
    session = Session();
    await session.login(
      host: '127.0.0.1:${server.port}',
      username: 'alex',
      password: 'right',
    );
  });

  for (final (name, make) in [
    ('mine', ApiKeys.mine),
    ('everyone', ApiKeys.everyone),
  ]) {
    group(name, () {
      late ApiKeys apiKeys;
      setUp(() => apiKeys = make(session));

      List<Future<void> Function()> requests() => [
        () => apiKeys.pause('a'),
        () => apiKeys.resume('a'),
        () => apiKeys.delete('a'),
        apiKeys.pauseAll,
        apiKeys.deleteAll,
      ];

      test('gets all of them on every change', () async {
        await expectLater(
          apiKeys.watch().map((all) => [for (final key in all) key.uuid]),
          emitsInOrder([
            isEmpty,
            [name],
          ]),
        );
      });

      test('uses its own service, with the session token', () async {
        for (final request in requests()) {
          await request();
        }
        expect(backend.requests, [
          (name, 'pause a'),
          (name, 'resume a'),
          (name, 'delete a'),
          (name, 'pause all'),
          (name, 'delete all'),
        ]);
        expect(backend.metadata!['x-session-token'], 'abc');
        expect(backend.metadata!.containsKey('x-api-key'), isFalse);
      });

      test('throws the problems', () async {
        backend.problem = Problem(
          field_3: Field.API_KEY_UUID,
          message: 'Not found',
        );
        for (final request in requests()) {
          await expectLater(
            request(),
            throwsA(
              isA<RequestException>()
                  .having((e) => e.message, 'message', 'Not found')
                  .having(
                    (e) => e.problems.single.field_3,
                    'field',
                    Field.API_KEY_UUID,
                  ),
            ),
          );
        }
      });
    });
  }

  test(
    'creates one that expires, that never does, or without either',
    () async {
      final apiKeys = ApiKeys.mine(session);
      final created = await apiKeys.create(name: 'Door', expiration: Int64(42));
      expect(created.key, 'a.secret');
      await apiKeys.create(name: 'Door', description: 'Exam 1', never: true);
      await apiKeys.create(name: 'Door');
      expect(backend.created, [
        CreateApiKeyRequest(name: 'Door', expiration: Int64(42)),
        CreateApiKeyRequest(name: 'Door', description: 'Exam 1', never: true),
        CreateApiKeyRequest(name: 'Door'),
      ]);

      backend.problem = Problem(field_3: Field.EXPIRATION, message: 'Required');
      await expectLater(
        apiKeys.create(name: 'Door'),
        throwsA(
          isA<RequestException>().having(
            (e) => e.problems.single.field_3,
            'field',
            Field.EXPIRATION,
          ),
        ),
      );
    },
  );
}
