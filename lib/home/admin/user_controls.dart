import 'package:material_ui/material_ui.dart';
import 'package:protobuf/protobuf.dart' show ProtobufEnum;

// State is also the name of a Flutter class
import '../../generated/cvc/transcription/user/v1/types.pb.dart' hide State;
import '../../generated/cvc/transcription/user/v1/types.pb.dart'
    as types
    show State;
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../session.dart';
import '../../util/enum_label.dart';
import '../../util/request_dialog.dart';
import '../users/edit_dialog.dart';
import '../users/user_details.dart';
import 'user_admin.dart';

/// Everything an admin can change about a user.
///
/// What isn't allowed, like changing the password of another admin, is left to
/// the server. It says why.
class UserControls extends StatefulWidget {
  const UserControls({
    super.key,
    required this.userAdmin,
    required this.user,
    required this.isMe,
    required this.onChanged,
  });

  final UserAdmin userAdmin;
  final User user;

  /// If this is the admin who is logged in
  final bool isMe;

  /// Called with the user after every change to them
  final ValueChanged<User> onChanged;

  @override
  State<UserControls> createState() => _UserControlsState();
}

class _UserControlsState extends State<UserControls> {
  static const _states = [
    types.State.PENDING_APPROVAL,
    types.State.ACTIVE,
    types.State.DISABLED,
    types.State.DELETED,
  ];

  User get _user => widget.user;
  bool _busy = false;

  String get _name => '${_user.firstName} ${_user.lastName}';

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Makes a request that doesn't have a dialog to show its problems in
  Future<void> _run(Future<void> Function() request) async {
    setState(() => _busy = true);
    try {
      await request();
    } on RequestException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String message, String action) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _changeState(types.State state) async {
    if (state == _user.state) return;
    // Only letting someone in doesn't log anyone out
    if (state != types.State.ACTIVE) {
      final confirmed = await _confirm(
        'Change to ${enumLabel(state).toLowerCase()}?',
        widget.isMe
            ? 'This is your own account. You will be logged out, and can\'t '
                  'log in until another admin makes you active again.'
            : '$_name will be logged out everywhere, and can\'t log in until '
                  'an admin makes them active again.',
        'Change',
      );
      if (!confirmed) return;
    }
    await _run(() async {
      widget.onChanged(await widget.userAdmin.updateState(_user.uuid, state));
    });
  }

  Future<void> _changePrivileges(Privileges privileges) async {
    if (privileges == _user.privileges) return;
    if (privileges == Privileges.ADMIN) {
      final confirmed = await _confirm(
        'Make $_name an admin?',
        'They will be able to manage every user. This can\'t be undone in the '
            'app, only in the database.',
        'Make admin',
      );
      if (!confirmed) return;
    }
    await _run(() async {
      widget.onChanged(
        await widget.userAdmin.updatePrivileges(_user.uuid, privileges),
      );
    });
  }

  Future<void> _edit() => showEditUserDialog(
    context,
    title: 'Edit details',
    user: _user,
    save: ({firstName, lastName, alias}) async => widget.onChanged(
      await widget.userAdmin.updateDetails(
        _user.uuid,
        firstName: firstName,
        lastName: lastName,
        alias: alias,
      ),
    ),
  );

  Future<void> _changePassword() async {
    final changed = await RequestDialog(
      title: 'Change password',
      message: '$_name will be logged out everywhere.',
      inputs: const [RequestInput.password(Field.PASSWORD, 'New password')],
      submit: (edited) =>
          widget.userAdmin.changePassword(_user.uuid, edited[Field.PASSWORD]!),
    ).show(context);
    if (changed ?? false) _showMessage('The password was changed');
  }

  Future<void> _resetPasswordAttempts() => _run(() async {
    await widget.userAdmin.resetPasswordAttempts(_user.uuid);
    _showMessage('$_name can try to log in again');
  });

  Widget _dropdown<T extends ProtobufEnum>(
    T value,
    List<T> values,
    void Function(T) onChanged,
  ) => DropdownButton<T>(
    value: value,
    items: [
      for (final value in values)
        DropdownMenuItem(value: value, child: Text(enumLabel(value))),
    ],
    onChanged: _busy ? null : (value) => onChanged(value as T),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Card.outlined(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.how_to_reg_outlined),
                title: const Text('State'),
                trailing: _dropdown(_user.state, _states, _changeState),
              ),
              if (hasPrivilegesToShow(_user))
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: const Text('Privileges'),
                  trailing: _dropdown(
                    _user.privileges,
                    Privileges.values,
                    _changePrivileges,
                  ),
                ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: _busy ? null : _edit,
          icon: const Icon(Icons.edit),
          label: const Text('Edit details'),
        ),
        OutlinedButton.icon(
          onPressed: _busy ? null : _changePassword,
          icon: const Icon(Icons.password),
          label: const Text('Change password'),
        ),
        Tooltip(
          message: 'For when they used the wrong password too many times',
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _resetPasswordAttempts,
            icon: const Icon(Icons.lock_open),
            label: const Text('Reset password attempts'),
          ),
        ),
      ],
    );
  }
}
