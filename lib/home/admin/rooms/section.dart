import 'package:material_ui/material_ui.dart';

import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import '../../../generated/cvc/transcription/room/v1/types.pb.dart';
import '../../../session.dart';
import '../confirm.dart';
import '../../live_list.dart';
import '../microphones/microphone_admin.dart';
import 'room_admin.dart';
import 'room_dialog.dart';
import 'room_microphones.dart';

/// Every room and its microphone. Admins can add, change and delete them here.
class RoomsSection extends StatefulWidget {
  const RoomsSection({
    super.key,
    required this.admin,
    required this.microphoneAdmin,
  });

  final RoomAdmin admin;

  /// For the names of the microphones
  final MicrophoneAdmin microphoneAdmin;

  @override
  State<RoomsSection> createState() => _RoomsSectionState();
}

class _RoomsSectionState extends State<RoomsSection> {
  late final _rooms = LiveList(widget.admin.watch);
  late final _servers = LiveList(widget.microphoneAdmin.watchServers);

  // UUIDs of the ones that are being deleted
  final _deleting = <String>{};

  @override
  void dispose() {
    _rooms.dispose();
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

  Future<Room?> _showDialog([Room? room]) => showRoomDialog(
    context,
    admin: widget.admin,
    rooms: _rooms.all!,
    servers: _servers.all!,
    room: room,
  );

  Future<void> _add() async {
    final room = await _showDialog();
    if (room != null) _showMessage('${room.name} was added');
  }

  Future<void> _delete(Room room) async {
    final confirmed = await confirm(
      context,
      title: 'Delete ${room.name}?',
      message: 'This can\'t be undone.',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting.add(room.uuid));
    try {
      await widget.admin.delete(room.uuid);
      _showMessage('${room.name} was deleted');
    } on RequestException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _deleting.remove(room.uuid));
    }
  }

  String _microphone(
    Room room,
    List<MicrophoneServer> servers,
    Map<MicrophoneId, String> names,
  ) {
    final id = microphoneOf(room);
    if (id == null) return 'No microphone';
    final name = names[id];
    if (name == null) return 'Its microphone isn\'t plugged in';
    final isOnline = servers.any((s) => s.uuid == id.server && s.online);
    return isOnline ? name : '$name, offline';
  }

  Widget _list(List<Room> rooms, List<MicrophoneServer> servers) {
    if (rooms.isEmpty) {
      return const Center(child: Text('There are no rooms yet'));
    }
    final names = nameMicrophones(servers);
    return ListView.builder(
      // So the last one can be scrolled above the button
      padding: const EdgeInsets.only(top: 8, bottom: 88),
      itemCount: rooms.length,
      itemBuilder: (context, index) {
        final room = rooms[index];
        return ListTile(
          key: ValueKey(room.uuid),
          leading: const Icon(Icons.meeting_room_outlined),
          title: Text(room.name),
          subtitle: Text(_microphone(room, servers, names)),
          trailing: IconButton(
            onPressed: _deleting.contains(room.uuid)
                ? null
                : () => _delete(room),
            tooltip: 'Delete ${room.name}',
            icon: const Icon(Icons.delete_outline),
          ),
          onTap: () => _showDialog(room),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_rooms, _servers]),
    builder: (context, _) {
      final rooms = _rooms.all;
      final servers = _servers.all;
      final isLoaded = rooms != null && servers != null;
      final isDisconnected = _rooms.isDisconnected || _servers.isDisconnected;
      return Scaffold(
        // Always there, because Flutter animates it when it's added later
        floatingActionButton: FloatingActionButton.extended(
          onPressed: isLoaded ? _add : null,
          icon: const Icon(Icons.add),
          label: const Text('Add room'),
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
                      ? _list(rooms, servers)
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
