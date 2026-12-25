import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/auth/v1/auth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/session.dart';
import 'package:frontend/util/secure_store.dart';

class FakeNoAuth extends NoAuthServiceBase {
  LoginRequest? request;

  @override
  Future<LoginResponse> login(ServiceCall call, LoginRequest request) async {
    this.request = request;
    if (request.password == 'right') return LoginResponse(sessionToken: 'abc');
    // The same as the real server for a wrong password
    return LoginResponse(
      problems: ProblemList(
        problems: [
          for (final field in [Field.USERNAME, Field.PASSWORD])
            Problem(field_3: field, message: 'Invalid username or password'),
        ],
      ),
    );
  }

  @override
  Future<RegisterResponse> register(
    ServiceCall call,
    RegisterRequest request,
  ) => throw UnimplementedError();
}

class FakeAuth extends AuthServiceBase {
  String? loggedOutToken;

  @override
  Future<LogoutHereResponse> logoutHere(
    ServiceCall call,
    LogoutHereRequest request,
  ) async {
    loggedOutToken = call.clientMetadata!['x-session-token'];
    return LogoutHereResponse();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  late FakeNoAuth noAuth;
  late FakeAuth auth;
  late Server server;
  late String host;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    noAuth = FakeNoAuth();
    auth = FakeAuth();
    server = Server.create(services: [noAuth, auth]);
    await server.serve(address: '127.0.0.1', port: 0);
    host = '127.0.0.1:${server.port}';
  });
  tearDown(() => server.shutdown());

  test('login is remembered by the next launch until logging out', () async {
    final session = Session();
    await session.load();
    expect(session.isLoggedIn, isFalse);

    await session.login(host: host, username: 'alex', password: 'right');
    expect(session.isLoggedIn, isTrue);
    expect(noAuth.request!.username, 'alex');
    expect(noAuth.request!.hasUserCode(), isFalse);
    expect(noAuth.request!.device, isNotEmpty);

    final nextLaunch = Session();
    await nextLaunch.load();
    expect(nextLaunch.isLoggedIn, isTrue);
    expect(nextLaunch.host, host);

    await nextLaunch.logout();
    expect(auth.loggedOutToken, 'abc');
    expect(nextLaunch.isLoggedIn, isFalse);
    expect(await const SecureStore().get('session_token'), isNull);
    expect(await const SecureStore().get('host'), host);
  });

  test('user code is sent instead of the username', () async {
    await Session().login(host: host, userCode: 42, password: 'right');
    expect(noAuth.request!.userCode, 42);
    expect(noAuth.request!.hasUsername(), isFalse);
  });

  test('wrong password shows the message once and saves no token', () async {
    final session = Session();
    await expectLater(
      session.login(host: host, username: 'alex', password: 'wrong'),
      throwsA(
        isA<LoginException>()
            .having((e) => e.message, 'message', 'Invalid username or password')
            .having((e) => [for (final p in e.problems) p.field_3], 'fields', [
              Field.USERNAME,
              Field.PASSWORD,
            ]),
      ),
    );
    expect(session.isLoggedIn, isFalse);
    expect(await const SecureStore().get('session_token'), isNull);
  });

  test('unreachable server fails the login, but not logging out', () async {
    final session = Session();
    await session.login(host: host, username: 'alex', password: 'right');
    await server.shutdown();

    await expectLater(
      Session().login(host: host, username: 'alex', password: 'right'),
      throwsA(
        isA<LoginException>().having(
          (e) => e.message,
          'message',
          'Unable to reach the server at $host',
        ),
      ),
    );
    await session.logout();
    expect(session.isLoggedIn, isFalse);
  });
}
