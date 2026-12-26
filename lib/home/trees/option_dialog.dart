import 'package:material_ui/material_ui.dart';

/// Changes the text of an option. Nothing is sent, that happens when they save the tree.
class OptionDialog extends StatefulWidget {
  const OptionDialog({super.key, required this.value});

  final String value;

  /// Completes with the new text, or null if it was canceled
  Future<String?> show(BuildContext context) => showDialog(
    context: context,
    // Clicking next to it by accident would lose what they typed
    barrierDismissible: false,
    builder: (_) => this,
  );

  @override
  State<OptionDialog> createState() => _OptionDialogState();
}

class _OptionDialogState extends State<OptionDialog> {
  late final _text = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _finish() {
    final text = _text.text.trim();
    if (text.isNotEmpty) Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit option'),
    scrollable: true,
    content: SizedBox(
      width: 400,
      child: Padding(
        // Room for the label on the border
        padding: const EdgeInsets.only(top: 8),
        child: TextField(
          controller: _text,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Option',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _finish(),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _text.text.trim().isEmpty ? null : _finish,
        child: const Text('OK'),
      ),
    ],
  );
}
