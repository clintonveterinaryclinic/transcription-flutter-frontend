import 'package:material_ui/material_ui.dart';

import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import 'microphone_admin.dart';
import 'microphone_listener.dart';
import 'settings_panel.dart';

/// A microphone, with a button to listen to it, and its settings
class MicrophoneTile extends StatefulWidget {
  const MicrophoneTile({
    super.key,
    required this.admin,
    required this.listener,
    required this.server,
    required this.microphone,
  });

  final MicrophoneAdmin admin;
  final MicrophoneListener listener;
  final MicrophoneServer server;
  final Microphone microphone;

  @override
  State<MicrophoneTile> createState() => _MicrophoneTileState();
}

class _MicrophoneTileState extends State<MicrophoneTile> {
  /// Narrower than this, a long name doesn't fit next to the buttons
  static const _minWidthForButtons = 450.0;

  bool _showSettings = false;

  MicrophoneId get _id =>
      (server: widget.server.uuid, microphone: widget.microphone.uuid);

  void _listen() {
    // To hear what they do
    setState(() => _showSettings = true);
    widget.listener.start(_id, widget.microphone.name);
  }

  Widget _buttons({required bool isListening}) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 8,
    children: [
      IconButton(
        onPressed: () => setState(() => _showSettings = !_showSettings),
        isSelected: _showSettings,
        tooltip: _showSettings ? 'Hide settings' : 'Show settings',
        icon: const Icon(Icons.tune),
      ),
      if (isListening)
        FilledButton(onPressed: widget.listener.stop, child: const Text('Stop'))
      else
        FilledButton.tonal(
          onPressed: widget.server.online ? _listen : null,
          child: const Text('Listen'),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _tile(isNarrow: constraints.maxWidth < _minWidthForButtons),
  );

  Widget _tile({required bool isNarrow}) {
    final isListening = widget.listener.current == _id;
    final buttons = _buttons(isListening: isListening);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          selected: isListening,
          leading: Icon(isListening ? Icons.hearing : Icons.mic_none),
          title: Text(widget.microphone.name),
          // Two of the same microphone have the same name
          subtitle: Text(widget.microphone.port),
          trailing: isNarrow ? null : buttons,
        ),
        if (isNarrow)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 24, 12),
            child: Align(alignment: Alignment.centerRight, child: buttons),
          ),
        if (_showSettings)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: widget.microphone.hasSettings()
                ? SettingsPanel(
                    settings: widget.microphone.settings,
                    isEnabled: widget.server.online,
                    admin: widget.admin,
                    id: _id,
                  )
                : const Text('This microphone server doesn\'t have settings'),
          ),
      ],
    );
  }
}
