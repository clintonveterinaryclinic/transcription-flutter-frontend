import 'package:material_ui/material_ui.dart';

import '../../../generated/cvc/transcription/room/v1/types.pb.dart';
import '../../../generated/cvc/transcription/webhook/v1/types.pb.dart';
import '../../../session.dart';
import '../../../util/format_date.dart';
import '../../live_list.dart';
import '../confirm.dart';
import '../rooms/room_admin.dart';
import 'webhook_admin.dart';
import 'webhook_dialog.dart';

/// Every webhook. Admins can view, add, change, disable and delete them here.
class WebhooksSection extends StatefulWidget {
  const WebhooksSection({
    super.key,
    required this.admin,
    required this.roomAdmin,
  });

  final WebhookAdmin admin;

  /// For the names of the rooms
  final RoomAdmin roomAdmin;

  @override
  State<WebhooksSection> createState() => _WebhooksSectionState();
}

class _WebhooksSectionState extends State<WebhooksSection> {
  late final _webhooks = LiveList(widget.admin.watch);
  late final _rooms = LiveList(widget.roomAdmin.watch);
  late final _changes = Listenable.merge([_webhooks, _rooms]);

  // UUIDs of the ones that are being changed or deleted
  final _busy = <String>{};

  // UUIDs of the ones that were in the list, to know that they were deleted
  final _seen = <String>{};

  @override
  void dispose() {
    _webhooks.dispose();
    _rooms.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String? _nameOf(String roomUuid) =>
      _rooms.all?.where((room) => room.uuid == roomUuid).firstOrNull?.name;

  String _describe(Webhook webhook) =>
      describeAction(webhook.action, _nameOf(webhook.action.roomUuid));

  // The list isn't changed here, the server sends it again

  void _view(Webhook webhook) => showDialog<void>(
    context: context,
    builder: (_) => WebhookDetails(
      changes: _changes,
      // It can be new, and not be in the list yet
      find: () {
        final found = _webhooks.all!
            .where((other) => other.uuid == webhook.uuid)
            .firstOrNull;
        if (found != null) _seen.add(found.uuid);
        return found ?? (_seen.contains(webhook.uuid) ? null : webhook);
      },
      nameOf: _nameOf,
      onEdit: _edit,
    ),
  );

  Future<void> _add() async {
    final webhook = await showWebhookDialog(
      context,
      admin: widget.admin,
      rooms: _rooms.all!,
    );
    // They need its URL now
    if (webhook != null && mounted) _view(webhook);
  }

  Future<void> _edit(Webhook webhook) async {
    final saved = await showWebhookDialog(
      context,
      admin: widget.admin,
      rooms: _rooms.all!,
      webhook: webhook,
    );
    if (saved != null) _showMessage('The webhook was saved');
  }

  Future<void> _request(
    Webhook webhook,
    Future<void> Function() call,
    String message,
  ) async {
    setState(() => _busy.add(webhook.uuid));
    try {
      await call();
      _showMessage(message);
    } on RequestException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busy.remove(webhook.uuid));
    }
  }

  Future<void> _setActive(Webhook webhook, bool active) => _request(
    webhook,
    () => widget.admin.edit(
      webhook.uuid,
      state: active ? WebhookState.ACTIVE : WebhookState.DISABLED,
    ),
    active ? 'The webhook is active' : 'The webhook is disabled',
  );

  Future<void> _delete(Webhook webhook) async {
    final confirmed = await confirm(
      context,
      title: 'Delete this webhook?',
      message:
          '${_describe(webhook)}. This can\'t be undone, and a new one has '
          'another URL.',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await _request(
      webhook,
      () => widget.admin.delete(webhook.uuid),
      'The webhook was deleted',
    );
  }

  String _status(Webhook webhook) {
    final call = webhook.lastCall;
    final called = !webhook.hasLastCall()
        ? 'Never called'
        : call.hasProblem()
        ? 'Didn\'t work on ${formatDate(context, call.time)}: ${call.problem}'
        : 'Last called ${formatDate(context, call.time)}';
    return webhook.state == WebhookState.DISABLED
        ? 'Disabled · $called'
        : called;
  }

  Widget _list(List<Webhook> webhooks, List<Room> rooms) {
    if (webhooks.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'There are no webhooks yet. With one, another program or a button can '
            'start, pause or stop recording in a room.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    // By room like in the other tab, and the deleted rooms last
    final order = {for (final (index, room) in rooms.indexed) room.uuid: index};
    int position(Webhook webhook) =>
        order[webhook.action.roomUuid] ?? rooms.length;
    final sorted = [...webhooks]
      ..sort((a, b) {
        final byRoom = position(a).compareTo(position(b));
        if (byRoom != 0) return byRoom;
        final byVerb = a.action.verb.value.compareTo(b.action.verb.value);
        return byVerb != 0 ? byVerb : a.uuid.compareTo(b.uuid);
      });
    return ListView.builder(
      // So the last one can be scrolled above the button
      padding: const EdgeInsets.only(top: 8, bottom: 88),
      itemCount: sorted.length,
      itemBuilder: (context, index) {
        final webhook = sorted[index];
        final isActive = webhook.state == WebhookState.ACTIVE;
        final isBusy = _busy.contains(webhook.uuid);
        return ListTile(
          key: ValueKey(webhook.uuid),
          leading: Icon(switch (webhook.action.verb) {
            WebhookVerb.START => Icons.play_arrow,
            WebhookVerb.PAUSE => Icons.pause,
            WebhookVerb.STOP => Icons.stop,
            _ => Icons.webhook,
          }),
          title: Text(_describe(webhook)),
          subtitle: Text(_status(webhook)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: isActive ? 'Disable' : 'Enable',
                child: Switch(
                  value: isActive,
                  onChanged: isBusy
                      ? null
                      : (active) => _setActive(webhook, active),
                ),
              ),
              IconButton(
                onPressed: isBusy ? null : () => _delete(webhook),
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          onTap: () => _view(webhook),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final webhooks = _webhooks.all;
      final rooms = _rooms.all;
      final isLoaded = webhooks != null && rooms != null;
      final isDisconnected = _webhooks.isDisconnected || _rooms.isDisconnected;
      return Scaffold(
        // Always there, because Flutter animates it when it's added later
        floatingActionButton: FloatingActionButton.extended(
          onPressed: isLoaded ? _add : null,
          icon: const Icon(Icons.add),
          label: const Text('Add webhook'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                if (isDisconnected)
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
                  child: isLoaded
                      ? _list(webhooks, rooms)
                      : isDisconnected
                      ? const SizedBox.shrink()
                      : const Center(child: CircularProgressIndicator()),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
