import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'editable_tree.dart';

enum _Type {
  options('Set Options'),
  yesNo('Yes/No'),
  freeText('Free Text');

  const _Type(this.label);

  factory _Type.of(QuestionNode question) => switch (question) {
    QuestionNode(isYesNo: true) => yesNo,
    QuestionNode(children: []) => freeText,
    _ => options,
  };

  final String label;
}

/// An input for an option
class _OptionInput {
  _OptionInput([this.original])
    : text = TextEditingController(text: original?.text);

  /// The option it was before. Null if it's new.
  final OptionNode? original;

  final TextEditingController text;
  final focus = FocusNode();

  void dispose() {
    text.dispose();
    focus.dispose();
  }
}

/// Asks for a question and how it's answered. Nothing is sent, that happens when they
/// save the tree.
class QuestionDialog extends StatefulWidget {
  const QuestionDialog({super.key, required this.title, this.question});

  final String title;

  /// The one to change. Null for a new one.
  final QuestionNode? question;

  /// Completes with the new question, or null if it was canceled. Doesn't change
  /// [question]. Answers that are still there keep the questions that follow them.
  Future<QuestionNode?> show(BuildContext context) => showDialog(
    context: context,
    // Clicking next to it by accident would lose what they typed
    barrierDismissible: false,
    builder: (_) => this,
  );

  @override
  State<QuestionDialog> createState() => _QuestionDialogState();
}

class _QuestionDialogState extends State<QuestionDialog>
    with SingleTickerProviderStateMixin {
  late final _text = TextEditingController(text: widget.question?.text);
  late final _tabs = TabController(
    length: _Type.values.length,
    initialIndex: switch (widget.question) {
      null => _Type.options,
      final question => _Type.of(question),
    }.index,
    vsync: this,
  );

  /// Stay here while another tab is open, so going back doesn't lose them
  final List<_OptionInput> _options = [];

  /// A question with fewer is not a choice
  static const _minOptions = 2;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() => setState(() {}));
    if (_type == _Type.options) {
      _options.addAll([
        for (final option in widget.question?.children ?? const <OptionNode>[])
          _OptionInput(option),
      ]);
    }
    while (_options.length < _minOptions) {
      _options.add(_OptionInput());
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _tabs.dispose();
    for (final option in _options) {
      option.dispose();
    }
    super.dispose();
  }

  _Type get _type => _Type.values[_tabs.index];

  /// With what they picked and typed. Empty options are left out.
  QuestionNode get _question => QuestionNode(_text.text.trim(), _children, [
    if (_type != _Type.freeText) ...?widget.question?.notMentioned.children,
  ]);

  List<OptionNode> get _children => switch (_type) {
    _Type.options => [
      for (final option in _options)
        if (option.text.text.trim() case final text when text.isNotEmpty)
          OptionNode(text, option.original?.children ?? []),
    ],
    _Type.yesNo => switch (widget.question) {
      final question? when question.isYesNo => question.children,
      _ => QuestionNode.makeYesNo(),
    },
    _Type.freeText => [],
  };

  /// If an option before this one is the same
  bool _isDuplicate(int index) {
    String key(_OptionInput option) => option.text.text.trim().toLowerCase();
    final own = key(_options[index]);
    return own.isNotEmpty && _options.take(index).map(key).contains(own);
  }

  bool get _isComplete {
    final question = _question;
    if (question.text.isEmpty) return false;
    return _type != _Type.options ||
        question.children.length >= _minOptions &&
            !Iterable<int>.generate(_options.length).any(_isDuplicate);
  }

  /// The options that would be gone, and the questions that follow them too
  List<String> get _lost {
    final kept = {for (final option in _children) option.children};
    return [
      for (final option in widget.question?.children ?? const <OptionNode>[])
        if (option.children.isNotEmpty && !kept.contains(option.children))
          '"${option.text}"',
      if (widget.question?.notMentioned case final notMentioned?
          when _type == _Type.freeText && notMentioned.children.isNotEmpty)
        '"${notMentioned.text}"',
    ];
  }

  void _finish() {
    if (_isComplete) Navigator.of(context).pop(_question);
  }

  void _add() => setState(() {
    final added = _OptionInput();
    _options.add(added);
    added.focus.requestFocus();
  });

  void _remove(_OptionInput option) {
    setState(() => _options.remove(option));
    // It's still on the screen until the next frame
    WidgetsBinding.instance.addPostFrameCallback((_) => option.dispose());
  }

  /// Goes to the option after this one, so they can keep typing
  void _next(int index) {
    if (index + 1 < _options.length) {
      _options[index + 1].focus.requestFocus();
    } else if (_options[index].text.text.trim().isNotEmpty) {
      _add();
    }
  }

  Widget _optionInput(int index) {
    final option = _options[index];
    return Row(
      key: ObjectKey(option),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: option.text,
            focusNode: option.focus,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            // Also scrolls to the button below the last one
            scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 88),
            decoration: InputDecoration(
              hintText: 'Option ${index + 1}',
              isDense: true,
              border: const OutlineInputBorder(),
              errorText: _isDuplicate(index) ? 'Already in the list' : null,
            ),
            onChanged: (_) => setState(() {}),
            onEditingComplete: () => _next(index),
          ),
        ),
        IconButton(
          onPressed: _options.length > _minOptions
              ? () => _remove(option)
              : null,
          tooltip: _options.length > _minOptions
              ? 'Delete option'
              : 'It needs at least $_minOptions options',
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    );
  }

  Widget _answers(TextStyle? muted) => switch (_type) {
    _Type.options => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        for (final index in Iterable<int>.generate(_options.length))
          _optionInput(index),
        TextButton.icon(
          onPressed: _add,
          icon: const Icon(Icons.add),
          label: const Text('Add option'),
        ),
      ],
    ),
    _Type.yesNo => Text(
      'The answer is yes, no, or not mentioned.',
      style: muted,
    ),
    _Type.freeText => Text('The answer is in words or numbers.', style: muted),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lost = _lost;
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      // Less than usual, for the tabs on a small phone
      insetPadding: const EdgeInsets.all(16),
      // Many options scroll instead of filling the window. A low window needs more of its
      // height, or there is no room for them.
      constraints: BoxConstraints(
        minWidth: 280,
        maxHeight: max(MediaQuery.heightOf(context) * 0.75, 400),
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            // Leaves room for the label on the border of the input
            const SizedBox.shrink(),
            TextField(
              controller: _text,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Question',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
              onEditingComplete: () => _type == _Type.options
                  ? _options.first.focus.requestFocus()
                  : _finish(),
            ),
            TabBar(
              controller: _tabs,
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              tabs: [
                for (final type in _Type.values)
                  Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(type.label),
                    ),
                  ),
              ],
            ),
            _answers(
              theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (lost.isNotEmpty)
              Text(
                'This also removes the questions that follow '
                '${lost.join(' and ')}.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isComplete ? _finish : null,
          child: const Text('OK'),
        ),
      ],
    );
  }
}
