import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/tree/v1/types.pb.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart' show Field;
import '../../session.dart';
import '../../util/problems.dart';
import '../admin/confirm.dart';
import 'editable_tree.dart';
import 'grouped_trees.dart';
import 'option_dialog.dart';
import 'question_dialog.dart';
import 'tree_lines.dart';
import 'tree_row_tile.dart';
import 'trees.dart';

Route<void> _route(Trees trees, Tree tree) => MaterialPageRoute(
  settings: const RouteSettings(name: Trees.routeName),
  builder: (context) => TreePage(trees: trees, tree: tree),
);

/// Opens a question tree, until they go back
Future<void> showTree(BuildContext context, Trees trees, Tree tree) =>
    Navigator.of(context).push(_route(trees, tree));

/// The name, description and questions of a tree. The owner can change them, and nothing
/// is sent until they save it. Everyone else can only read it, and doctors can copy it.
class TreePage extends StatefulWidget {
  const TreePage({super.key, required this.trees, required this.tree});

  final Trees trees;

  /// Doesn't need its questions, this gets them
  final Tree tree;

  @override
  State<TreePage> createState() => _TreePageState();
}

class _TreePageState extends State<TreePage> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _scroll = ScrollController();

  /// Doesn't change while it's open, so they never lose what they typed. The server
  /// says no if they aren't allowed to anymore.
  late final bool _isReadOnly = !widget.trees.canEdit(widget.tree);

  /// As it is on the server. Null until the server sends it.
  Tree? _saved;
  List<QuestionNode> _questions = [];

  String? _loadError;

  /// While it's being saved or copied
  bool _isBusy = false;

  /// While it's becoming a favorite, or not anymore
  bool _isStarring = false;

  // Why saving or copying didn't work
  Map<Field, String> _fieldErrors = const {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _show(Tree tree) {
    _saved = tree;
    _name.text = tree.name;
    _description.text = tree.description;
    _questions = tree.questions.map(QuestionNode.fromProto).toList();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final tree = await widget.trees.get(widget.tree.uuid);
      if (mounted) setState(() => _show(tree));
    } on RequestException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  /// What is different from the server. Null is the same.
  ({String? name, String? description, List<Question>? questions})
  get _changes {
    final saved = _saved!;
    final name = _name.text.trim();
    final description = _description.text.trim();
    final questions = [for (final node in _questions) node.toProto()];
    return (
      name: name == saved.name ? null : name,
      description: description == saved.description ? null : description,
      questions: listEquals(questions, saved.questions) ? null : questions,
    );
  }

  bool get _hasChanges =>
      !_isReadOnly &&
      _saved != null &&
      _changes != (name: null, description: null, questions: null);

  Future<void> _do(Future<void> Function() request) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _fieldErrors = const {};
      _error = null;
    });
    try {
      await request();
    } on RequestException catch (e) {
      if (e.problems.isEmpty) {
        _error = e.message;
      } else {
        // The ones about the questions don't have an input
        final split = splitProblems(e.problems, {
          if (!_isReadOnly) ...[Field.NAME, Field.DESCRIPTION],
        });
        _fieldErrors = split.fieldErrors;
        _error = split.general;
      }
      // To the inputs with the errors
      if (_fieldErrors.isNotEmpty && _scroll.hasClients) _scroll.jumpTo(0);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _save() => _do(() async {
    final changes = _changes;
    final tree = await widget.trees.edit(
      widget.tree.uuid,
      name: changes.name,
      description: changes.description,
      questions: changes.questions,
    );
    if (!mounted) return;
    _show(tree);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Saved')));
  });

  /// Sent right away. Leaves what they typed as it is.
  Future<void> _setFavorite(bool isFavorite) async {
    setState(() {
      _isStarring = true;
      _error = null;
    });
    try {
      await widget.trees.setFavorite(widget.tree.uuid, isFavorite);
      _saved = _saved!.deepCopy()..isFavorite = isFavorite;
    } on RequestException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _isStarring = false);
    }
  }

  /// Goes on with the copy instead of this one
  Future<void> _copy() => _do(() async {
    final copy = await widget.trees.copy(widget.tree.uuid);
    // They may have opened or closed something in the meantime
    if (!mounted || !ModalRoute.of(context)!.isCurrent) return;
    await Navigator.of(context).pushReplacement(_route(widget.trees, copy));
  });

  Future<void> _leave() async {
    final isSure = await confirm(
      context,
      title: 'Leave without saving?',
      message: 'What you changed will be lost.',
      action: 'Leave',
    );
    if (isSure && mounted) Navigator.of(context).pop();
  }

  /// Also for the questions that follow an option
  Future<void> _addQuestion(List<QuestionNode> siblings, String title) async {
    final added = await QuestionDialog(title: title).show(context);
    if (added != null && mounted) setState(() => siblings.add(added));
  }

  Future<void> _edit(TreeRow row) async {
    switch (row.node) {
      case NotMentionedNode():
        break;
      case final OptionNode option:
        final text = await OptionDialog(value: option.text).show(context);
        if (text != null && mounted) setState(() => option.text = text);
      case final QuestionNode question:
        final edited = await QuestionDialog(
          title: 'Edit question',
          question: question,
        ).show(context);
        if (edited == null || !mounted) return;
        setState(() => row.siblings[row.siblings.indexOf(question)] = edited);
    }
  }

  Future<void> _remove(TreeRow row) async {
    if (row.node.children.isNotEmpty) {
      final isSure = await confirm(
        context,
        title: 'Remove "${row.node.text}"?',
        message: 'Everything below it is removed too.',
        action: 'Remove',
      );
      if (!isSure || !mounted) return;
    }
    setState(() => row.siblings.remove(row.node));
  }

  Widget _input(
    TextEditingController controller,
    Field field,
    String label, {
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: TextField(
      controller: controller,
      enabled: !_isBusy,
      minLines: 1,
      maxLines: maxLines,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        errorText: _fieldErrors[field],
        errorMaxLines: 3,
      ),
      // Also for the save button
      onChanged: (_) =>
          setState(() => _fieldErrors = {..._fieldErrors}..remove(field)),
    ),
  );

  /// Whose it is and why they can't change it, with a button to copy it
  Widget _readOnlyHeader(TextStyle? muted) {
    final trees = widget.trees;
    final tree = _saved!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          if (tree.description.isNotEmpty) Text(tree.description),
          Text(
            trees.isMine(tree)
                ? 'Only doctors and admins can change question trees'
                : 'This is a tree of @${tree.ownerUsername}, so you can only '
                      'read it',
            style: muted,
          ),
          if (trees.canMake)
            FilledButton.tonalIcon(
              onPressed: _isBusy ? null : _copy,
              icon: const Icon(Icons.copy),
              label: const Text('Copy to my library'),
            ),
        ],
      ),
    );
  }

  List<Widget> _header() {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return [
      if (_isReadOnly)
        _readOnlyHeader(muted)
      else ...[
        _input(_name, Field.NAME, 'Name'),
        _input(
          _description,
          Field.DESCRIPTION,
          'Description (optional)',
          maxLines: 4,
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text('Questions', style: theme.textTheme.titleMedium),
            if (!_isReadOnly)
              Text(
                'Click a question to change it. Press + on an answer to add a '
                'question that is only asked then. For answers that aren\'t in the '
                'list, add an option like "Something else".',
                style: muted,
              )
            else if (_questions.isEmpty)
              Text('There are none yet', style: muted),
          ],
        ),
      ),
    ];
  }

  Widget _row(TreeRow row, double indent) => TreeRowTile(
    row,
    key: ObjectKey(row.node),
    indent: indent,
    isReadOnly: _isReadOnly,
    isEnabled: !_isBusy,
    onEdit: () => _edit(row),
    onAdd: switch (row.node) {
      final AnswerNode answer => () => _addQuestion(
        answer.children,
        answer is NotMentionedNode
            ? 'If it\'s not mentioned'
            : 'If it\'s "${answer.text}"',
      ),
      QuestionNode() => null,
    },
    onMove: (index) => setState(() {
      row.siblings.remove(row.node);
      row.siblings.insert(index, row.node);
    }),
    onRemove: () => _remove(row),
  );

  Widget _tree() => LayoutBuilder(
    builder: (context, constraints) {
      final header = _header();
      final rows = toRows(_questions, isReadOnly: _isReadOnly);
      final deepest = rows.fold(1, (depth, row) => max(depth, row.depth));
      final indent = TreeLines.indentFor(constraints.maxWidth, deepest);
      return ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: header.length + rows.length + (_isReadOnly ? 0 : 1),
        itemBuilder: (context, index) {
          if (index < header.length) return header[index];
          final row = index - header.length;
          if (row < rows.length) return _row(rows[row], indent);
          return Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton.icon(
              onPressed: _isBusy
                  ? null
                  : () => _addQuestion(_questions, 'Add question'),
              icon: const Icon(Icons.add),
              label: const Text('Add question'),
            ),
          );
        },
      );
    },
  );

  Widget _body() {
    if (_saved != null) return _tree();
    return Center(
      child: switch (_loadError) {
        null => const CircularProgressIndicator(),
        final error => Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Text(error, textAlign: TextAlign.center),
            TextButton(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasChanges = _hasChanges;
    return PopScope(
      canPop: !hasChanges,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_saved?.name ?? widget.tree.name),
          actions: [
            if (!_isReadOnly) ...[
              if (_saved case final saved?)
                FavoriteButton(
                  saved,
                  onChanged: _isBusy || _isStarring ? null : _setFavorite,
                ),
              Padding(
                padding: const EdgeInsets.only(left: 4, right: 12),
                child: FilledButton(
                  onPressed: hasChanges && !_isBusy && !_isStarring
                      ? _save
                      : null,
                  child: Text(_isBusy ? 'Saving…' : 'Save'),
                ),
              ),
            ],
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                // Not in the list, so it's always visible
                if (_error case final error?)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                Expanded(child: _body()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
