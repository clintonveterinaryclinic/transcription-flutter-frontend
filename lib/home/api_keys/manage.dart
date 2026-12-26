import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/apikey/v1/types.pb.dart';
import '../../session.dart';
import '../../util/format_date.dart';
import '../admin/confirm.dart';
import '../live_list.dart';
import 'api_keys.dart';

/// The server refuses it from then on, but keeps it in the list
bool isExpired(ApiKey key, DateTime now) =>
    key.hasExpiration() &&
    now.millisecondsSinceEpoch >= key.expiration.toInt() * 1000;

/// What a list of API keys can do. The one in the profile and the one of the admins only
/// look different.
mixin ManagesApiKeys<W extends StatefulWidget> on State<W> {
  ApiKeys get requests;

  /// The time. Tests use a fake one.
  DateTime Function() get now;

  late final keys = LiveList(requests.watch);

  // UUIDs of the ones that are being changed or deleted
  final _busy = <String>{};

  // If all of them are being paused or deleted
  bool _isBusyWithAll = false;

  Timer? _timer;

  // How many can still expire
  int _expiring = 0;

  @override
  void initState() {
    super.initState();
    keys.addListener(_followTime);
  }

  @override
  void dispose() {
    _timer?.cancel();
    keys.dispose();
    super.dispose();
  }

  /// Nothing has to change on the server when one expires, so this shows it
  void _followTime() {
    final expiring = (keys.all ?? const <ApiKey>[])
        .where((key) => key.hasExpiration() && !isExpired(key, now()))
        .length;
    if (expiring != _expiring) setState(() => _expiring = expiring);
    if (expiring == 0) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => _followTime(),
      );
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // The list isn't changed here, the server sends it again

  Future<void> _request(Future<void> Function() call, String message) async {
    try {
      await call();
      _showMessage(message);
    } on RequestException catch (e) {
      _showMessage(e.message);
    }
  }

  Future<void> _requestOne(
    ApiKey key,
    Future<void> Function(String uuid) call,
    String message,
  ) async {
    setState(() => _busy.add(key.uuid));
    await _request(() => call(key.uuid), message);
    if (mounted) setState(() => _busy.remove(key.uuid));
  }

  Future<void> _requestAll(Future<void> Function() call, String message) async {
    setState(() => _isBusyWithAll = true);
    await _request(call, message);
    if (mounted) setState(() => _isBusyWithAll = false);
  }

  Future<void> _delete(ApiKey key) async {
    final confirmed = await confirm(
      context,
      title: 'Delete this API key?',
      message:
          '${key.name}${requests.isForEveryone ? ' of @${key.ownerUsername}' : ''}. '
          'Devices that use it stop working right away. This can\'t be undone.',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await _requestOne(key, requests.delete, 'The API key was deleted');
  }

  Future<void> _pauseAll() async {
    final confirmed = await confirm(
      context,
      title: requests.isForEveryone
          ? 'Pause the API keys of every user?'
          : 'Pause all of your API keys?',
      message:
          '${requests.isForEveryone ? 'This also pauses your own. ' : ''}'
          'Devices that use them stop working right away. To let them work again, '
          'every key has to be resumed.',
      action: 'Pause all',
    );
    if (!confirmed || !mounted) return;
    await _requestAll(
      requests.pauseAll,
      requests.isForEveryone
          ? 'The API keys of every user are paused'
          : 'All of your API keys are paused',
    );
  }

  Future<void> _deleteAll() async {
    final confirmed = await confirm(
      context,
      title: requests.isForEveryone
          ? 'Delete the API keys of every user?'
          : 'Delete all of your API keys?',
      message:
          '${requests.isForEveryone ? 'This also deletes your own. ' : ''}'
          'Devices that use them stop working right away. This can\'t be undone.',
      action: 'Delete all',
    );
    if (!confirmed || !mounted) return;
    await _requestAll(
      requests.deleteAll,
      requests.isForEveryone
          ? 'The API keys of every user were deleted'
          : 'All of your API keys were deleted',
    );
  }

  /// The buttons for all of them. Only show them if there are any.
  Widget buildAllButtons(List<ApiKey> all) {
    // Also expired ones, in case the clock of this device is wrong
    final canPause = all.any((key) => key.state != ApiKeyState.PAUSED);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _isBusyWithAll || !canPause ? null : _pauseAll,
          icon: const Icon(Icons.pause),
          label: Text(
            requests.isForEveryone ? 'Pause keys of every user' : 'Pause all',
          ),
        ),
        OutlinedButton.icon(
          onPressed: _isBusyWithAll ? null : _deleteAll,
          icon: const Icon(Icons.delete_outline),
          label: Text(
            requests.isForEveryone ? 'Delete keys of every user' : 'Delete all',
          ),
        ),
      ],
    );
  }

  Widget buildTile(ApiKey key) {
    final expired = isExpired(key, now());
    final isPaused = key.state == ApiKeyState.PAUSED;
    final isBusy = _isBusyWithAll || _busy.contains(key.uuid);
    final expiration = formatDate(context, key.expiration);
    return ListTile(
      key: ValueKey(key.uuid),
      leading: Icon(expired || isPaused ? Icons.key_off : Icons.key),
      title: Text(key.name),
      subtitle: Text(
        [
          if (requests.isForEveryone) '@${key.ownerUsername}',
          if (key.description.isNotEmpty) key.description,
          if (expired)
            'Expired $expiration'
          else ...[
            switch (key.state) {
              ApiKeyState.ACTIVE => 'Active',
              ApiKeyState.PAUSED => 'Paused',
              _ => 'Unknown',
            },
            key.hasExpiration() ? 'Expires $expiration' : 'Never expires',
          ],
          'Created ${formatDate(context, key.created)}',
        ].join('\n'),
      ),
      isThreeLine: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // It doesn't do anything for an expired one
          if (!expired)
            isPaused
                ? IconButton(
                    onPressed: isBusy
                        ? null
                        : () => _requestOne(
                            key,
                            requests.resume,
                            'The API key is active',
                          ),
                    tooltip: 'Resume',
                    icon: const Icon(Icons.play_arrow),
                  )
                : IconButton(
                    onPressed: isBusy
                        ? null
                        : () => _requestOne(
                            key,
                            requests.pause,
                            'The API key is paused',
                          ),
                    tooltip: 'Pause',
                    icon: const Icon(Icons.pause),
                  ),
          IconButton(
            onPressed: isBusy ? null : () => _delete(key),
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }
}
