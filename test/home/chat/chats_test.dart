import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/chat/v1/chat.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/chat/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/user/v1/types.pb.dart'
    show User, Privileges;
import 'package:frontend/generated/cvc/transcription/user/v1/user.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/chat/chats.dart';
import 'package:frontend/home/my_details.dart';
import 'package:frontend/session.dart';

class FakeNoAuth extends NoAuthServiceBase {
  @override
  Future<LoginResponse> login(ServiceCall call, LoginRequest request) async =>
      LoginResponse(sessionToken: 'abc');
}

/// The title of every answer is the name of the request and what was sent
class FakeChatServer extends ChatServiceBase {
  ProblemList? problems;

  Chat? _answer(String title) => problems == null ? Chat(title: title) : null;

  @override
  Future<StartChatResponse> startChat(
    ServiceCall call,
    StartChatRequest request,
  ) async => StartChatResponse(
    chat: _answer('start ${request.transcriptionUuid} ${request.text}'),
    problems: problems,
  );

  @override
  Future<SendMessageResponse> sendMessage(
    ServiceCall call,
    SendMessageRequest request,
  ) async => SendMessageResponse(
    chat: _answer('send ${request.chatUuid} ${request.text}'),
    problems: problems,
  );

  @override
  Future<RetryAnswerResponse> retryAnswer(
    ServiceCall call,
    RetryAnswerRequest request,
  ) async => RetryAnswerResponse(
    chat: _answer('retry ${request.chatUuid}'),
    problems: problems,
  );

  @override
  Future<GetChatsResponse> getChats(
    ServiceCall call,
    GetChatsRequest request,
  ) async {
    final after = request.hasAfter()
        ? '${request.after.uuid} ${request.after.updated}'
        : 'first';
    final chat = _answer('list $after ${request.everyone}');
    return GetChatsResponse(
      chats: chat == null ? null : ChatList(chats: [chat]),
      problems: problems,
    );
  }

  @override
  Stream<WatchChatResponse> watchChat(
    ServiceCall call,
    WatchChatRequest request,
  ) => Stream.value(
    WatchChatResponse(chat: _answer('watch ${request.chatUuid}')),
  );
}

class MySession extends Session {
  @override
  Stream<WatchMyDetailsResponse> watchMyDetails() =>
      (StreamController<WatchMyDetailsResponse>()..add(
            WatchMyDetailsResponse(
              details: User(uuid: 'me', privileges: Privileges.ADMIN),
            ),
          ))
          .stream;
}

void main() {
  test('sends the right requests, and throws the problems', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final fake = FakeChatServer();
    final server = Server.create(services: [FakeNoAuth(), fake]);
    await server.serve(address: '127.0.0.1', port: 0);
    addTearDown(server.shutdown);
    final session = MySession();
    await session.login(
      host: '127.0.0.1:${server.port}',
      username: 'alex',
      password: 'right',
    );
    final me = MyDetails(session);
    addTearDown(me.dispose);
    final chats = Chats(session, me);
    await pumpEventQueue();
    expect(chats.canSeeEveryone, isTrue);
    expect(chats.isMine(Chat(userUuid: 'me')), isTrue);
    expect(chats.isMine(Chat(userUuid: 'you')), isFalse);

    expect((await chats.watch('c').first).chat.title, 'watch c');
    final requests = {
      'start t hi': () => chats.start('t', 'hi'),
      'send c hi': () => chats.send('c', 'hi'),
      'retry c': () => chats.retry('c'),
      'list first false': () async => (await chats.list()).chats.single,
      'list c 5 true': () async => (await chats.list(
        after: Chat(uuid: 'c', updated: Int64(5)),
        everyone: true,
      )).chats.single,
    };
    for (final MapEntry(key: want, value: request) in requests.entries) {
      expect((await request()).title, want);
    }
    fake.problems = ProblemList(problems: [Problem(message: 'Nothing said')]);
    for (final request in requests.values) {
      await expectLater(
        request(),
        throwsA(
          isA<RequestException>().having(
            (e) => e.message,
            'message',
            'Nothing said',
          ),
        ),
      );
    }
  });
}
