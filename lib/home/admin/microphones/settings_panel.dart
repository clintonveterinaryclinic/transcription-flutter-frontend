import 'package:material_ui/material_ui.dart';

import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import '../../../generated/cvc/transcription/util/problem.pb.dart';
import 'microphone_admin.dart';
import 'settings_editor.dart';

/// Sliders for the settings of a microphone. They are changed right away, so you
/// can hear what they do.
class SettingsPanel extends StatefulWidget {
  const SettingsPanel({
    super.key,
    required this.settings,
    required this.isEnabled,
    required this.admin,
    required this.id,
  });

  /// The last ones that the server sent
  final MicrophoneSettings settings;
  final bool isEnabled;
  final MicrophoneAdmin admin;
  final MicrophoneId id;

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  late final _editor = SettingsEditor(widget.settings, _save);

  @override
  void didUpdateWidget(SettingsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // It's also built again for other reasons, like when listening starts
    if (widget.settings != oldWidget.settings) _editor.follow(widget.settings);
  }

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  Future<MicrophoneSettings> _save(Map<Field, double> changed) =>
      widget.admin.updateSettings(
        widget.id,
        gainDb: changed[Field.GAIN_DB],
        highPassHz: changed[Field.HIGH_PASS_HZ]?.round(),
        lowPassHz: changed[Field.LOW_PASS_HZ]?.round(),
      );

  Widget _error(String error) =>
      Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error));

  /// [step] is how much it changes at once
  Widget _slider(
    Field field, {
    required double min,
    required double max,
    required double step,
    required String Function(double value) label,
  }) => Slider(
    key: ValueKey(field),
    value: _editor.value(field).clamp(min, max),
    min: min,
    max: max,
    divisions: ((max - min) / step).round(),
    semanticFormatterCallback: label,
    onChangeStart: (_) => _editor.startDragging(field),
    onChanged: widget.isEnabled
        ? (value) => _editor.change(field, value)
        : null,
    onChangeEnd: (_) => _editor.stopDragging(),
  );

  Widget _setting(
    Field field, {
    required String name,
    required String explanation,
    required String value,
    Widget? toggle,
    Widget? slider,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: Theme.of(context).textTheme.titleSmall),
                Text(explanation, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Text(value),
          ?toggle,
        ],
      ),
      ?slider,
      if (_editor.fieldErrors[field] case final error?) _error(error),
    ],
  );

  Widget _filter(
    Field field, {
    required String name,
    required String explanation,
    required double min,
    required double max,
    required double step,
  }) {
    final value = _editor.value(field);
    String label(double value) => '${value.round()} Hz';
    return _setting(
      field,
      name: name,
      explanation: explanation,
      value: value == 0 ? 'Off' : label(value),
      toggle: Switch(
        key: ValueKey((field, 'switch')),
        value: value != 0,
        onChanged: widget.isEnabled
            ? (on) => _editor.turn(field, on: on)
            : null,
      ),
      slider: value == 0
          ? null
          : _slider(field, min: min, max: max, step: step, label: label),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _editor,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _setting(
            Field.GAIN_DB,
            name: 'Gain',
            explanation: 'How much louder or quieter it is',
            value: _gainLabel(_editor.value(Field.GAIN_DB)),
            slider: _slider(
              Field.GAIN_DB,
              min: -20,
              max: 40,
              step: 0.5,
              label: _gainLabel,
            ),
          ),
          _filter(
            Field.HIGH_PASS_HZ,
            name: 'High pass',
            explanation: 'Removes low sounds, like rumble',
            min: 20,
            max: 500,
            step: 10,
          ),
          _filter(
            Field.LOW_PASS_HZ,
            name: 'Low pass',
            explanation: 'Removes high sounds, like hiss',
            min: 3000,
            max: 7500,
            step: 100,
          ),
          if (_editor.error case final error?) _error(error),
        ],
      ),
    );
  }
}

String _gainLabel(double gain) =>
    '${gain > 0 ? '+' : ''}${gain.toStringAsFixed(1)} dB';
