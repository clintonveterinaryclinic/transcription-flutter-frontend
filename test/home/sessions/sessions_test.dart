import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/auth/v1/auth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/auth/v1/types.pb.dart'
    as auth;
import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/sessions/sessions.dart';
import 'package:frontend/session.dart';

class FakeNoAuth extends NoAuthServiceBase {
  @override
  Future<LoginResponse> login(ServiceCall call, LoginRequest request) async =>
      LoginResponse(sessionToken: 'abc');
}

/// What both services got, and what they answer
class Backend {
  final requests = <String>[];
  final tokens = <String?>{};
  Problem? problem;

  void got(ServiceCall call, String request) {
    tokens.add(call.clientMetadata!['x-session-token']);
    requests.add(request);
  }
}

class FakeAuth extends AuthServiceBase {
  FakeAuth(this.backend);
  final Backend backend;

  @override
  Stream<GetSessionsResponse> watchSessions(
    ServiceCall call,
    GetSessionsRequest request,
  ) => Stream.fromIterable([
    GetSessionsResponse(sessions: [auth.Session(uuid: 'a')]),
    GetSessionsResponse(
      sessions: [
        auth.Session(uuid: 'a'),
        auth.Session(uuid: 'b'),
      ],
    ),
  ]);

  @override
  Future<LogoutSomewhereResponse> logoutSomewhere(
    ServiceCall call,
    LogoutSomewhereRequest request,
  ) async {
    backend.got(call, 'mine ${request.sessionUuid}');
    return LogoutSomewhereResponse(problem: backend.problem);
  }

  @override
  Future<LogoutEverywhereResponse> logoutEverywhere(
    ServiceCall call,
    LogoutEverywhereRequest request,
  ) async {
    backend.got(call, 'mine everywhere');
    return LogoutEverywhereResponse(problem: backend.problem);
  }

  // Not for the list
  @override
  Future<GetThisSessionResponse> getThisSession(
    ServiceCall call,
    GetThisSessionRequest request,
  ) => throw const GrpcError.unimplemented();

  @override
  Future<LogoutHereResponse> logoutHere(
    ServiceCall call,
    LogoutHereRequest request,
  ) => throw const GrpcError.unimplemented();
}

class FakeSessionAdmin extends SessionAdminServiceBase {
  FakeSessionAdmin(this.backend);
  final Backend backend;

  @override
  Stream<WatchAllSessionsResponse> watchSessions(
    ServiceCall call,
    WatchAllSessionsRequest request,
  ) => Stream.fromIterable([
    WatchAllSessionsResponse(),
    WatchAllSessionsResponse(users: [auth.UserSessions(username: 'neo')]),
  ]);

  @override
  Future<LogoutSessionResponse> logoutSession(
    ServiceCall call,
    LogoutSessionRequest request,
  ) async {
    backend.got(call, 'admin ${request.userUuid} ${request.sessionUuid}');
    return LogoutSessionResponse(problem: backend.problem);
  }

  @override
  Future<LogoutUserResponse> logoutUser(
    ServiceCall call,
    LogoutUserRequest request,
  ) async {
    backend.got(call, 'admin ${request.userUuid}');
    return LogoutUserResponse(problem: backend.problem);
  }
}

void main() {
  late Backend backend;
  late MySessions mine;
  late SessionAdmin admin;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    backend = Backend();
    final server = Server.create(
      services: [FakeNoAuth(), FakeAuth(backend), FakeSessionAdmin(backend)],
    );
    await server.serve(address: '127.0.0.1', port: 0);
    addTearDown(server.shutdown);
    final session = Session();
    await session.login(
      host: '127.0.0.1:${server.port}',
      username: 'alex',
      password: 'right',
    );
    mine = MySessions(session);
    admin = SessionAdmin(session);
  });

  List<Future<void> Function()> requests() => [
    () => mine.logout('a'),
    mine.logoutEverywhere,
    () => admin.logout('u', 'a'),
    () => admin.logoutUser('u'),
  ];

  test('gets all of them on every change', () async {
    await expectLater(
      mine.watch().map((all) => [for (final session in all) session.uuid]),
      emitsInOrder([
        ['a'],
        ['a', 'b'],
      ]),
    );
    await expectLater(
      admin.watch().map((all) => [for (final user in all) user.username]),
      emitsInOrder([
        isEmpty,
        ['neo'],
      ]),
    );
  });

  test('sends the right request, with the session token', () async {
    for (final request in requests()) {
      await request();
    }
    expect(backend.requests, [
      'mine a',
      'mine everywhere',
      'admin u a',
      'admin u',
    ]);
    expect(backend.tokens, {'abc'});
  });

  test('throws the problem', () async {
    backend.problem = Problem(message: 'Session not found');
    for (final request in requests()) {
      await expectLater(
        request(),
        throwsA(
          isA<RequestException>().having(
            (e) => e.message,
            'message',
            'Session not found',
          ),
        ),
      );
    }
  });
}
