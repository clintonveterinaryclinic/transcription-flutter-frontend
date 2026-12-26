import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/apikey/v1/apikey.pb.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../util/request_dialog.dart';
import 'api_keys.dart';
import 'expiration_input.dart';

/// Creates an API key and then shows it, because that's only possible this once
Future<void> showCreateApiKeyDialog(
  BuildContext context, {
  required ApiKeys requests,
  required DateTime Function() now,
}) async {
  CreatedApiKey? created;
  await RequestDialog(
    title: 'Create API key',
    action: 'Create',
    message: 'A device with this key has the same privileges as you, without logging in.',
    // So the server says that the name is missing
    sendUnedited: true,
    inputs: [
      const RequestInput(Field.NAME, 'Name'),
      const RequestInput.text(Field.DESCRIPTION, 'Description (optional)'),
      CustomInput(
        Field.EXPIRATION,
        'Expires',
        value: defaultExpiration,
        builder: (validator, onChanged) => ExpirationInput(
          label: 'Expires',
          validator: validator,
          now: now,
          onChanged: onChanged,
        ),
      ),
    ],
    submit: (edited) async {
      final (:expiration, :never) = parseExpiration(
        edited[Field.EXPIRATION] ?? defaultExpiration,
        now(),
      );
      created = await requests.create(
        name: edited[Field.NAME] ?? '',
        description: edited[Field.DESCRIPTION],
        expiration: expiration,
        never: never,
      );
    },
  ).show(context);
  final CreatedApiKey(:details, :key) = created ?? CreatedApiKey();
  if (key.isEmpty || !context.mounted) return;
  await showDialog<void>(
    context: context,
    // Clicking next to it by accident would lose the key
    barrierDismissible: false,
    builder: (_) => _NewApiKey(name: details.name, apiKey: key),
  );
}

/// Shows a new API key. It's gone once this is closed.
class _NewApiKey extends StatefulWidget {
  const _NewApiKey({required this.name, required this.apiKey});

  final String name;
  final String apiKey;

  @override
  State<_NewApiKey> createState() => _NewApiKeyState();
}

class _NewApiKeyState extends State<_NewApiKey> {
  bool _isCopied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.apiKey));
    if (mounted) setState(() => _isCopied = true);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Also not with the back button of a phone, only with Close
    canPop: false,
    child: AlertDialog(
      title: Text('API key for ${widget.name}'),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            const Text(
              'Copy it now, it can\'t be shown again. Everyone who has this key can '
              'use it, so keep it secret like a password.',
            ),
            SelectableText(
              widget.apiKey,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            FilledButton.tonalIcon(
              onPressed: _copy,
              icon: Icon(_isCopied ? Icons.check : Icons.copy),
              label: Text(_isCopied ? 'Copied' : 'Copy key'),
            ),
            const Text('The device sends it as x-api-key with every request.'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
