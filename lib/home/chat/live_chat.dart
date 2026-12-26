import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:grpc/grpc.dart';

import '../../generated/cvc/transcription/chat/v1/chat.pb.dart';
import '../../generated/cvc/transcription/chat/v1/types.pb.dart';
import 'chats.dart';

/// A chat and its text, kept up to date by the server
class LiveChat extends ChangeNotifier {
  /// [initial] is shown until the server sends it
  LiveChat(this._chats, Chat initial) : _chat = initial {
    _start();
  }

  static const _retryDelay = Duration(seconds: 5);

  final Chats _chats;
  StreamSubscription<WatchChatResponse>? _subscription;
  Timer? _retry;

  Chat get chat => _chat;
  Chat _chat;

  /// Null until the server sends it
  List<ChatChunk>? get chunks => _chunks;
  List<ChatChunk>? _chunks;

  /// The answer so far, while the AI is writing it. Null if there isn't anything.
  String? get draft => _draft;
  String? _draft;

  /// If it can't be updated right now. Keeps trying by itself.
  bool get isDisconnected => _isDisconnected;
  bool _isDisconnected = false;

  /// It doesn't exist on the server, or they can't see it anymore
  bool get isGone => _isGone;
  bool _isGone = false;

  @override
  void dispose() {
    _retry?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  void _start() {
    // The first response has all of it, also after connecting again
    var isFirst = true;
    _subscription = _chats
        .watch(_chat.uuid)
        .listen(
          (response) {
            _chat = response.chat;
            _chunks = [if (!isFirst) ...?_chunks, ...response.newChunks];
            isFirst = false;
            _draft = response.hasDraft() ? response.draft : null;
            _isDisconnected = false;
            notifyListeners();
          },
          onError: (Object e) {
            debugPrint('Unable to watch a chat: $e');
            if (e is GrpcError && e.code == StatusCode.notFound) {
              _isGone = true;
              notifyListeners();
            } else {
              _startAgainLater();
            }
          },
          onDone: _startAgainLater,
          cancelOnError: true,
        );
  }

  void _startAgainLater() {
    _isDisconnected = true;
    _draft = null;
    _retry = Timer(_retryDelay, _start);
    notifyListeners();
  }
}
