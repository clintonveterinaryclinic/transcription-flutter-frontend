import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/analysis/v1/types.pb.dart';
import '../../session.dart';
import '../../util/format_date.dart';
import '../trees/tree_lines.dart';
import 'analyses.dart';
import 'answers.dart';
import 'live_analysis.dart';

/// Opens an analysis, until they go back. [roomName] is the one of its transcription.
Future<void> showAnalysis(
  BuildContext context,
  Analyses analyses,
  Analysis analysis, {
  required String roomName,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => AnalysisPage(
      analyses: analyses,
      analysis: analysis,
      roomName: roomName,
    ),
  ),
);

/// The questions of a tree with the answers of the AI, as they come in
class AnalysisPage extends StatefulWidget {
  const AnalysisPage({
    super.key,
    required this.analyses,
    required this.analysis,
    required this.roomName,
  });

  final Analyses analyses;

  /// Doesn't need its questions, this gets them
  final Analysis analysis;

  final String roomName;

  @override
  State<AnalysisPage> createState() => _AnalysisPageState();
}

class _AnalysisPageState extends State<AnalysisPage> {
  late final _live = LiveAnalysis(widget.analyses, widget.analysis);

  bool _isRetrying = false;

  /// Why trying again didn't work
  String? _error;

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  bool get _isRunning => _live.analysis.state == AnalysisState.RUNNING;

  Future<void> _retry() async {
    setState(() {
      _isRetrying = true;
      _error = null;
    });
    try {
      // The server sends the new state to the live one
      await widget.analyses.retry(widget.analysis.uuid);
    } on RequestException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _isRetrying = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(
      ClipboardData(text: toNotes(_live.analysis.questions)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Answers copied')));
  }

  /// If it's still going on, or why it isn't. Null if it's done.
  Widget? _status() {
    final analysis = _live.analysis;
    final hasFailed = analysis.state == AnalysisState.FAILED;
    if (!_isRunning && !hasFailed) return null;
    final problem = analysis.hasProblem() ? analysis.problem : null;
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (_isRunning)
          const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        Text(
          hasFailed
              ? problem ?? 'The AI gave up.'
              : problem == null
              ? 'Answering the questions…'
              : '$problem Trying again…',
          style: TextStyle(
            color: hasFailed || problem != null
                ? colors.error
                : colors.onSurfaceVariant,
          ),
        ),
        if (hasFailed)
          TextButton(
            onPressed: _isRetrying ? null : _retry,
            child: const Text('Try again'),
          ),
        if (_error case final error?)
          Text(error, style: TextStyle(color: colors.error)),
      ],
    );
  }

  Widget _header() {
    final analysis = _live.analysis;
    final muted = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            '${widget.roomName} · Started by @${analysis.username} · '
            '${formatDate(context, analysis.created)}',
            style: muted,
          ),
          Text(
            'The AI can be wrong. Check its answers with the transcription.',
            style: muted,
          ),
          ?_status(),
          // Not while there are answers missing
          if (!_isRunning && analysis.questions.isNotEmpty)
            FilledButton.tonalIcon(
              onPressed: _copy,
              icon: const Icon(Icons.copy),
              label: const Text('Copy answers'),
            ),
          if (_live.isDisconnected)
            const Text('Unable to reach the server. Trying again…'),
        ],
      ),
    );
  }

  Widget _answer(AnsweredQuestion question) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (!question.hasAnswer()) {
      return Text(_isRunning ? 'Answering…' : notAnswered, style: muted);
    }
    final text = textOf(question.answer);
    final confidence = lowConfidenceOf(question.answer);
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          text ?? notMentioned,
          style: text == null ? muted : theme.textTheme.bodyLarge,
        ),
        if (confidence != null)
          Tooltip(
            message:
                'The AI is only $confidence% sure. Check it with the '
                'transcription.',
            // Also without a mouse
            triggerMode: TooltipTriggerMode.tap,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                Icon(
                  Icons.warning_amber,
                  size: 16,
                  color: theme.colorScheme.error,
                ),
                Text(
                  'Unsure',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _question(AnsweredQuestion question, double indent) => TreeLines(
    depth: question.depth,
    indent: indent,
    child: Padding(
      padding: EdgeInsets.fromLTRB(16 + question.depth * indent, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(question.text, style: Theme.of(context).textTheme.titleSmall),
          _answer(question),
        ],
      ),
    ),
  );

  Widget _questions() {
    if (_live.isGone) {
      return const Center(child: Text('This analysis doesn\'t exist anymore'));
    }
    if (!_live.isLoaded) {
      // The message about the connection is enough
      return _live.isDisconnected
          ? const SizedBox.shrink()
          : const Center(child: CircularProgressIndicator());
    }
    final questions = _live.analysis.questions;
    final deepest = questions.fold(
      1,
      (depth, question) => max(depth, question.depth),
    );
    return SelectionArea(
      child: LayoutBuilder(
        builder: (context, constraints) => ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: questions.length,
          itemBuilder: (context, index) => _question(
            questions[index],
            TreeLines.indentFor(constraints.maxWidth, deepest),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _live,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(_live.analysis.treeName)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_live.isGone) _header(),
              const Divider(height: 1),
              Expanded(child: _questions()),
            ],
          ),
        ),
      ),
    ),
  );
}
