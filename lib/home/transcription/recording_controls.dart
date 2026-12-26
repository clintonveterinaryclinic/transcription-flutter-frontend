import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/transcription/v1/types.pb.dart';
import '../../session.dart';
import 'recorder.dart';

/// Buttons to start, pause, resume and stop recording in a room. The server sends the
/// changes to everyone, so they only change after that.
class RecordingControls extends StatefulWidget {
  const RecordingControls({
    super.key,
    required this.recorder,
    this.transcription,
    this.onStart,
    this.others = const [],
  });

  final Recorder recorder;

  /// The last one of the room. Null if there isn't one.
  final Transcription? transcription;

  /// What the start button does. It's disabled if this is null.
  final Future<void> Function()? onStart;

  /// More buttons, after these
  final List<Widget> others;

  @override
  State<RecordingControls> createState() => _RecordingControlsState();
}

class _RecordingControlsState extends State<RecordingControls> {
  bool _isBusy = false;

  Future<void> _do(Future<void> Function() request) async {
    setState(() => _isBusy = true);
    try {
      await request();
    } on RequestException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  VoidCallback? _onPressed(Future<void> Function()? request) =>
      _isBusy || request == null ? null : () => _do(request);

  @override
  Widget build(BuildContext context) {
    final uuid = widget.transcription?.uuid ?? '';
    final state = widget.transcription?.state;
    final isActive =
        state == RecordingState.RECORDING || state == RecordingState.PAUSED;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (!isActive)
          FilledButton.icon(
            onPressed: _onPressed(widget.onStart),
            icon: const Icon(Icons.fiber_manual_record),
            label: const Text('Start'),
          ),
        if (state == RecordingState.RECORDING)
          FilledButton.tonalIcon(
            onPressed: _onPressed(() => widget.recorder.pause(uuid)),
            icon: const Icon(Icons.pause),
            label: const Text('Pause'),
          ),
        if (state == RecordingState.PAUSED)
          FilledButton.icon(
            onPressed: _onPressed(() => widget.recorder.resume(uuid)),
            icon: const Icon(Icons.fiber_manual_record),
            label: const Text('Resume'),
          ),
        if (isActive)
          FilledButton.tonalIcon(
            onPressed: _onPressed(() => widget.recorder.stop(uuid)),
            icon: const Icon(Icons.stop),
            label: const Text('Stop'),
          ),
        ...widget.others,
      ],
    );
  }
}
