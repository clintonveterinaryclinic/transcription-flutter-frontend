import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/transcription/v1/types.pb.dart';
import '../../util/end_follower.dart';
import '../../util/format_date.dart';
import '../analysis/analyses.dart';
import '../chat/chats.dart';
import 'live_transcription.dart';
import 'recorder.dart';
import 'recording_controls.dart';
import 'recording_status.dart';
import 'transcription_actions.dart';

/// Opens the text of a transcription, until they go back
Future<void> showTranscription(
  BuildContext context,
  Recorder recorder,
  Chats chats,
  Analyses analyses,
  Transcription transcription,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => TranscriptionPage(
      recorder: recorder,
      chats: chats,
      analyses: analyses,
      transcription: transcription,
    ),
  ),
);

/// The text of a transcription, live if it's still being recorded
class TranscriptionPage extends StatefulWidget {
  const TranscriptionPage({
    super.key,
    required this.recorder,
    required this.chats,
    required this.analyses,
    required this.transcription,
  });

  final Recorder recorder;
  final Chats chats;
  final Analyses analyses;
  final Transcription transcription;

  @override
  State<TranscriptionPage> createState() => _TranscriptionPageState();
}

class _TranscriptionPageState extends State<TranscriptionPage> {
  late final _live = LiveTranscription(widget.recorder, widget.transcription);
  final _scroll = EndFollower();

  @override
  void initState() {
    super.initState();
    _live.addListener(_followEnd);
  }

  @override
  void dispose() {
    _live.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Keeps showing what is new, unless they scrolled up to read something. One that
  /// is stopped starts at the beginning.
  void _followEnd() => _scroll.follow(
    isFirst: _live.transcription.state != RecordingState.STOPPED,
  );

  Widget _chunk(TranscriptionChunk chunk, {bool isDraft = false}) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              formatTime(Duration(milliseconds: chunk.timeDiffMs.toInt())),
              style: theme.textTheme.bodySmall?.copyWith(
                color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: Text(
              chunk.text,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: isDraft ? muted : null,
                fontStyle: isDraft ? FontStyle.italic : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _text() {
    final chunks = _live.chunks;
    if (_live.isGone) {
      return const Center(child: Text('This transcription was deleted'));
    }
    if (chunks == null) {
      // The message about the connection is enough
      return _live.isDisconnected
          ? const SizedBox.shrink()
          : const Center(child: CircularProgressIndicator());
    }
    final draft = _live.draft;
    if (chunks.isEmpty && draft == null) {
      return Center(
        child: Text(
          _live.transcription.state == RecordingState.RECORDING
              ? 'Nothing was said yet'
              : 'Nothing was said',
        ),
      );
    }
    return SelectionArea(
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: chunks.length + (draft == null ? 0 : 1),
        itemBuilder: (context, index) => index < chunks.length
            ? _chunk(chunks[index])
            : _chunk(draft!, isDraft: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _live,
      builder: (context, _) {
        final transcription = _live.transcription;
        final isStopped = transcription.state == RecordingState.STOPPED;
        final muted = TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );
        final length = formatTime(lengthOf(transcription, DateTime.now()));
        // The first ones didn't have it
        final username = transcription.startedByUsername;
        return Scaffold(
          appBar: AppBar(title: Text(transcription.roomName)),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(
                      '${formatDate(context, transcription.started)} · '
                      '${isStopped ? '$length · ' : ''}'
                      'Started by ${transcription.startedBy}'
                      '${username.isEmpty ? '' : ' (@$username)'}',
                      style: muted,
                    ),
                    if (!isStopped) ...[
                      RecordingStatus(transcription),
                      RecordingControls(
                        recorder: widget.recorder,
                        transcription: transcription,
                      ),
                    ],
                    if (isStopped && (_live.chunks?.isNotEmpty ?? false))
                      TranscriptionActions(
                        chats: widget.chats,
                        analyses: widget.analyses,
                        transcription: transcription,
                      ),
                    if (_live.isDisconnected)
                      const Text('Unable to reach the server. Trying again…'),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(child: _text()),
            ],
          ),
        );
      },
    );
  }
}
