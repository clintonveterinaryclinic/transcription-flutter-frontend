import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/chat/v1/types.pb.dart';
import '../../generated/cvc/transcription/transcription/v1/types.pb.dart';
import '../../session.dart';
import '../../util/end_follower.dart';
import 'chats.dart';
import 'live_chat.dart';

/// Opens a chat, until they go back
Future<void> showChat(BuildContext context, Chats chats, Chat chat) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ChatPage(chats: chats, chat: chat),
      ),
    );

/// Opens a new chat about a transcription, until they go back. It starts with the first
/// message.
Future<void> showNewChat(
  BuildContext context,
  Chats chats,
  Transcription transcription,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => ChatPage(chats: chats, transcription: transcription),
  ),
);

/// Questions about a transcription, and the answers of the AI. Needs a [chat], or the
/// [transcription] for a new one.
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.chats,
    this.chat,
    this.transcription,
  }) : assert((chat == null) != (transcription == null));

  final Chats chats;
  final Chat? chat;
  final Transcription? transcription;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _scroll = EndFollower();
  final _message = TextEditingController();
  final _messageFocus = FocusNode();

  /// Null until the first message is sent
  LiveChat? _live;

  bool _isSending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.chat case final chat?) _watch(chat);
  }

  @override
  void dispose() {
    _live?.dispose();
    _scroll.dispose();
    _message.dispose();
    _messageFocus.dispose();
    super.dispose();
  }

  void _watch(Chat chat) {
    _live = LiveChat(widget.chats, chat)
      ..addListener(() => _scroll.follow(isFirst: true));
  }

  bool get _isAnswering => _live?.chat.state == ChatState.ANSWERING;

  Future<void> _request(Future<void> Function() request) async {
    setState(() {
      _isSending = true;
      _error = null;
    });
    try {
      await request();
    } on RequestException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (_isSending || _isAnswering || text.isEmpty) return;
    await _request(() async {
      if (_live case final live?) {
        await widget.chats.send(live.chat.uuid, text);
      } else {
        final chat = await widget.chats.start(widget.transcription!.uuid, text);
        // They may have gone back. It's in the list of chats.
        if (!mounted) return;
        _watch(chat);
      }
      // Not if it didn't work, so they can try again
      if (mounted) _message.clear();
    });
    if (mounted) _messageFocus.requestFocus();
  }

  Widget _bubble(String text, {required bool isUser, bool isDraft = false}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 640),
        margin: EdgeInsets.fromLTRB(isUser ? 48 : 16, 4, isUser ? 16 : 48, 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isUser
              ? colors.primaryContainer
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          text,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: isDraft
                ? colors.onSurfaceVariant
                : isUser
                ? colors.onPrimaryContainer
                : colors.onSurface,
          ),
        ),
      ),
    );
  }

  /// What the AI got to know when the chat was started
  Widget _context(List<ChatChunk> chunks) => ExpansionTile(
    title: const Text('What the AI knows'),
    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    expandedAlignment: Alignment.centerLeft,
    children: [Text(chunks.map((chunk) => chunk.text).join('\n\n'))],
  );

  /// Below the last message, if there is no answer to it yet
  Widget? _status(LiveChat live) {
    final chat = live.chat;
    final colors = Theme.of(context).colorScheme;
    if (!_isAnswering && !chat.hasProblem()) return null;
    if (live.draft case final draft?) {
      return _bubble(draft, isUser: false, isDraft: true);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (_isAnswering)
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          Text(
            [
              if (chat.hasProblem()) chat.problem,
              if (_isAnswering)
                chat.hasProblem() ? 'Trying again…' : 'Reading…',
            ].join(' '),
            style: TextStyle(
              color: chat.hasProblem() ? colors.error : colors.onSurfaceVariant,
            ),
          ),
          if (!_isAnswering && widget.chats.isMine(chat))
            TextButton(
              onPressed: _isSending
                  ? null
                  : () => _request(() => widget.chats.retry(chat.uuid)),
              child: const Text('Try again'),
            ),
        ],
      ),
    );
  }

  Widget _messages() {
    final live = _live;
    if (live == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Ask something about this transcription, or ask for a summary',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (live.isGone) {
      return const Center(child: Text('This chat doesn\'t exist anymore'));
    }
    final chunks = live.chunks;
    if (chunks == null) {
      // The message about the connection is enough
      return live.isDisconnected
          ? const SizedBox.shrink()
          : const Center(child: CircularProgressIndicator());
    }
    bool isContext(ChatChunk chunk) => chunk.actor == Actor.CONTEXT;
    final messages = [
      for (final chunk in chunks)
        if (!isContext(chunk)) chunk,
    ];
    final status = _status(live);
    return SelectionArea(
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.only(bottom: 8),
        itemCount: 1 + messages.length + (status == null ? 0 : 1),
        itemBuilder: (context, index) => switch (index) {
          0 => _context(chunks.where(isContext).toList()),
          _ when index <= messages.length => _bubble(
            messages[index - 1].text,
            isUser: messages[index - 1].actor == Actor.USER,
          ),
          _ => status,
        },
      ),
    );
  }

  Widget _input() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          // Shift and enter is a new line
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.enter): _send,
              const SingleActivator(LogicalKeyboardKey.numpadEnter): _send,
            },
            child: TextField(
              controller: _message,
              focusNode: _messageFocus,
              autofocus: _live == null,
              minLines: 1,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Ask about the transcription',
                border: const OutlineInputBorder(),
                errorText: _error,
                errorMaxLines: 3,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          onPressed: _isSending || _isAnswering ? null : _send,
          tooltip: 'Send',
          icon: const Icon(Icons.send),
        ),
      ],
    ),
  );

  Widget _page() {
    final live = _live;
    final chat = live?.chat;
    final muted = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Chat about ${chat?.roomName ?? widget.transcription!.roomName}',
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  'The AI can be wrong. Check its answers with the '
                  'transcription.',
                  style: muted,
                ),
                if (live?.isDisconnected ?? false)
                  const Text('Unable to reach the server. Trying again…'),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _messages()),
          if (chat == null || widget.chats.isMine(chat))
            _input()
          else
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'This is a chat of @${chat.username}, so you can only read it',
                style: muted,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => switch (_live) {
    null => _page(),
    final live => ListenableBuilder(
      listenable: live,
      builder: (context, _) => _page(),
    ),
  };
}
