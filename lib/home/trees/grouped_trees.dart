import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/tree/v1/types.pb.dart';
import 'trees.dart';

/// Whether a question tree has this in its name, description, or username
bool matchesSearch(Tree tree, String search) => [
  tree.name,
  tree.description,
  '@${tree.ownerUsername}',
].any((text) => text.toLowerCase().contains(search.trim().toLowerCase()));

/// Where they type what to search for
class TreeSearchField extends StatelessWidget {
  const TreeSearchField({super.key, required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    decoration: const InputDecoration(
      hintText: 'Search',
      prefixIcon: Icon(Icons.search),
      border: OutlineInputBorder(),
    ),
    onChanged: onChanged,
  );
}

/// The message for when a search has no results
const noTreeFound = 'No question tree was found';

/// A list of question trees with a title above each group: their favorites, their other
/// ones, and the ones of others. Groups without any are left out.
class GroupedTrees extends StatelessWidget {
  const GroupedTrees({
    super.key,
    required this.trees,
    required this.all,
    required this.tile,
    this.padding = EdgeInsets.zero,
  });

  final Trees trees;

  /// They keep their order in a group
  final List<Tree> all;

  final Widget Function(Tree tree) tile;
  final EdgeInsets padding;

  String _groupOf(Tree tree) => !trees.isMine(tree)
      ? 'Trees of others'
      : tree.isFavorite
      ? 'Favorites'
      : 'My trees';

  @override
  Widget build(BuildContext context) {
    // The text is a title
    final rows = <Object>[];
    for (final group in ['Favorites', 'My trees', 'Trees of others']) {
      final inGroup = all.where((tree) => _groupOf(tree) == group);
      if (inGroup.isNotEmpty) rows.addAll([group, ...inGroup]);
    }
    return ListView.builder(
      padding: padding,
      itemCount: rows.length,
      itemBuilder: (context, index) => switch (rows[index]) {
        final Tree tree => tile(tree),
        final title => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text('$title', style: Theme.of(context).textTheme.titleSmall),
        ),
      },
    );
  }
}

/// A question tree in a list, with whose it is if it isn't theirs
class TreeTile extends StatelessWidget {
  const TreeTile(
    this.tree, {
    super.key,
    required this.isMine,
    required this.details,
    this.trailing,
    required this.onTap,
  });

  final Tree tree;
  final bool isMine;

  /// Shown after each other, below the description
  final List<String> details;

  final Widget? trailing;

  /// Null if it can't be opened or picked
  final VoidCallback? onTap;

  static String countQuestions(Tree tree) => tree.questionCount == 1
      ? '1 question'
      : '${tree.questionCount} questions';

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.account_tree_outlined),
    title: Text(tree.name),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (tree.description.isNotEmpty)
          Text(tree.description, maxLines: 2, overflow: TextOverflow.ellipsis),
        Text([if (!isMine) '@${tree.ownerUsername}', ...details].join(' · ')),
      ],
    ),
    trailing: trailing,
    enabled: onTap != null,
    onTap: onTap,
  );
}

/// The star to make one of their own trees a favorite, or not anymore
class FavoriteButton extends StatelessWidget {
  const FavoriteButton(this.tree, {super.key, required this.onChanged});

  final Tree tree;

  /// Null if it can't be changed right now
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final isFavorite = tree.isFavorite;
    final onChanged = this.onChanged;
    return IconButton(
      onPressed: onChanged == null ? null : () => onChanged(!isFavorite),
      isSelected: isFavorite,
      tooltip: isFavorite
          ? 'Remove ${tree.name} from favorites'
          : 'Add ${tree.name} to favorites',
      icon: const Icon(Icons.star_border),
      selectedIcon: const Icon(Icons.star),
    );
  }
}
