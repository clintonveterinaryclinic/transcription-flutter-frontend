import 'package:material_ui/material_ui.dart';

import '../../../generated/cvc/transcription/apikey/v1/types.pb.dart';
import '../../api_keys/api_keys.dart';
import '../../api_keys/manage.dart';

/// The API keys of every user. Admins can pause, resume and delete them here, but only
/// create their own ones in their profile.
class ApiKeysSection extends StatefulWidget {
  const ApiKeysSection({
    super.key,
    required this.requests,
    this.now = DateTime.now,
  });

  final ApiKeys requests;

  /// The time. Tests use a fake one.
  final DateTime Function() now;

  @override
  State<ApiKeysSection> createState() => _ApiKeysSectionState();
}

class _ApiKeysSectionState extends State<ApiKeysSection> with ManagesApiKeys {
  @override
  ApiKeys get requests => widget.requests;

  @override
  DateTime Function() get now => widget.now;

  Widget _list(List<ApiKey> all) {
    if (all.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Nobody has an API key yet. Everyone can create some in their profile, for '
            'devices that make requests without logging in.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    // The server sorts them by owner
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: all.length + 1,
      itemBuilder: (context, index) => index == 0
          ? Padding(
              padding: const EdgeInsets.all(8),
              child: buildAllButtons(all),
            )
          : buildTile(all[index - 1]),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: keys,
    builder: (context, _) {
      final all = keys.all;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              if (keys.isDisconnected)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Text(
                    'Unable to reach the server. Trying again…',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              Expanded(
                child: all != null
                    ? _list(all)
                    : keys.isDisconnected
                    ? const SizedBox.shrink()
                    : const Center(child: CircularProgressIndicator()),
              ),
            ],
          ),
        ),
      );
    },
  );
}
