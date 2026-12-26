import '../../generated/cvc/transcription/chat/v1/chat.pbgrpc.dart';
import '../../generated/cvc/transcription/chat/v1/types.pb.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../session.dart';
import '../my_details.dart';

/// The requests for asking an AI about a transcription. They need at least the STAFF
/// privileges, the server checks that.
///
/// The server gets the answer, so it goes on when the app is closed. All of them throw a
/// [RequestException] if they don't work, except [watch].
class Chats {
  Chats(this._session, this._me);

  final Session _session;
  final MyDetails _me;

  /// If they can also see the chats of others
  bool get canSeeEveryone => _me.isAdmin;

  /// Only the owner can send messages
  bool isMine(Chat chat) => chat.userUuid == _me.user?.uuid;

  Future<T> _request<T>(
    String failure,
    Future<T> Function(ChatServiceClient client) call,
  ) => _session.request(
    (channel, options) => call(
      ChatServiceClient(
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

  /// Starts one about a transcription, with the first message
  Future<Chat> start(String transcriptionUuid, String text) async {
    const failure = 'Unable to start a chat';
    final response = await _request(
      failure,
      (client) => client.startChat(
        StartChatRequest(transcriptionUuid: transcriptionUuid, text: text),
      ),
    );
    _check(response.hasChat(), response.problems.problems, failure);
    return response.chat;
  }

  Future<Chat> send(String uuid, String text) async {
    const failure = 'Unable to send';
    final response = await _request(
      failure,
      (client) =>
          client.sendMessage(SendMessageRequest(chatUuid: uuid, text: text)),
    );
    _check(response.hasChat(), response.problems.problems, failure);
    return response.chat;
  }

  /// Asks for the last answer again, after it didn't work
  Future<Chat> retry(String uuid) async {
    const failure = 'Unable to try again';
    final response = await _request(
      failure,
      (client) => client.retryAnswer(RetryAnswerRequest(chatUuid: uuid)),
    );
    _check(response.hasChat(), response.problems.problems, failure);
    return response.chat;
  }

  /// The ones that changed last, newest first and without their text. Get the next page
  /// with the last one of this page as [after]. [everyone] only works for admins.
  Future<ChatList> list({Chat? after, bool everyone = false}) async {
    const failure = 'Unable to get the chats';
    final response = await _request(
      failure,
      (client) => client.getChats(
        GetChatsRequest(
          after: after == null
              ? null
              : ChatPosition(updated: after.updated, uuid: after.uuid),
          everyone: everyone,
        ),
      ),
    );
    _check(response.hasChats(), response.problems.problems, failure);
    return response.chats;
  }

  /// All of it, and then what is new. Ends like [Session.watch].
  Stream<WatchChatResponse> watch(String uuid) => _session.watch(
    (channel) => ChatServiceClient(
      channel,
      interceptors: _session.interceptors,
    ).watchChat(WatchChatRequest(chatUuid: uuid)),
  );
}
