import 'package:material_ui/material_ui.dart';

import '../../../generated/cvc/transcription/auth/v1/types.pb.dart' as auth;
import '../../live_list.dart';
import '../../sessions/manage.dart';
import '../../sessions/sessions.dart';

/// The devices where every user is logged in, with a header for each user. Admins can log
/// them out here.
class SessionsSection extends StatefulWidget {
  const SessionsSection({super.key, required this.admin});

  final SessionAdmin admin;

  @override
  State<SessionsSection> createState() => _SessionsSectionState();
}

class _SessionsSectionState extends State<SessionsSection>
    with ManagesSessions {
  late final _users = LiveList(widget.admin.watch);

  @override
  void dispose() {
    _users.dispose();
    super.dispose();
  }

  Future<void> _logout(
    auth.UserSessions user,
    auth.Session session,
  ) => askAndLogout(
    session.uuid,
    title: 'Log out this device?',
    message:
        '${ManagesSessions.deviceOf(session)} of @${user.username}. To use the app '
        'there, they have to log in again.',
    logout: () => widget.admin.logout(user.userUuid, session.uuid),
    done: 'The device was logged out',
  );

  Future<void> _logoutUser(auth.UserSessions user) => askAndLogout(
    user.userUuid,
    title: 'Log out @${user.username} everywhere?',
    message:
        '${user.sessions.any((session) => session.isThisSession) ? 'That\'s you, so this also logs you out here. ' : ''}'
        'To use the app, they have to log in again. Their API keys still work.',
    logout: () => widget.admin.logoutUser(user.userUuid),
    done: '@${user.username} was logged out everywhere',
  );

  Widget _header(auth.UserSessions user) {
    final theme = Theme.of(context);
    final name = '${user.firstName} ${user.lastName}'.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  children: [
                    if (name.isNotEmpty)
                      TextSpan(
                        text: '$name  ',
                        style: theme.textTheme.titleSmall,
                      ),
                    TextSpan(
                      text: '@${user.username}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: isBusy(user.userUuid) ? null : () => _logoutUser(user),
            child: const Text('Log out everywhere'),
          ),
        ],
      ),
    );
  }

  Widget _list(List<auth.UserSessions> users) => ListView.builder(
    padding: const EdgeInsets.only(bottom: 16),
    itemCount: users.length,
    itemBuilder: (context, index) {
      final user = users[index];
      return Column(
        key: ValueKey(user.userUuid),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(user),
          for (final session in user.sessions)
            buildTile(
              session,
              onLogout: isBusy(user.userUuid) || isBusy(session.uuid)
                  ? null
                  : () => _logout(user, session),
            ),
          if (index < users.length - 1) const Divider(height: 1),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _users,
    builder: (context, _) {
      final users = _users.all;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              if (_users.isDisconnected)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Text(
                    'Unable to reach the server. Trying again…',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              Expanded(
                child: users != null
                    ? _list(users)
                    : _users.isDisconnected
                    ? const SizedBox.shrink()
                    : const Center(child: CircularProgressIndicator()),
              ),
            ],
          ),
        ),
      );
    },
  );
}
