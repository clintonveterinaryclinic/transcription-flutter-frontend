import 'package:material_ui/material_ui.dart';

/// Asks if they are sure. [action] is the label of the button that does it.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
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

/// Asks before someone becomes an admin, because the server can't undo it
Future<bool> confirmMakeAdmin(BuildContext context, String name) => confirm(
  context,
  title: 'Make $name an admin?',
  message:
      'They will be able to manage every user. This can\'t be undone in the '
      'app, only in the database.',
  action: 'Make admin',
);
