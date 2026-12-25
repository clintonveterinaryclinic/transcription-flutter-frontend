import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/auth/v1/auth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/user/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/user/v1/user.pbgrpc.dart';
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

class FakeUsers extends UserServiceBase {
  UpdateMyDetailsRequest? update;
  UpdateMyDetailsResponse updateResponse = UpdateMyDetailsResponse(
    user: User(),
  );
  GrpcError? updateError;

  @override
  Future<UpdateMyDetailsResponse> updateMyDetails(
    ServiceCall call,
    UpdateMyDetailsRequest request,
  ) async {
    update = request;
    if (updateError case final error?) throw error;
    return updateResponse;
  }

  String? token;
  late final details = StreamController<WatchMyDetailsResponse>(
    onCancel: canceled.complete,
  );
  final canceled = Completer<void>();

  @override
  Stream<WatchMyDetailsResponse> watchMyDetails(
    ServiceCall call,
    WatchMyDetailsRequest request,
  ) {
    token = call.clientMetadata!['x-session-token'];
    return details.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  late FakeNoAuth noAuth;
  late FakeAuth auth;
  late FakeUsers users;
  late Server server;
  late String host;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    noAuth = FakeNoAuth();
    auth = FakeAuth();
    users = FakeUsers();
    server = Server.create(services: [noAuth, auth, users]);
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
        isA<RequestException>()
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

  test('details are sent on every change until canceled', () async {
    final session = Session();
    await session.login(host: host, username: 'alex', password: 'right');

    final names = StreamController<String>();
    final subscription = session.watchMyDetails().listen(
      (user) => names.add(user.firstName),
    );
    for (final name in ['Thomas', 'Neo']) {
      users.details.add(WatchMyDetailsResponse(details: User(firstName: name)));
    }
    await expectLater(names.stream, emitsInOrder(['Thomas', 'Neo']));
    expect(users.token, 'abc');

    // Otherwise the server keeps the stream open, and it has a limit
    await subscription.cancel();
    await users.canceled.future.timeout(const Duration(seconds: 5));
    expect(session.isLoggedIn, isTrue);
  });

  for (final (error, loggedIn) in [
    (const GrpcError.unauthenticated(), false),
    (const GrpcError.unavailable(), true),
  ]) {
    test('${error.codeName} leaves the user logged in: $loggedIn', () async {
      final session = Session();
      await session.login(host: host, username: 'alex', password: 'right');
      users.details.addError(error);
      await expectLater(session.watchMyDetails(), emitsError(isA<GrpcError>()));
      await pumpEventQueue();
      expect(session.isLoggedIn, loggedIn);
      expect(
        await const SecureStore().get('session_token'),
        loggedIn ? 'abc' : isNull,
      );
    });
  }

  test('updating details only sends the ones that are set', () async {
    final session = Session();
    await session.login(host: host, username: 'alex', password: 'right');
    await session.updateMyDetails(firstName: 'Neo', alias: '');
    expect(users.update!.firstName, 'Neo');
    expect(users.update!.hasLastName(), isFalse);
    // Blank removes it, so it has to be sent
    expect(users.update!.hasAlias(), isTrue);
  });

  test('updating details throws the problems', () async {
    final session = Session();
    await session.login(host: host, username: 'alex', password: 'right');
    users.updateResponse = UpdateMyDetailsResponse(
      problems: ProblemList(
        problems: [Problem(field_3: Field.FIRST_NAME, message: 'Required')],
      ),
    );
    await expectLater(
      session.updateMyDetails(firstName: ''),
      throwsA(
        isA<RequestException>()
            .having((e) => e.message, 'message', 'Required')
            .having(
              (e) => e.problems.single.field_3,
              'field',
              Field.FIRST_NAME,
            ),
      ),
    );
    expect(session.isLoggedIn, isTrue);
  });

  test('updating details after the session ended logs out', () async {
    final session = Session();
    await session.login(host: host, username: 'alex', password: 'right');
    users.updateError = const GrpcError.unauthenticated();
    await expectLater(
      session.updateMyDetails(firstName: 'Neo'),
      throwsA(isA<RequestException>()),
    );
    await pumpEventQueue();
    expect(session.isLoggedIn, isFalse);
  });

  test('unreachable server fails the login, but not logging out', () async {
    final session = Session();
    await session.login(host: host, username: 'alex', password: 'right');
    await server.shutdown();

    await expectLater(
      Session().login(host: host, username: 'alex', password: 'right'),
      throwsA(
        isA<RequestException>().having(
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
