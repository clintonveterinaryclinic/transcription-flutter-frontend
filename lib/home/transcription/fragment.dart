import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/transcription/v1/types.pb.dart';
import '../../util/format_date.dart';
import '../analysis/analyses.dart';
import '../chat/chats.dart';
import '../paged_list.dart';
import 'recorder.dart';
import 'recording_status.dart';
import 'transcription_page.dart';

/// Every transcription, newest first. Also of rooms that were deleted.
class TranscriptionsFragment extends StatelessWidget {
  const TranscriptionsFragment({
    super.key,
    required this.recorder,
    required this.chats,
    required this.analyses,
    required this.isOpen,
  });

  final Recorder recorder;
  final Chats chats;
  final Analyses analyses;

  /// If it's the one they see. Gets the transcriptions again every time it's opened.
  final bool isOpen;

  @override
  Widget build(BuildContext context) => PagedList<Transcription>(
    isOpen: isOpen,
    empty: 'There are no transcriptions yet',
    load: (after) async {
      final page = await recorder.list(before: after?.uuid);
      return (items: page.transcriptions, hasMore: page.hasMore);
    },
    tile: (context, transcription, open) {
      final state = switch (transcription.state) {
        RecordingState.RECORDING => 'Recording now',
        RecordingState.PAUSED => 'Paused',
        _ => formatTime(lengthOf(transcription, DateTime.now())),
      };
      return ListTile(
        key: ValueKey(transcription.uuid),
        leading: const Icon(Icons.edit_note),
        title: Text(transcription.roomName),
        subtitle: Text(
          '${formatDate(context, transcription.started)} · $state',
        ),
        onTap: () => open(
          () => showTranscription(
            context,
            recorder,
            chats,
            analyses,
            transcription,
          ),
        ),
      );
    },
  );
}
