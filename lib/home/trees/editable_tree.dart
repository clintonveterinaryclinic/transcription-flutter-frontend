import '../../generated/cvc/transcription/tree/v1/types.pb.dart';

/// A question or an answer in a tree that is being edited. They take turns: a question
/// has answers, and an answer has the questions that follow it.
sealed class TreeNode {
  TreeNode(this.text);

  String text;

  /// What is below it, in order
  List<TreeNode> get children;
}

class QuestionNode extends TreeNode {
  QuestionNode(super.text, this.children, [List<QuestionNode>? notMentioned])
    : notMentioned = NotMentionedNode(notMentioned ?? []);

  factory QuestionNode.fromProto(Question question) => QuestionNode(
    question.text,
    question.options.map(OptionNode.fromProto).toList(),
    question.notMentioned.map(QuestionNode.fromProto).toList(),
  );

  /// The options. It's answered in words if there aren't any. Yes or no are normal
  /// options too, so both can have questions that follow them.
  @override
  final List<OptionNode> children;

  /// When the answer wasn't mentioned. Isn't used without options, and can't be added to
  /// for yes or no.
  final NotMentionedNode notMentioned;

  static List<OptionNode> makeYesNo() => [
    OptionNode('Yes', []),
    OptionNode('No', []),
  ];

  bool get isYesNo => isYesNoList(children);

  static bool isYesNoList(List<TreeNode> nodes) => switch (nodes) {
    [OptionNode(text: 'Yes'), OptionNode(text: 'No')] => true,
    _ => false,
  };

  Question toProto() => Question(
    text: text,
    options: children.map((node) => node.toProto()),
    notMentioned: children.isEmpty
        ? null
        : notMentioned.children.map((node) => node.toProto()),
  );
}

/// An answer, with the questions that are only asked if it's this one
sealed class AnswerNode extends TreeNode {
  AnswerNode(super.text, this.children);

  @override
  final List<QuestionNode> children;
}

/// When the answer to a question wasn't mentioned. Always there, and can't be changed.
class NotMentionedNode extends AnswerNode {
  NotMentionedNode(List<QuestionNode> children)
    : super('Not mentioned', children);
}

class OptionNode extends AnswerNode {
  OptionNode(super.text, super.children);

  factory OptionNode.fromProto(Option option) => OptionNode(
    option.text,
    option.questions.map(QuestionNode.fromProto).toList(),
  );

  Option toProto() =>
      Option(text: text, questions: children.map((node) => node.toProto()));
}

/// A line of the tree on the screen
class TreeRow {
  const TreeRow(this.node, this.siblings, this.depth);

  final TreeNode node;

  /// The list that [node] is in
  final List<TreeNode> siblings;

  /// How many questions and options it's below
  final int depth;

  /// If it can't be changed or moved: the yes and no of a question, and not
  /// mentioned. Only the type of the question can.
  bool get isFixed =>
      node is NotMentionedNode || QuestionNode.isYesNoList(siblings);
}

/// Everything in [nodes] and below it, from top to bottom. Not mentioned is left out
/// if nothing follows it, and it's for yes or no or they can only read it.
List<TreeRow> toRows(
  List<TreeNode> nodes, {
  required bool isReadOnly,
  int depth = 0,
}) {
  List<TreeRow> below(List<TreeNode> nodes) =>
      toRows(nodes, isReadOnly: isReadOnly, depth: depth + 1);
  return [
    for (final node in nodes) ...[
      TreeRow(node, nodes, depth),
      ...below(node.children),
      if (node
          case QuestionNode(
            children: [_, ...],
            :final notMentioned,
            :final isYesNo,
          )
          when !isReadOnly && !isYesNo || notMentioned.children.isNotEmpty)
        ...below([notMentioned]),
    ],
  ];
}
