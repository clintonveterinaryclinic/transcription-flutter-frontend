import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/analysis/v1/types.pb.dart';
import '../../session.dart';
import '../../util/format_date.dart';
import '../../util/rich_clipboard.dart';
import '../admin/confirm.dart';
import '../trees/tree_lines.dart';
import 'analyses.dart';
import 'answers.dart';
import 'correct_dialog.dart';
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

  /// While it asks the server to go on, or to do it again
  bool _isStarting = false;

  /// Why that didn't work
  String? _error;

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  bool get _isRunning => _live.analysis.state == AnalysisState.RUNNING;

  Future<void> _start(Future<Analysis> Function(String uuid) request) async {
    setState(() {
      _isStarting = true;
      _error = null;
    });
    try {
      await _live.change(() => request(widget.analysis.uuid));
    } on RequestException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  Future<void> _analyzeAgain() async {
    final confirmed = await confirm(
      context,
      title: 'Analyze again?',
      message:
          'The AI answers the questions again, and its old answers are thrown '
          'out. Corrected answers stay, and so do the ones above them.',
      action: 'Analyze again',
    );
    if (confirmed && mounted) await _start(widget.analyses.again);
  }

  void _correct(AnsweredQuestion question) => CorrectDialog(
    analyses: widget.analyses,
    live: _live,
    question: question,
  ).show(context);

  Future<void> _copy() async {
    final questions = _live.analysis.questions;
    var message = 'Answers copied';
    try {
      await copyRich(text: toNotes(questions), html: toHtmlTable(questions));
    } on PlatformException {
      message = 'Unable to copy the answers. Try again.';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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
              ? 'Answering the questions… You can copy the answers when '
                    'all of them are there.'
              : '$problem Trying again…',
          style: TextStyle(
            color: hasFailed || problem != null
                ? colors.error
                : colors.onSurfaceVariant,
          ),
        ),
        if (hasFailed)
          TextButton(
            onPressed: _isStarting ? null : () => _start(widget.analyses.retry),
            child: const Text('Try again'),
          ),
      ],
    );
  }

  Widget _header() {
    final analysis = _live.analysis;
    final colors = Theme.of(context).colorScheme;
    final muted = TextStyle(color: colors.onSurfaceVariant);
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
            'The AI can be wrong. Check its answers with the transcription.'
            '${widget.analyses.canCorrect ? ' Click one to correct it.' : ''}',
            style: muted,
          ),
          ?_status(),
          if (_error case final error?)
            Text(error, style: TextStyle(color: colors.error)),
          if (analysis.questions.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  // Not while there are answers missing
                  onPressed: _isRunning ? null : _copy,
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy answers'),
                ),
                if (widget.analyses.canCorrect &&
                    analysis.state == AnalysisState.DONE)
                  TextButton.icon(
                    onPressed: _isStarting ? null : _analyzeAgain,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Analyze again'),
                  ),
              ],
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
            // Also without a mouse. If they can correct it, a click does that, and it
            // says how sure the AI is there too.
            triggerMode: widget.analyses.canCorrect
                ? TooltipTriggerMode.manual
                : TooltipTriggerMode.tap,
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
        if (question.answer.hasCorrectedBy())
          Text(
            'Corrected by @${question.answer.correctedBy}',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  Widget _question(AnsweredQuestion question, double indent) {
    final theme = Theme.of(context);
    final canCorrect = widget.analyses.canCorrect;
    final row = Padding(
      padding: EdgeInsets.fromLTRB(16 + question.depth * indent, 8, 16, 8),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(question.text, style: theme.textTheme.titleSmall),
                _answer(question),
              ],
            ),
          ),
          if (canCorrect)
            Icon(
              Icons.edit,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
              semanticLabel: 'Correct the answer',
            ),
        ],
      ),
    );
    return TreeLines(
      depth: question.depth,
      indent: indent,
      child: canCorrect
          ? InkWell(onTap: () => _correct(question), child: row)
          : row,
    );
  }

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
    listenable: Listenable.merge([_live, widget.analyses.permissions]),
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
