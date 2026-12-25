import 'package:flutter/widgets.dart';

import '../../generated/cvc/transcription/user/v1/types.pb.dart'
    show Privileges, User;
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../util/enum_label.dart';
import '../../util/request_dialog.dart';
import 'confirm.dart';
import 'user_admin.dart';

/// Adds a user. Completes with them, or null if it was canceled.
Future<User?> showRegisterDialog(
  BuildContext context,
  UserAdmin userAdmin,
) async {
  User? registered;
  await RequestDialog(
    title: 'Add user',
    action: 'Add',
    inputs: [
      const RequestInput.username(Field.USERNAME, 'Username'),
      const RequestInput(Field.FIRST_NAME, 'First name'),
      const RequestInput(Field.LAST_NAME, 'Last name'),
      const RequestInput(Field.ALIAS, 'Alias (optional)'),
      const RequestInput.number(Field.USER_CODE, 'User code (optional)'),
      RequestInput.choice(
        Field.PRIVILEGES,
        'Privileges',
        choices: {
          for (final value in Privileges.values) value.name: enumLabel(value),
        },
      ),
      const RequestInput.password(Field.PASSWORD, 'Password'),
    ],
    confirm: (edited) async =>
        edited[Field.PRIVILEGES] != Privileges.ADMIN.name ||
        await confirmMakeAdmin(context, edited[Field.USERNAME] ?? 'this user'),
    submit: (edited) async => registered = await userAdmin.register(
      // The server says which ones are required
      username: edited[Field.USERNAME] ?? '',
      firstName: edited[Field.FIRST_NAME] ?? '',
      lastName: edited[Field.LAST_NAME] ?? '',
      alias: edited[Field.ALIAS],
      userCode: int.tryParse(edited[Field.USER_CODE] ?? ''),
      privileges: Privileges.values
          .where((value) => value.name == edited[Field.PRIVILEGES])
          .firstOrNull,
      password: edited[Field.PASSWORD]!,
    ),
  ).show(context);
  return registered;
}
