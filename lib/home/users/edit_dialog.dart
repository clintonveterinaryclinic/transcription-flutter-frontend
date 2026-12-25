import 'package:flutter/widgets.dart';

import '../../generated/cvc/transcription/user/v1/types.pb.dart' show User;
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../util/request_dialog.dart';
import 'user_details.dart';

/// Edits the details of [user]. [save] only gets the ones that were edited, the
/// rest are null. A blank alias removes it.
Future<void> showEditUserDialog(
  BuildContext context, {
  required String title,
  required User user,
  required Future<void> Function({
    String? firstName,
    String? lastName,
    String? alias,
  })
  save,
}) => RequestDialog(
  title: title,
  inputs: [
    RequestInput(Field.FIRST_NAME, 'First name', value: user.firstName),
    RequestInput(Field.LAST_NAME, 'Last name', value: user.lastName),
    RequestInput(Field.ALIAS, 'Alias (optional)', value: user.alias),
    // The server doesn't have a request to change it
    RequestInput.readOnly(
      Field.USER_CODE,
      'User code',
      value: userCodeLabel(user),
    ),
  ],
  submit: (edited) => save(
    firstName: edited[Field.FIRST_NAME],
    lastName: edited[Field.LAST_NAME],
    alias: edited[Field.ALIAS],
  ),
).show(context);
