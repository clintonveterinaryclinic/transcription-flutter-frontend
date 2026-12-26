import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/analysis/v1/types.pb.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../session.dart';
import '../../util/problems.dart';
import 'analyses.dart';
import 'answers.dart';
import 'live_analysis.dart';

/// Changes the answer to a question of an analysis. Stays open if it doesn't work, and
/// keeps what was picked or typed when the analysis changes in the meantime.
class CorrectDialog extends StatefulWidget {
  const CorrectDialog({
    super.key,
    required this.analyses,
    required this.live,
    required this.question,
  });

  final Analyses analyses;
  final LiveAnalysis live;

  /// As it was when this was opened
  final AnsweredQuestion question;

  Future<void> show(BuildContext context) => showDialog(
    context: context,
    // Clicking next to it by accident would lose what they typed
    barrierDismissible: false,
    builder: (_) => this,
  );

  @override
  State<CorrectDialog> createState() => _CorrectDialogState();
}

class _CorrectDialogState extends State<CorrectDialog> {
  /// Instead of the index of an option
  static const _notMentioned = -1;

  late AnsweredQuestion _question = widget.question;

  /// If someone corrected a question above it, it may not be asked anymore
  bool _applies = true;

  /// The index of an option, or [_notMentioned]. Null until they pick something, so it
  /// shows the answer as it is now.
  int? _picked;

  late final _text = TextEditingController(text: _question.answer.text);

  bool _saving = false;

  /// What the server said about the answer
  String? _answerError;

  /// Why it didn't work, if it isn't about the answer
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.live.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.live.removeListener(_onChanged);
    _text.dispose();
    super.dispose();
  }

  bool get _isOpen => _question.options.isEmpty;

  void _onChanged() => setState(() {
    final now = widget.live.analysis.questions
        .where((question) => question.index == _question.index)
        .firstOrNull;
    _applies = now != null;
    if (now == null) return;
    // Only if they didn't type anything yet
    if (_text.text == _question.answer.text) _text.text = now.answer.text;
    _question = now;
  });

  /// What the answer is now, the same way as [_picked]. Null if there isn't one, or if
  /// it's in words.
  int? get _current {
    if (!_question.hasAnswer()) return null;
    return switch (_question.answer.whichResult()) {
      Answer_Result.option => _question.options.indexOf(
        _question.answer.option,
      ),
      Answer_Result.text => null,
      Answer_Result.notSet => _notMentioned,
    };
  }

  int? get _selected => _picked ?? _current;

  bool get _isNotMentioned => _isOpen
      // Typing something is also picking
      ? _selected == _notMentioned && (_picked != null || _text.text.isEmpty)
      : _selected == _notMentioned;

  bool get _isComplete =>
      _isNotMentioned ||
      (_isOpen ? _text.text.trim().isNotEmpty : _selected != null);

  bool get _isSame => _isOpen && !_isNotMentioned
      ? _question.answer.hasText() &&
            _text.text.trim() == _question.answer.text.trim()
      : _selected == _current;

  /// The answers that only make sense with the old one
  Iterable<Answer> get _below => widget.live.analysis.questions
      .skipWhile((question) => question.index != _question.index)
      .skip(1)
      .takeWhile((question) => question.depth > _question.depth)
      .where((question) => question.hasAnswer())
      .map((question) => question.answer);

  void _pick(int? picked) => setState(() {
    _picked = picked;
    _answerError = null;
  });

  void _close() {
    // Not if it's already closing, that would close the page behind it
    if (mounted && ModalRoute.of(context)!.isCurrent) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _save() async {
    if (_saving || !_applies || !_isComplete) return;
    // Otherwise it's still useful, because they agree with the AI
    if (_isSame && _question.answer.hasCorrectedBy()) return _close();
    setState(() {
      _saving = true;
      _answerError = _error = null;
    });
    try {
      await widget.live.change(
        () => widget.analyses.correct(
          widget.live.analysis.uuid,
          _question.index,
          option: _isOpen || _isNotMentioned ? null : _selected,
          text: _isOpen && !_isNotMentioned ? _text.text.trim() : null,
        ),
      );
      _close();
    } on RequestException catch (e) {
      if (e.problems.isEmpty) {
        _error = e.message;
      } else {
        final field = _isOpen ? Field.TEXT : Field.ANSWER;
        final split = splitProblems(e.problems, {field});
        _answerError = split.fieldErrors[field];
        _error = split.general;
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _options() => CallbackShortcuts(
    // It would only pick the one that is picked already. Not when it's still held
    // from opening this.
    bindings: {
      const SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
          _save,
    },
    child: RadioGroup<int>(
      groupValue: _selected,
      onChanged: _pick,
      child: Column(
        children: [
          for (final (index, option) in [
            ..._question.options.indexed,
            (_notMentioned, notMentioned),
          ])
            RadioListTile(
              value: index,
              autofocus: index == (_selected ?? 0),
              contentPadding: EdgeInsets.zero,
              title: Text(option),
            ),
        ],
      ),
    ),
  );

  List<Widget> _input() => [
    TextField(
      controller: _text,
      autofocus: true,
      minLines: 1,
      maxLines: 6,
      // So Enter saves it
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (_) => _pick(null),
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(
        labelText: 'Answer',
        border: const OutlineInputBorder(),
        errorText: _answerError,
        errorMaxLines: 3,
      ),
    ),
    CheckboxListTile(
      value: _isNotMentioned,
      onChanged: (isPicked) => _pick(isPicked! ? _notMentioned : null),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      title: const Text(notMentioned),
    ),
  ];

  /// What the answer is now, and who it's from
  String _now() {
    if (!_question.hasAnswer()) return 'There is no answer yet.';
    final answer = _question.answer;
    final text = textOf(answer) ?? notMentioned;
    if (answer.hasCorrectedBy()) {
      return 'Now: $text, corrected by @${answer.correctedBy}';
    }
    final confidence = lowConfidenceOf(answer);
    return confidence == null
        ? 'Now: $text'
        : 'Now: $text. The AI is only $confidence% sure. If it\'s right, save it '
              'without changing it.';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final below = _isSame ? const <Answer>[] : _below;
    return AlertDialog(
      title: Text(_question.text),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text(_now(), style: TextStyle(color: colors.onSurfaceVariant)),
            if (_isOpen) ..._input() else _options(),
            if (_answerError case final error? when !_isOpen)
              Text(error, style: TextStyle(color: colors.error)),
            if (below.isNotEmpty)
              Text(
                'The answers to the questions that follow it are thrown out'
                '${below.any((answer) => answer.hasCorrectedBy()) ? ', also '
                          'the corrected ones' : ''}.',
                style: TextStyle(color: colors.error),
              ),
            if (!_applies)
              Text(
                'This question doesn\'t apply anymore, because an answer above it '
                'was changed.',
                style: TextStyle(color: colors.error),
              ),
            if (_error case final error?)
              Text(
                error,
                style: TextStyle(color: colors.error),
                textAlign: TextAlign.center,
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _close, child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving || !_applies || !_isComplete ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}
