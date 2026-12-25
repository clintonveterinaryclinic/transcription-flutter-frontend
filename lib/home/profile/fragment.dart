import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/user/v1/types.pb.dart' show User;
import '../../session.dart';
import '../my_details.dart';
import '../users/edit_dialog.dart';
import '../users/user_details.dart';

/// Details of the logged in user, and logging out
class ProfileFragment extends StatefulWidget {
  const ProfileFragment({super.key, required this.session, required this.me});

  final Session session;
  final MyDetails me;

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
