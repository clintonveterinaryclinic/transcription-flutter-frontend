import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/tree/v1/types.pb.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart' show Field;
import '../../session.dart';
import '../../util/format_date.dart';
import '../../util/request_dialog.dart';
import '../admin/confirm.dart';
import '../live_list.dart';
import 'grouped_trees.dart';
import 'tree_page.dart';
import 'trees.dart';

/// Opens the question trees, until they go back
Future<void> showTrees(BuildContext context, Trees trees) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: Trees.routeName),
        builder: (context) => TreesPage(trees: trees),
      ),
    );

/// The question trees of everyone, with their favorites and their own first. Doctors and
/// higher can add and copy them, and delete their own or make them a favorite.
class TreesPage extends StatefulWidget {
  const TreesPage({super.key, required this.trees});

  final Trees trees;

  @override
  State<TreesPage> createState() => _TreesPageState();
}

class _TreesPageState extends State<TreesPage> {
  late final _trees = LiveList(widget.trees.watch);

  String _search = '';

  // UUIDs of the ones that are being copied or deleted
  final _busy = <String>{};

  @override
  void dispose() {
    _trees.dispose();
    super.dispose();
  }

  // The list isn't changed here, the server sends it again

  Future<void> _add() async {
    Tree? added;
    await RequestDialog(
      title: 'Add question tree',
      action: 'Add',
      message: 'You can add the questions after this.',
      sendUnedited: true,
      inputs: const [
        RequestInput(Field.NAME, 'Name'),
        RequestInput.text(Field.DESCRIPTION, 'Description (optional)'),
      ],
      submit: (edited) async => added = await widget.trees.add(
        name: edited[Field.NAME] ?? '',
        description: edited[Field.DESCRIPTION],
      ),
    ).show(context);
    if (added case final tree? when mounted) {
      await showTree(context, widget.trees, tree);
    }
  }

  /// Completes with null if it didn't work, then they know why
  Future<T?> _do<T>(Tree tree, Future<T> Function() request) async {
    setState(() => _busy.add(tree.uuid));
    try {
      return await request();
    } on RequestException catch (e) {
      _showMessage(e.message);
      return null;
    } finally {
      if (mounted) setState(() => _busy.remove(tree.uuid));
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy(Tree tree) async {
    final copy = await _do(tree, () => widget.trees.copy(tree.uuid));
    // They may have opened something else in the meantime
    if (copy == null || !mounted || !ModalRoute.of(context)!.isCurrent) return;
    await showTree(context, widget.trees, copy);
  }

  Future<void> _delete(Tree tree) async {
    final confirmed = await confirm(
      context,
      title: 'Delete ${tree.name}?',
      message: 'This can\'t be undone. Copies of it stay.',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await _do(tree, () async {
      await widget.trees.delete(tree.uuid);
      _showMessage('${tree.name} was deleted');
    });
  }

  Widget _tile(Tree tree) {
    final trees = widget.trees;
    final isBusy = _busy.contains(tree.uuid);
    return TreeTile(
      tree,
      key: ValueKey(tree.uuid),
      isMine: trees.isMine(tree),
      details: [
        TreeTile.countQuestions(tree),
        'Changed ${formatDate(context, tree.updated)}',
      ],
      trailing: trees.canMake
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (trees.canEdit(tree))
                  FavoriteButton(
                    tree,
                    onChanged: isBusy
                        ? null
                        : (isFavorite) => _do(
                            tree,
                            () => trees.setFavorite(tree.uuid, isFavorite),
                          ),
                  ),
                PopupMenuButton<Future<void> Function(Tree)>(
                  enabled: !isBusy,
                  tooltip: 'Copy or delete ${tree.name}',
                  onSelected: (action) => action(tree),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: _copy,
                      child: const Text('Copy to my library'),
                    ),
                    if (trees.canEdit(tree))
                      PopupMenuItem(
                        value: _delete,
                        child: const Text('Delete'),
                      ),
                  ],
                ),
              ],
            )
          : null,
      onTap: () => showTree(context, trees, tree),
    );
  }

  Widget _list(List<Tree> all) {
    if (all.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'There are no question trees yet. They have the questions about an '
            'exam.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final found = all.where((tree) => matchesSearch(tree, _search)).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: TreeSearchField(
            onChanged: (text) => setState(() => _search = text),
          ),
        ),
        Expanded(
          child: found.isEmpty
              ? const Center(child: Text(noTreeFound))
              : GroupedTrees(
                  trees: widget.trees,
                  all: found,
                  tile: _tile,
                  // So the last one can be scrolled above the button
                  padding: const EdgeInsets.only(bottom: 88),
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_trees, widget.trees.permissions]),
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Question trees')),
      floatingActionButton: widget.trees.canMake
          ? FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('Add tree'),
            )
          : null,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              if (_trees.isDisconnected)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('Unable to reach the server. Trying again…'),
                ),
              Expanded(
                child: switch (_trees.all) {
                  null when _trees.isDisconnected => const SizedBox.shrink(),
                  null => const Center(child: CircularProgressIndicator()),
                  final all => _list(all),
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
