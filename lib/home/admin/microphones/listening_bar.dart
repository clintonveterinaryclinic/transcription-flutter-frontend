import 'package:material_ui/material_ui.dart';

import '../../../audio/level_meter.dart';
import 'microphone_listener.dart';

/// Shows that you're listening, and how loud it is. Also shows why it stopped,
/// and nothing if neither is the case.
class ListeningBar extends StatelessWidget {
  const ListeningBar({super.key, required this.listener});

  final MicrophoneListener listener;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: listener,
    builder: (context, _) {
      if (listener.current != null) return _listening(context);
      if (listener.stoppedBecause case final reason?) {
        return _stopped(context, reason);
      }
      return const SizedBox.shrink();
    },
  );

  Widget _bar({
    required Color color,
    required Color onColor,
    required IconData icon,
    required String title,
    required Widget content,
    required Widget action,
  }) => Material(
    color: color,
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListTile(
          textColor: onColor,
          iconColor: onColor,
          leading: Icon(icon),
          title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: content,
          trailing: action,
        ),
      ),
    ),
  );

  Widget _listening(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _bar(
      color: colors.primaryContainer,
      onColor: colors.onPrimaryContainer,
      icon: Icons.hearing,
      title: 'Listening to ${listener.name}',
      content: ValueListenableBuilder(
        valueListenable: listener.heard,
        builder: (context, heard, _) => _Level(heard: heard),
      ),
      action: FilledButton(onPressed: listener.stop, child: const Text('Stop')),
    );
  }

  Widget _stopped(BuildContext context, String reason) {
    final colors = Theme.of(context).colorScheme;
    return _bar(
      color: colors.errorContainer,
      onColor: colors.onErrorContainer,
      icon: Icons.hearing_disabled,
      title: 'Not listening to ${listener.name}',
      content: Text(reason),
      action: IconButton(
        onPressed: listener.stop,
        tooltip: 'Close',
        icon: const Icon(Icons.close),
      ),
    );
  }
}

/// How loud it is, and what's wrong with it
class _Level extends StatelessWidget {
  const _Level({required this.heard});

  final Heard? heard;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final level = heard?.level;
    final isTooLoud = level?.isTooLoud ?? false;
    final (icon, text) = switch (heard) {
      null => (Icons.hourglass_empty, 'Waiting for audio…'),
      Heard(level: AudioLevel(isTooLoud: true)) => (
        Icons.warning,
        'Too loud, lower the gain',
      ),
      Heard(level: AudioLevel(isSilent: true)) => (
        Icons.mic_off,
        'Silent, is the microphone muted?',
      ),
      Heard(isLosingAudio: true) => (
        Icons.signal_wifi_bad,
        'Some audio was lost',
      ),
      _ => (Icons.graphic_eq, 'Good'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        const SizedBox.shrink(),
        LinearProgressIndicator(
          value: level == null
              ? 0
              : 1 - level.decibels / LevelMeter.minDecibels,
          minHeight: 12,
          borderRadius: BorderRadius.circular(6),
          color: isTooLoud ? colors.error : colors.primary,
          backgroundColor: colors.surface,
          semanticsLabel: 'Level',
        ),
        Row(
          spacing: 4,
          children: [
            Icon(icon, size: 16, color: isTooLoud ? colors.error : null),
            Expanded(
              child: Text(
                text,
                style: isTooLoud
                    ? TextStyle(
                        color: colors.error,
                        fontWeight: FontWeight.bold,
                      )
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
