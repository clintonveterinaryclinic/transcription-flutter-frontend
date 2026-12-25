import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/auth/v1/auth.pbgrpc.dart';
import 'package:frontend/util/channel.dart';
import 'package:frontend/util/session_token_interceptor.dart';

/// Records the metadata of a unary and a streaming call
class FakeAuth extends AuthServiceBase {
  final metadata = <Map<String, String>>[];

  @override
  Future<GetThisSessionResponse> getThisSession(
    ServiceCall call,
    GetThisSessionRequest request,
  ) async {
    metadata.add(call.clientMetadata!);
    return GetThisSessionResponse();
  }

  @override
  Stream<GetSessionsResponse> watchSessions(
    ServiceCall call,
    GetSessionsRequest request,
  ) async* {
    metadata.add(call.clientMetadata!);
    yield GetSessionsResponse();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test('adds the current token to unary and streaming requests', () async {
    final auth = FakeAuth();
    final server = Server.create(services: [auth]);
    await server.serve(address: '127.0.0.1', port: 0);
    addTearDown(server.shutdown);
    final channel = makeChannel('127.0.0.1:${server.port}');
    addTearDown(channel.shutdown);

    String? token;
    final client = AuthClient(
      channel,
      interceptors: [SessionTokenInterceptor(() => token)],
    );
    final options = CallOptions(metadata: {'other': 'kept'});

    for (token in [null, 'first', 'second']) {
      auth.metadata.clear();
      await client.getThisSession(GetThisSessionRequest(), options: options);
      await client
          .watchSessions(GetSessionsRequest(), options: options)
          .toList();

      expect(auth.metadata, hasLength(2));
      for (final metadata in auth.metadata) {
        expect(metadata['x-session-token'], token);
        expect(metadata['other'], 'kept');
      }
    }
  });
}
