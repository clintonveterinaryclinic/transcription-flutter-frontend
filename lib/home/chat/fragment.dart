import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/chat/v1/types.pb.dart';
import '../../util/format_date.dart';
import '../paged_list.dart';
import 'chat_page.dart';
import 'chats.dart';

/// Their chats with the AI, the one that changed last is first. Admins can also see the
/// ones of everyone else.
class ChatsFragment extends StatefulWidget {
  const ChatsFragment({super.key, required this.chats, required this.isOpen});

  final Chats chats;

  /// If it's the one they see. Gets the chats again every time it's opened.
  final bool isOpen;

  @override
  State<ChatsFragment> createState() => _ChatsFragmentState();
}

class _ChatsFragmentState extends State<ChatsFragment> {
  bool _everyone = false;

  @override
  Widget build(BuildContext context) {
    final chats = widget.chats;
    // They may not be an admin anymore
    final everyone = _everyone && chats.canSeeEveryone;
    return Column(
      children: [
        if (chats.canSeeEveryone)
          SwitchListTile(
            title: const Text('Show the chats of everyone'),
            value: everyone,
            onChanged: (value) => setState(() => _everyone = value),
          ),
        Expanded(
          child: PagedList<Chat>(
            // It's a different list, so start again
            key: ValueKey(everyone),
            isOpen: widget.isOpen,
            empty: 'There are no chats yet. Start one from a transcription.',
            load: (after) async {
              final page = await chats.list(after: after, everyone: everyone);
              return (items: page.chats, hasMore: page.hasMore);
            },
            tile: (context, chat, open) => ListTile(
              key: ValueKey(chat.uuid),
              leading: const Icon(Icons.chat_outlined),
              title: Text(
                chat.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  chat.roomName,
                  formatDate(context, chat.updated),
                  if (!chats.isMine(chat)) '@${chat.username}',
                  if (chat.state == ChatState.ANSWERING)
                    'Answering…'
                  else if (chat.hasProblem())
                    'No answer',
                ].join(' · '),
              ),
              onTap: () => open(() => showChat(context, chats, chat)),
            ),
          ),
        ),
      ],
    );
  }
}
