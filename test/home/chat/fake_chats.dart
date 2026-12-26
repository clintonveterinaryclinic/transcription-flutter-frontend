import 'dart:async';

import 'package:fixnum/fixnum.dart';

import 'package:frontend/generated/cvc/transcription/chat/v1/chat.pb.dart';
import 'package:frontend/generated/cvc/transcription/chat/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/user/v1/user.pb.dart';
import 'package:frontend/home/chat/chats.dart';
import 'package:frontend/home/my_details.dart';
import 'package:frontend/session.dart';

/// Never gets any details
class _SilentSession extends Session {
  @override
  Stream<WatchMyDetailsResponse> watchMyDetails() =>
      StreamController<WatchMyDetailsResponse>().stream;
}

/// Answers what the test wants. The user is `me`.
class FakeChats extends Chats {
  FakeChats() : super(_SilentSession(), MyDetails(_SilentSession()));

  /// Every request, with what was sent
  final requests = <(String, String)>[];
  RequestException? error;

  /// Every page that [list] sends, in order
  final pages = <ChatList>[];

  final watches = <StreamController<WatchChatResponse>>[];

  @override
  bool canSeeEveryone = false;

  @override
  bool isMine(Chat chat) => chat.userUuid == 'me';

  Future<Chat> _answer(String request, String sent) async {
    requests.add((request, sent));
    if (error case final error?) throw error;
    return makeChat(state: ChatState.ANSWERING);
  }

  @override
  Future<Chat> start(String transcriptionUuid, String text) =>
      _answer('start $transcriptionUuid', text);

  @override
  Future<Chat> send(String uuid, String text) => _answer('send $uuid', text);

  @override
  Future<Chat> retry(String uuid) => _answer('retry', uuid);

  @override
  Future<ChatList> list({Chat? after, bool everyone = false}) async {
    requests.add((everyone ? 'list everyone' : 'list', after?.uuid ?? ''));
    if (error case final error?) throw error;
    return pages.removeAt(0);
  }

  @override
  Stream<WatchChatResponse> watch(String uuid) {
    requests.add(('watch', uuid));
    watches.add(StreamController());
    return watches.last.stream;
  }
}

Chat makeChat({
  String uuid = 'c',
  String user = 'me',
  ChatState state = ChatState.READY,
  String? problem,
}) => Chat(
  uuid: uuid,
  userUuid: user,
  username: user == 'me' ? 'neo' : user,
  roomName: 'Exam 1',
  title: 'Question $uuid',
  updated: Int64(1766700000),
  state: state,
  problem: problem,
);
