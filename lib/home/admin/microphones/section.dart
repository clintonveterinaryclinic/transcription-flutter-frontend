import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';

import '../../../audio/audio_player.dart';
import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import 'listening_bar.dart';
import 'microphone_admin.dart';
import 'microphone_listener.dart';
import 'microphone_servers.dart';
import 'microphone_tile.dart';

/// Every microphone server with its microphones. Admins can listen to one of
/// them here, until they leave.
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
  late final _servers = MicrophoneServers(widget.admin);
  late final _listener = MicrophoneListener(widget.admin, widget.makePlayer());
  late final AppLifecycleListener _lifecycle;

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
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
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
              ],
            ),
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
    return Align(
      alignment: Alignment.topCenter,
      // Not a ListView, that forgets the tiles that are scrolled away
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              if (_servers.isDisconnected)
                Text(
                  'Unable to reach the server. Trying again…',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  textAlign: TextAlign.center,
                ),
              if (servers != null && servers.isEmpty)
                const Text(
                  'There are no microphone servers yet',
                  textAlign: TextAlign.center,
                ),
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
          child: ListenableBuilder(
            listenable: Listenable.merge([_servers, _listener]),
            builder: (context, _) => _list(),
          ),
        ),
        // At the bottom, so the list doesn't move when it's shown
        ListeningBar(listener: _listener),
      ],
    );
  }
}
