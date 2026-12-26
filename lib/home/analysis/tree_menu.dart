import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/analysis/v1/types.pb.dart';
import '../../generated/cvc/transcription/tree/v1/types.pb.dart';
import '../../session.dart';
import '../live_list.dart';
import '../trees/grouped_trees.dart';
import 'analyses.dart';

/// A menu to pick the question tree that is answered from a transcription. Starts it, and
/// stays open if that doesn't work.
class TreeMenu extends StatefulWidget {
  const TreeMenu({
    super.key,
    required this.analyses,
    required this.transcriptionUuid,
  });

  final Analyses analyses;
  final String transcriptionUuid;

  /// Completes with the analysis that was started, or null if it was canceled
  Future<Analysis?> show(BuildContext context) =>
      showDialog(context: context, builder: (_) => this);

  @override
  State<TreeMenu> createState() => _TreeMenuState();
}

class _TreeMenuState extends State<TreeMenu> {
  late final _trees = LiveList(widget.analyses.trees.watch);

  String _search = '';

  /// UUID of the one that was picked, while it's being started
  String? _starting;

  /// Why starting didn't work
  String? _error;

  @override
  void dispose() {
    _trees.dispose();
    super.dispose();
  }

  Future<void> _start(Tree tree) async {
    setState(() {
      _starting = tree.uuid;
      _error = null;
    });
    try {
      final analysis = await widget.analyses.start(
        widget.transcriptionUuid,
        tree.uuid,
      );
      // Not if it's already closing, that would close the page behind it
      if (mounted && ModalRoute.of(context)!.isCurrent) {
        Navigator.of(context).pop(analysis);
      }
    } on RequestException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _starting = null);
    }
  }

  Widget _tile(Tree tree) {
    final hasQuestions = tree.questionCount > 0;
    return TreeTile(
      tree,
      key: ValueKey(tree.uuid),
      isMine: widget.analyses.trees.isMine(tree),
      details: [
        hasQuestions
            ? TreeTile.countQuestions(tree)
            : 'Can\'t be used, it has no questions yet',
      ],
      trailing: _starting == tree.uuid
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: hasQuestions && _starting == null ? () => _start(tree) : null,
    );
  }

  Widget _list() {
    final all = _trees.all;
    if (all == null) {
      // The message about the connection is enough
      return _trees.isDisconnected
          ? const SizedBox.shrink()
          : const Center(child: CircularProgressIndicator());
    }
    final found = all.where((tree) => matchesSearch(tree, _search)).toList();
    if (found.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            all.isEmpty
                ? 'There are no question trees yet. Doctors can add them in '
                      'their profile.'
                : noTreeFound,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return GroupedTrees(trees: widget.analyses.trees, all: found, tile: _tile);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Pick a question tree'),
    contentPadding: const EdgeInsets.only(top: 16),
    content: SizedBox(
      width: 480,
      height: max(MediaQuery.heightOf(context) * 0.6, 320),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: TreeSearchField(
              onChanged: (text) => setState(() => _search = text),
            ),
          ),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(
            // The colors of the tiles would be drawn outside of the list without it
            child: Material(
              type: MaterialType.transparency,
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  _trees,
                  widget.analyses.trees.permissions,
                ]),
                builder: (context, _) => Column(
                  children: [
                    if (_trees.isDisconnected)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          'Unable to reach the server. Trying again…',
                        ),
                      ),
                    Expanded(child: _list()),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
    ],
  );
}
