import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../generated/cvc/transcription/room/v1/types.pb.dart';
import '../../../generated/cvc/transcription/util/problem.pb.dart';
import '../../../generated/cvc/transcription/webhook/v1/types.pb.dart';
import '../../../util/format_date.dart';
import '../../../util/request_dialog.dart';
import 'webhook_admin.dart';

/// What can be picked, and how it's shown
const verbs = {
  WebhookVerb.START: 'Start recording',
  WebhookVerb.PAUSE: 'Pause recording',
  WebhookVerb.STOP: 'Stop recording',
};

/// Like `Start recording in Exam 1`. [room] is null or empty if it was deleted.
String describeAction(WebhookAction action, String? room) =>
    '${verbs[action.verb] ?? 'Unknown action'} in '
    '${room == null || room.isEmpty ? 'a deleted room' : room}';

/// Adds a webhook, or changes [webhook] if it isn't null. Completes with the webhook, or
/// null if it was canceled.
///
/// [rooms] are all of them, to pick from.
Future<Webhook?> showWebhookDialog(
  BuildContext context, {
  required WebhookAdmin admin,
  required List<Room> rooms,
  Webhook? webhook,
}) async {
  Webhook? saved;
  await RequestDialog(
    title: webhook == null ? 'Add webhook' : 'Edit webhook',
    action: webhook == null ? 'Add' : 'Save',
    message: rooms.isEmpty
        ? 'There are no rooms yet. Add one first.'
        : webhook == null
        ? null
        : 'Its URL stays the same.',
    // Otherwise adding one without a room would just close it
    sendUnedited: webhook == null,
    inputs: [
      RequestInput.choice(
        Field.ROOM_UUID,
        'Room',
        value: webhook?.action.roomUuid ?? '',
        choices: {for (final room in rooms) room.uuid: room.name},
      ),
      RequestInput.choice(
        Field.VERB,
        'Action',
        value: webhook?.action.verb.name ?? '',
        choices: {
          for (final MapEntry(:key, :value) in verbs.entries) key.name: value,
        },
      ),
    ],
    submit: (edited) async {
      final room = edited[Field.ROOM_UUID];
      final verb = verbs.keys
          .where((verb) => verb.name == edited[Field.VERB])
          .firstOrNull;
      saved = webhook == null
          ? await admin.add(roomUuid: room ?? '', verb: verb)
          : await admin.edit(webhook.uuid, roomUuid: room, verb: verb);
    },
  ).show(context);
  return saved;
}

/// Everything about a webhook, with a button to copy its URL
class WebhookDetails extends StatefulWidget {
  const WebhookDetails({
    super.key,
    required this.changes,
    required this.find,
    required this.nameOf,
    required this.onEdit,
  });

  /// Notifies when the webhook may have changed
  final Listenable changes;

  /// Gets the webhook as it is now. Null if it was deleted.
  final Webhook? Function() find;

  /// The name of a room now. Null if it was deleted.
  final String? Function(String roomUuid) nameOf;

  final void Function(Webhook webhook) onEdit;

  @override
  State<WebhookDetails> createState() => _WebhookDetailsState();
}

class _WebhookDetailsState extends State<WebhookDetails> {
  bool _isCopied = false;

  Future<void> _copy(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) setState(() => _isCopied = true);
  }

  Widget _part(String label, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      child,
    ],
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.changes,
    builder: (context, _) {
      final webhook = widget.find();
      final close = TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      );
      if (webhook == null) {
        return AlertDialog(
          title: const Text('Webhook'),
          content: const Text('It was deleted.'),
          actions: [close],
        );
      }
      final call = webhook.hasLastCall() ? webhook.lastCall : null;
      return AlertDialog(
        title: Text(
          describeAction(
            webhook.action,
            widget.nameOf(webhook.action.roomUuid),
          ),
        ),
        scrollable: true,
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              _part(
                'URL',
                Row(
                  children: [
                    Expanded(child: SelectableText(webhook.url)),
                    IconButton(
                      onPressed: () => _copy(webhook.url),
                      tooltip: _isCopied ? 'Copied' : 'Copy URL',
                      icon: Icon(_isCopied ? Icons.check : Icons.copy),
                    ),
                  ],
                ),
              ),
              const Text(
                'Send a POST request to it. Everyone who has this URL can use it, so '
                'keep it secret.',
              ),
              _part(
                'State',
                Text(
                  webhook.state == WebhookState.DISABLED
                      ? 'Disabled, calling it does nothing'
                      : 'Active',
                ),
              ),
              _part(
                'Last called',
                Text(
                  call == null
                      ? 'Never'
                      : '${formatDate(context, call.time)}\n'
                            '${describeAction(call.action, call.roomName)}',
                ),
              ),
              if (call != null && call.hasProblem())
                Text(
                  'It didn\'t work: ${call.problem}',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              widget.onEdit(webhook);
            },
            child: const Text('Edit'),
          ),
          close,
        ],
      );
    },
  );
}
