import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/analysis/v1/types.pb.dart';
import '../../generated/cvc/transcription/transcription/v1/types.pb.dart';
import '../../session.dart';
import '../../util/format_date.dart';
import '../analysis/analyses.dart';
import '../analysis/analysis_page.dart';
import '../analysis/tree_menu.dart';
import '../chat/chat_page.dart';
import '../chat/chats.dart';

/// What the AI can do with a transcription that is stopped, and what it did earlier
class TranscriptionActions extends StatefulWidget {
  const TranscriptionActions({
    super.key,
    required this.chats,
    required this.analyses,
    required this.transcription,
  });

  final Chats chats;
  final Analyses analyses;
  final Transcription transcription;

  @override
  State<TranscriptionActions> createState() => _TranscriptionActionsState();
}

class _TranscriptionActionsState extends State<TranscriptionActions> {
  /// Newest first
  List<Analysis> _earlier = const [];

  /// Why the earlier ones aren't there
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<Analysis>? earlier;
    String? error;
    try {
      earlier = await widget.analyses.list(widget.transcription.uuid);
    } on RequestException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setState(() {
      _earlier = earlier ?? _earlier;
      _error = error;
    });
  }

  Future<void> _analyze() async {
    final analysis = await TreeMenu(
      analyses: widget.analyses,
      transcriptionUuid: widget.transcription.uuid,
    ).show(context);
    if (analysis != null && mounted) await _open(analysis);
  }

  Future<void> _open(Analysis analysis) async {
    await showAnalysis(
      context,
      widget.analyses,
      analysis,
      roomName: widget.transcription.roomName,
    );
    // It may be a new one, or done now
    if (mounted) await _load();
  }

  Widget _earlierMenu() {
    final colors = Theme.of(context).colorScheme;
    return PopupMenuButton<Analysis>(
      tooltip: 'Open an earlier analysis',
      onSelected: _open,
      itemBuilder: (context) => [
        for (final analysis in _earlier)
          PopupMenuItem(
            value: analysis,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(analysis.treeName),
              subtitle: Text(
                [
                  '@${analysis.username}',
                  formatDate(context, analysis.created),
                  if (analysis.state == AnalysisState.RUNNING) 'Answering…',
                  if (analysis.state == AnalysisState.FAILED) 'Didn\'t work',
                ].join(' · '),
              ),
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Icon(Icons.history, size: 18, color: colors.primary),
            Text(
              'Earlier analyses',
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: colors.primary),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      FilledButton.icon(
        onPressed: _analyze,
        icon: const Icon(Icons.auto_awesome),
        label: const Text('Analyze'),
      ),
      FilledButton.tonalIcon(
        onPressed: () =>
            showNewChat(context, widget.chats, widget.transcription),
        icon: const Icon(Icons.chat_outlined),
        label: const Text('Ask AI'),
      ),
      if (_earlier.isNotEmpty) _earlierMenu(),
      if (_error case final error?) ...[
        Text(error),
        TextButton(onPressed: _load, child: const Text('Try again')),
      ],
    ],
  );
}
