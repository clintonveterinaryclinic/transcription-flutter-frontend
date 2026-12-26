import 'package:material_ui/material_ui.dart';

import '../api_keys/api_keys.dart';
import '../api_keys/create_dialog.dart';
import '../api_keys/manage.dart';

/// Your own API keys. Everyone can create, pause, resume and delete them here.
class MyApiKeys extends StatefulWidget {
  const MyApiKeys({
    super.key,
    required this.requests,
    this.isDisconnectedShown = false,
    this.now = DateTime.now,
  });

  final ApiKeys requests;

  /// If the page already says that the server can't be reached
  final bool isDisconnectedShown;

  /// The time. Tests use a fake one.
  final DateTime Function() now;

  @override
  State<MyApiKeys> createState() => _MyApiKeysState();
}

class _MyApiKeysState extends State<MyApiKeys> with ManagesApiKeys {
  @override
  ApiKeys get requests => widget.requests;

  @override
  DateTime Function() get now => widget.now;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: keys,
    builder: (context, _) {
      final all = keys.all;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text(
            'API keys',
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (keys.isDisconnected && !widget.isDisconnectedShown)
            Text(
              'Unable to reach the server. Trying again…',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
              textAlign: TextAlign.center,
            ),
          if (all == null) ...[
            if (!keys.isDisconnected)
              const Center(child: CircularProgressIndicator()),
          ] else if (all.isEmpty)
            const Text(
              'With an API key, a device like a button in an exam room can make '
              'requests as you, without logging in.',
              textAlign: TextAlign.center,
            )
          else
            Card.outlined(
              margin: EdgeInsets.zero,
              child: Column(children: [for (final key in all) buildTile(key)]),
            ),
          OutlinedButton.icon(
            onPressed: all == null
                ? null
                : () => showCreateApiKeyDialog(
                    context,
                    requests: requests,
                    now: now,
                  ),
            icon: const Icon(Icons.add),
            label: const Text('Create API key'),
          ),
          if (all != null && all.isNotEmpty) buildAllButtons(all),
        ],
      );
    },
  );
}
