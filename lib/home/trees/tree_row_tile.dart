import 'package:material_ui/material_ui.dart';

import 'editable_tree.dart';
import 'tree_lines.dart';

enum _Action {
  up('Move up'),
  down('Move down'),
  remove('Remove');

  const _Action(this.label);

  final String label;
}

/// A question or an option, with the buttons to change it. There are no buttons if they
/// can only read it.
class TreeRowTile extends StatelessWidget {
  const TreeRowTile(
    this.row, {
    super.key,
    required this.indent,
    required this.isReadOnly,
    required this.isEnabled,
    required this.onEdit,
    required this.onAdd,
    required this.onMove,
    required this.onRemove,
  });

  final TreeRow row;

  /// How far each level is to the right
  final double indent;

  final bool isReadOnly;

  /// If the buttons work right now
  final bool isEnabled;

  final VoidCallback onEdit;

  /// Adds a question that follows it. Null for a question, only answers have those.
  final VoidCallback? onAdd;

  /// Goes to this index of its siblings
  final void Function(int index) onMove;

  final VoidCallback onRemove;

  Widget _text(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final node = row.node;
    final isQuestion = node is QuestionNode;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Row(
        children: [
          Icon(
            switch (node) {
              QuestionNode() => Icons.help_outline,
              OptionNode() => Icons.radio_button_unchecked,
              NotMentionedNode() => Icons.block,
            },
            size: isQuestion ? 20 : 16,
            color: isQuestion ? theme.colorScheme.primary : muted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  node.text,
                  style: isQuestion
                      ? theme.textTheme.titleSmall
                      : theme.textTheme.bodyMedium?.copyWith(
                          color: node is NotMentionedNode ? muted : null,
                        ),
                ),
                if (isQuestion && (node.children.isEmpty || node.isYesNo))
                  Text(
                    node.isYesNo ? 'Yes or no' : 'Answered in words',
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final index = row.siblings.indexOf(row.node);
    return TreeLines(
      depth: row.depth,
      indent: indent,
      child: Padding(
        padding: EdgeInsets.only(
          left: 12 + row.depth * indent,
          right: isReadOnly ? 12 : 0,
        ),
        child: isReadOnly
            ? _text(context)
            : Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: isEnabled && !row.isFixed ? onEdit : null,
                      child: _text(context),
                    ),
                  ),
                  if (onAdd != null)
                    IconButton(
                      onPressed: isEnabled ? onAdd : null,
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Add a follow-up question',
                      icon: const Icon(Icons.add),
                    ),
                  if (row.isFixed)
                    // So the buttons are below each other
                    const SizedBox(width: 40)
                  else
                    PopupMenuButton<_Action>(
                      enabled: isEnabled,
                      tooltip: 'Move or remove',
                      onSelected: (action) => switch (action) {
                        _Action.up => onMove(index - 1),
                        _Action.down => onMove(index + 1),
                        _Action.remove => onRemove(),
                      },
                      itemBuilder: (_) => [
                        for (final action in _Action.values)
                          PopupMenuItem(
                            value: action,
                            enabled: switch (action) {
                              _Action.up => index > 0,
                              _Action.down => index < row.siblings.length - 1,
                              _Action.remove => true,
                            },
                            child: Text(action.label),
                          ),
                      ],
                    ),
                ],
              ),
      ),
    );
  }
}
