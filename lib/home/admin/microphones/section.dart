import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';

import '../../../audio/audio_player.dart';
import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import '../../../session.dart';
import '../confirm.dart';
import '../../live_list.dart';
import 'listening_bar.dart';
import 'microphone_admin.dart';
import 'microphone_listener.dart';
import 'microphone_tile.dart';
import 'server_dialog.dart';

/// Every microphone server with its microphones. Admins can add, change and delete
/// the servers here, and listen to one microphone until they leave.
class MicrophonesSection extends StatefulWidget {
  const MicrophonesSection({
    super.key,
    required this.admin,
    required this.makePlayer,
  });

  final MicrophoneAdmin admin;
  final AudioPlayer Function() makePlayer;

  @override
  State<MicrophonesSection> createState() => _MicrophonesSectionState();
}

class _MicrophonesSectionState extends State<MicrophonesSection> {
  late final _servers = LiveList(widget.admin.watchServers);
  late final _listener = MicrophoneListener(widget.admin, widget.makePlayer());
  late final AppLifecycleListener _lifecycle;

  // UUIDs of the ones that are being deleted
  final _deleting = <String>{};

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // Minimized, or another app on a phone. Then you can't see that you're
      // still listening.
      onHide: () {
        if (_listener.current == null) return;
        _listener.stop(because: 'Stopped because the app was hidden');
      },
      onExitRequested: () async {
        _listener.stop();
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _listener.dispose();
    _servers.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // The list isn't changed here, the server sends it again

  Future<void> _add() async {
    final server = await showServerDialog(context, admin: widget.admin);
    if (server != null) _showMessage('${server.name} was added');
  }

  Future<void> _delete(MicrophoneServer server) async {
    final confirmed = await confirm(
      context,
      title: 'Delete ${server.name}?',
      message:
          'Rooms that use one of its microphones won\'t have a microphone '
          'anymore. This can\'t be undone.',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting.add(server.uuid));
    try {
      await widget.admin.deleteServer(server.uuid);
      _showMessage('${server.name} was deleted');
    } on RequestException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _deleting.remove(server.uuid));
    }
  }

  Widget _server(MicrophoneServer server) {
    final theme = Theme.of(context);
    final color = server.online
        ? theme.colorScheme.primary
        : theme.colorScheme.error;
    final hint = switch ((server.online, server.microphones.isEmpty)) {
      (true, true) => 'No microphones are plugged in',
      (true, false) => null,
      (false, true) => 'Its microphones are shown once it\'s online',
      (false, false) =>
        'These were plugged in the last time it was online. You can\'t listen '
            'to them now.',
    };
    return Card.outlined(
      key: ValueKey(server.uuid),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: Text(server.name, style: theme.textTheme.titleMedium),
            subtitle: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Icon(
                  server.online ? Icons.check_circle : Icons.cloud_off,
                  size: 16,
                  color: color,
                ),
                Text(
                  server.online ? 'Online' : 'Offline',
                  style: theme.textTheme.labelLarge?.copyWith(color: color),
                ),
                Text(server.url),
              ],
            ),
            trailing: IconButton(
              onPressed: _deleting.contains(server.uuid)
                  ? null
                  : () => _delete(server),
              tooltip: 'Delete ${server.name}',
              icon: const Icon(Icons.delete_outline),
            ),
            onTap: () =>
                showServerDialog(context, admin: widget.admin, server: server),
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(hint),
            ),
          for (final microphone in server.microphones) ...[
            const Divider(height: 1),
            MicrophoneTile(
              key: ValueKey(microphone.uuid),
              admin: widget.admin,
              listener: _listener,
              server: server,
              microphone: microphone,
            ),
          ],
        ],
      ),
    );
  }

  Widget _list() {
    final servers = _servers.all;
    if (servers == null && !_servers.isDisconnected) {
      return const Center(child: CircularProgressIndicator());
    }
    final disconnected = Text(
      'Unable to reach the server. Trying again…',
      style: TextStyle(color: Theme.of(context).colorScheme.error),
      textAlign: TextAlign.center,
    );
    if (servers != null && servers.isEmpty) {
      return Column(
        children: [
          if (_servers.isDisconnected)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: disconnected,
            ),
          const Expanded(
            child: Center(child: Text('There are no microphone servers yet')),
          ),
        ],
      );
    }
    return Align(
      alignment: Alignment.topCenter,
      // Not a ListView, that forgets the tiles that are scrolled away
      child: SingleChildScrollView(
        // So the last one can be scrolled above the button
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              if (_servers.isDisconnected) disconnected,
              for (final server in servers ?? const <MicrophoneServer>[])
                _server(server),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          // Only around the list, so the button is above the bar
          child: Scaffold(
            floatingActionButton: FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('Add microphone server'),
            ),
            body: ListenableBuilder(
              listenable: Listenable.merge([_servers, _listener]),
              builder: (context, _) => _list(),
            ),
          ),
        ),
        // At the bottom, so the list doesn't move when it's shown
        ListeningBar(listener: _listener),
      ],
    );
  }
}
