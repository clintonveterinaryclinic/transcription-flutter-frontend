import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/transcription/v1/types.pb.dart';

/// Like `4:05` or `1:04:05`
String formatTime(Duration time) {
  String pad(int number) => '$number'.padLeft(2, '0');
  final minutes = time.inMinutes.remainder(60);
  final seconds = pad(time.inSeconds.remainder(60));
  return time.inHours == 0
      ? '$minutes:$seconds'
      : '${time.inHours}:${pad(minutes)}:$seconds';
}

/// How long it has been recording at [now]. Pauses don't count.
Duration lengthOf(Transcription transcription, DateTime now) {
  final sinceResumed = transcription.hasResumedMs()
      ? now.millisecondsSinceEpoch - transcription.resumedMs.toInt()
      : 0;
  return Duration(
    milliseconds:
        transcription.lengthMs.toInt() +
        // The clock of this device can be behind the one of the server
        (sinceResumed < 0 ? 0 : sinceResumed),
  );
}

/// If something is being recorded with a pause or not, for how long, and if there is a
/// problem with it
class RecordingStatus extends StatefulWidget {
  const RecordingStatus(this.transcription, {super.key});

  final Transcription transcription;

  @override
  State<RecordingStatus> createState() => _RecordingStatusState();
}

class _RecordingStatusState extends State<RecordingStatus> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(RecordingStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Only while the time goes on
  void _startTimer() {
    if (!widget.transcription.hasResumedMs()) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final transcription = widget.transcription;
    final colors = Theme.of(context).colorScheme;
    final (label, icon, color) = switch (transcription.state) {
      RecordingState.RECORDING => (
        'Recording',
        Icons.fiber_manual_record,
        colors.error,
      ),
      RecordingState.PAUSED => ('Paused', Icons.pause, colors.onSurfaceVariant),
      _ => ('Not recording', Icons.stop, colors.onSurfaceVariant),
    };
    final length = formatTime(lengthOf(transcription, DateTime.now()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                transcription.state == RecordingState.STOPPED
                    ? label
                    : '$label · $length',
                // So the text doesn't move when the time changes
                style: TextStyle(
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        if (transcription.hasProblem())
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${transcription.problem} What is said now is lost.',
              style: TextStyle(color: colors.error),
            ),
          ),
      ],
    );
  }
}
