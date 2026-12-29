import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/auth/v1/types.pb.dart' as auth;
import '../live_list.dart';
import '../sessions/manage.dart';
import '../sessions/sessions.dart';

/// The devices where you are logged in. You can log out of them here.
class MySessionsSection extends StatefulWidget {
  const MySessionsSection({
    super.key,
    required this.requests,
    this.isDisconnectedShown = false,
  });

  final MySessions requests;

  /// If the page already says that the server can't be reached
  final bool isDisconnectedShown;

  @override
  State<MySessionsSection> createState() => _MySessionsSectionState();
}

class _MySessionsSectionState extends State<MySessionsSection>
    with ManagesSessions {
  static const _everywhere = 'everywhere';

  late final _sessions = LiveList(widget.requests.watch);

  @override
  void dispose() {
    _sessions.dispose();
    super.dispose();
  }

  Future<void> _logout(auth.Session session) => askAndLogout(
    session.uuid,
    title: 'Log out this device?',
    message:
        '${ManagesSessions.deviceOf(session)}. To use the app there, you have to log in '
        'again.',
    logout: () => widget.requests.logout(session.uuid),
    done: 'The device was logged out',
  );

  Future<void> _logoutEverywhere() => askAndLogout(
    _everywhere,
    title: 'Log out everywhere?',
    message: 'This logs you out on all of your devices, also on this one.',
    logout: widget.requests.logoutEverywhere,
    done: 'You are logged out everywhere',
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _sessions,
    builder: (context, _) {
      final all = _sessions.all;
      final isBusyWithAll = isBusy(_everywhere);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text(
            'Sessions',
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (_sessions.isDisconnected && !widget.isDisconnectedShown)
            Text(
              'Unable to reach the server. Trying again…',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
              textAlign: TextAlign.center,
            ),
          if (all == null) ...[
            if (!_sessions.isDisconnected)
              const Center(child: CircularProgressIndicator()),
          ] else
            Card.outlined(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final session in all)
                    buildTile(
                      session,
                      onLogout: isBusyWithAll || isBusy(session.uuid)
                          ? null
                          : () => _logout(session),
                    ),
                ],
              ),
            ),
          // With only one, it would be the same as Log out
          if (all != null && all.length > 1)
            OutlinedButton.icon(
              onPressed: isBusyWithAll ? null : _logoutEverywhere,
              icon: const Icon(Icons.logout),
              label: const Text('Log out everywhere'),
            ),
        ],
      );
    },
  );
}
