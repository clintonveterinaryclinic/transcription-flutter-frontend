import 'package:flutter/widgets.dart';

import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import '../../../generated/cvc/transcription/room/v1/types.pb.dart';
import '../../../generated/cvc/transcription/util/problem.pb.dart';
import '../../../util/request_dialog.dart';
import '../microphones/microphone_admin.dart' show MicrophoneId;
import 'room_admin.dart';
import 'room_microphones.dart';

String _key(MicrophoneId? id) =>
    id == null ? '' : '${id.server} ${id.microphone}';

/// Adds a room, or changes [room] if it isn't null. Completes with the room, or
/// null if it was canceled.
///
/// [rooms] and [servers] are all of them, to know which microphones can be picked.
Future<Room?> showRoomDialog(
  BuildContext context, {
  required RoomAdmin admin,
  required List<Room> rooms,
  required List<MicrophoneServer> servers,
  Room? room,
}) async {
  final current = room == null ? null : microphoneOf(room);
  final names = nameMicrophones(servers);
  // A microphone can only be in one room
  final taken = {
    for (final other in rooms)
      if (other.uuid != room?.uuid) ?microphoneOf(other),
  };
  final free = {
    for (final id in names.keys)
      if (!taken.contains(id)) _key(id): id,
  };

  Room? saved;
  await RequestDialog(
    title: room == null ? 'Add room' : 'Edit room',
    action: room == null ? 'Add' : 'Save',
    message: names.isEmpty
        ? 'There are no microphones to pick from right now. You can also do that '
              'later.'
        : names.keys.any(taken.contains)
        ? 'Microphones that are in another room aren\'t shown.'
        : null,
    // Otherwise adding one without a name would just close it
    sendUnedited: room == null,
    inputs: [
      RequestInput(Field.NAME, 'Name', value: room?.name ?? ''),
      RequestInput.choice(
        Field.MICROPHONE_UUID,
        'Microphone',
        value: _key(current),
        choices: {
          _key(null): 'No microphone',
          // It stays in the room when it's unplugged
          if (current != null && !names.containsKey(current))
            _key(current): 'The one it has now, which isn\'t plugged in',
          for (final MapEntry(:key, value: id) in free.entries) key: names[id]!,
        },
      ),
    ],
    submit: (edited) async {
      final name = edited[Field.NAME];
      final microphone = edited[Field.MICROPHONE_UUID];
      saved = room == null
          ? await admin.add(name: name ?? '', microphone: free[microphone])
          : await admin.edit(
              room.uuid,
              name: name,
              microphone: free[microphone],
              removeMicrophone: microphone == _key(null),
            );
    },
  ).show(context);
  return saved;
}
