import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/auth/v1/types.pb.dart' as auth;
import '../../session.dart';
import '../../util/format_date.dart';
import '../admin/confirm.dart';

/// What a list of sessions can do. The one in the profile and the one of the admins only
/// look different.
mixin ManagesSessions<W extends StatefulWidget> on State<W> {
  // UUIDs of the sessions and users that are being logged out
  final _busy = <String>{};

  bool isBusy(String uuid) => _busy.contains(uuid);

  static String deviceOf(auth.Session session) =>
      session.device.isEmpty ? 'Unknown device' : session.device;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Asks first. The list isn't changed here, the server sends it again. [uuid] is what
  /// is busy until it's done.
  Future<void> askAndLogout(
    String uuid, {
    required String title,
    required String message,
    required Future<void> Function() logout,
    required String done,
  }) async {
    final confirmed = await confirm(
      context,
      title: title,
      message: message,
      action: 'Log out',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy.add(uuid));
    try {
      await logout();
      _showMessage(done);
    } on RequestException catch (e) {
      _showMessage(e.message);
    }
    if (mounted) setState(() => _busy.remove(uuid));
  }

  /// [onLogout] is null while it can't be used. There is no button for the session of this
  /// device, that's what Log out in the profile is for.
  Widget buildTile(auth.Session session, {required VoidCallback? onLogout}) =>
      ListTile(
        key: ValueKey(session.uuid),
        leading: Icon(switch (session.device) {
          'Android' || 'iOS' => Icons.smartphone,
          _ => Icons.computer,
        }),
        title: Text(deviceOf(session)),
        subtitle: Text(
          [
            if (session.isThisSession) 'This device',
            'Expires ${formatDate(context, session.expiration)}',
          ].join('\n'),
        ),
        trailing: session.isThisSession
            ? null
            : IconButton(
                onPressed: onLogout,
                tooltip: 'Log out this device',
                icon: const Icon(Icons.logout),
              ),
      );
}
