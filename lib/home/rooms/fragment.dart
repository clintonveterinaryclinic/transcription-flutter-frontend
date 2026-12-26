import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/room/v1/types.pb.dart';
import '../../generated/cvc/transcription/transcription/v1/types.pb.dart';
import '../admin/rooms/room_admin.dart';
import '../analysis/analyses.dart';
import '../chat/chats.dart';
import '../live_list.dart';
import '../transcription/recorder.dart';
import '../transcription/recording_controls.dart';
import '../transcription/recording_status.dart';
import '../transcription/transcription_page.dart';

/// Every room, to record what is said in it. Admins change the rooms themselves in the
/// admin menu.
class RoomsFragment extends StatefulWidget {
  const RoomsFragment({
    super.key,
    required this.admin,
    required this.recorder,
    required this.chats,
    required this.analyses,
  });

  /// Only to watch the rooms, everyone from staff can do that
  final RoomAdmin admin;

  final Recorder recorder;
  final Chats chats;
  final Analyses analyses;

  @override
  State<RoomsFragment> createState() => _RoomsFragmentState();
}

class _RoomsFragmentState extends State<RoomsFragment> {
  late final _rooms = LiveList(widget.admin.watch);

  @override
  void dispose() {
    _rooms.dispose();
    super.dispose();
  }

  Widget _room(Room room) {
    final last = room.hasTranscription() ? room.transcription : null;
    // Also while it's paused
    final isRecording = last != null && last.state != RecordingState.STOPPED;
    return Card(
      key: ValueKey(room.uuid),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(room.name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            if (isRecording)
              RecordingStatus(last)
            else
              Text(
                room.hasMicrophone()
                    ? 'Not recording'
                    : 'Needs a microphone before it can be recorded',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 12),
            RecordingControls(
              recorder: widget.recorder,
              transcription: last,
              onStart: room.hasMicrophone()
                  ? () => widget.recorder.start(room.uuid)
                  : null,
              others: [
                TextButton.icon(
                  onPressed: last == null
                      ? null
                      : () => showTranscription(
                          context,
                          widget.recorder,
                          widget.chats,
                          widget.analyses,
                          last,
                        ),
                  icon: const Icon(Icons.edit_note),
                  label: Text(
                    isRecording
                        ? 'View transcription'
                        : 'View latest transcription',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _rooms,
      builder: (context, _) {
        final rooms = _rooms.all;
        return Column(
          children: [
            if (_rooms.isDisconnected)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('Unable to reach the server. Trying again…'),
              ),
            Expanded(
              child: switch (rooms) {
                null when _rooms.isDisconnected => const SizedBox.shrink(),
                null => const Center(child: CircularProgressIndicator()),
                [] => const Center(child: Text('There are no rooms yet')),
                final rooms => ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: rooms.length,
                  itemBuilder: (context, index) => _room(rooms[index]),
                ),
              },
            ),
          ],
        );
      },
    );
  }
}
