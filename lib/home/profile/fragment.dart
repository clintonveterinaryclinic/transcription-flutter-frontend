import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/user/v1/types.pb.dart' show User;
import '../../generated/cvc/transcription/util/problem.pb.dart' show Field;
import '../../session.dart';
import '../../util/request_dialog.dart';
import '../api_keys/api_keys.dart';
import '../my_details.dart';
import '../sessions/sessions.dart';
import '../trees/trees.dart';
import '../trees/trees_page.dart';
import '../users/edit_dialog.dart';
import '../users/user_details.dart';
import 'api_keys.dart';
import 'sessions.dart';

/// Details, API keys and sessions of the logged in user, and logging out
class ProfileFragment extends StatefulWidget {
  const ProfileFragment({
    super.key,
    required this.session,
    required this.me,
    required this.apiKeys,
    required this.sessions,
    required this.isOpen,
  });

  final Session session;
  final MyDetails me;

  /// Only their own ones
  final ApiKeys apiKeys;
  final MySessions sessions;

  /// If this menu is selected. The API keys and sessions are only kept up to date while it
  /// is.
  final bool isOpen;

  @override
  State<ProfileFragment> createState() => _ProfileFragmentState();
}

class _ProfileFragmentState extends State<ProfileFragment> {
  bool _loggingOut = false;

  /// Doesn't use the response, the server sends the new details to [MyDetails]
  Future<void> _edit(User user) => showEditUserDialog(
    context,
    title: 'Edit profile',
    user: user,
    save: widget.session.updateMyDetails,
  );

  Future<void> _editLlmContext() => RequestDialog(
    title: 'About you, for the AI',
    message:
        'The AI gets this in every new chat. For example what you do here, or '
        'how you like your notes. Admins can see it in your chats.',
    inputs: [
      RequestInput.text(
        Field.LLM_CONTEXT,
        'About you (optional)',
        value: widget.me.llmContext,
      ),
    ],
    submit: (edited) =>
        widget.session.updateMyDetails(llmContext: edited[Field.LLM_CONTEXT]),
  ).show(context);

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    try {
      await widget.session.logout();
    } finally {
      // The page is already gone if it worked
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.me,
      builder: (context, _) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                if (widget.me.isDisconnected)
                  Text(
                    'Unable to reach the server. Trying again…',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                if (widget.me.user case final user?) ...[
                  UserDetails(
                    user: user,
                    more: [
                      if (widget.session.host case final host?)
                        DetailTile(Icons.dns_outlined, 'Server', host),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _edit(user),
                    icon: const Icon(Icons.edit),
                    label: const Text('Edit profile'),
                  ),
                  if (widget.me.isStaff)
                    OutlinedButton.icon(
                      onPressed: _editLlmContext,
                      icon: const Icon(Icons.chat_outlined),
                      label: const Text('About you, for the AI'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        showTrees(context, Trees(widget.session, widget.me)),
                    icon: const Icon(Icons.account_tree_outlined),
                    label: const Text('Question trees'),
                  ),
                  if (widget.isOpen) ...[
                    MyApiKeys(
                      requests: widget.apiKeys,
                      isDisconnectedShown: widget.me.isDisconnected,
                    ),
                    MySessionsSection(
                      requests: widget.sessions,
                      isDisconnectedShown: widget.me.isDisconnected,
                    ),
                  ],
                ] else if (!widget.me.isDisconnected)
                  const Center(child: CircularProgressIndicator()),
                // Always there, so you can log out without a connection
                FilledButton.tonalIcon(
                  onPressed: _loggingOut ? null : _logout,
                  icon: const Icon(Icons.logout),
                  label: Text(_loggingOut ? 'Logging out…' : 'Log out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
