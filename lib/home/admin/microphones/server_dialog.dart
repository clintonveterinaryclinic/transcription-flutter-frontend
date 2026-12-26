import 'package:flutter/widgets.dart';

import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import '../../../generated/cvc/transcription/util/problem.pb.dart';
import '../../../util/request_dialog.dart';
import 'microphone_admin.dart';

/// Adds a microphone server, or changes [server] if it isn't null. Completes with
/// it, or null if it was canceled.
Future<MicrophoneServer?> showServerDialog(
  BuildContext context, {
  required MicrophoneAdmin admin,
  MicrophoneServer? server,
}) async {
  MicrophoneServer? saved;
  await RequestDialog(
    title: server == null ? 'Add microphone server' : 'Edit microphone server',
    action: server == null ? 'Add' : 'Save',
    // Without a port it's 80, which is almost never right
    message:
        'The URL is the address of the computer with the microphones, and the '
        'port of its microphone server. For example http://10.0.0.5:50051.',
    // Otherwise adding one without typing anything would just close it
    sendUnedited: server == null,
    inputs: [
      RequestInput(Field.NAME, 'Name', value: server?.name ?? ''),
      RequestInput.url(Field.URL, 'URL', value: server?.url ?? ''),
    ],
    submit: (edited) async {
      final name = edited[Field.NAME];
      final url = edited[Field.URL];
      saved = server == null
          ? await admin.addServer(name: name ?? '', url: url ?? '')
          : await admin.editServer(server.uuid, name: name, url: url);
    },
  ).show(context);
  return saved;
}
