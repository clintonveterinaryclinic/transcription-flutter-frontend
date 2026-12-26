import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/transcription/v1/types.pb.dart';
import '../../session.dart';
import 'recorder.dart';
import 'recording_status.dart';
import 'transcription_page.dart';

/// Every transcription, newest first. Also of rooms that were deleted.
class TranscriptionsFragment extends StatefulWidget {
  const TranscriptionsFragment({
    super.key,
    required this.recorder,
    required this.isOpen,
  });

  final Recorder recorder;

  /// If it's the one they see. Gets the transcriptions again every time it's opened.
  final bool isOpen;

  @override
  State<TranscriptionsFragment> createState() => _TranscriptionsFragmentState();
}

class _TranscriptionsFragmentState extends State<TranscriptionsFragment> {
  /// Null until the server sends them
  List<Transcription>? _all;
  bool _hasMore = false;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.isOpen) _load();
  }

  @override
  void didUpdateWidget(TranscriptionsFragment oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) _load();
  }

  /// Gets the newest ones, or the ones that come after the last one we have
  Future<void> _load({bool more = false}) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final page = await widget.recorder.list(
        before: more ? _all!.last.uuid : null,
      );
      if (!mounted) return;
      setState(() {
        _all = [if (more) ..._all!, ...page.transcriptions];
        _hasMore = page.hasMore;
      });
    } on RequestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _open(Transcription transcription) async {
    await showTranscription(context, widget.recorder, transcription);
    // It may have been stopped in the meantime
    if (mounted && widget.isOpen) await _load();
  }

  Widget _tile(Transcription transcription) {
    final state = switch (transcription.state) {
      RecordingState.RECORDING => 'Recording now',
      RecordingState.PAUSED => 'Paused',
      _ => formatTime(lengthOf(transcription, DateTime.now())),
    };
    return ListTile(
      key: ValueKey(transcription.uuid),
      leading: const Icon(Icons.edit_note),
      title: Text(transcription.roomName),
      subtitle: Text('${formatStarted(context, transcription)} · $state'),
      onTap: () => _open(transcription),
    );
  }

  /// What is below the last one
  Widget _end() {
    if (_error case final error?) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Text(error, textAlign: TextAlign.center),
            TextButton(
              onPressed: () => _load(more: _hasMore),
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    }
    if (!_hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: TextButton(
          onPressed: _isLoading ? null : () => _load(more: true),
          child: const Text('Show older ones'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) {
      return Center(
        child: _isLoading ? const CircularProgressIndicator() : _end(),
      );
    }
    if (all.isEmpty && _error == null) {
      return const Center(child: Text('There are no transcriptions yet'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: all.length + 1,
        itemBuilder: (context, index) =>
            index < all.length ? _tile(all[index]) : _end(),
      ),
    );
  }
}
