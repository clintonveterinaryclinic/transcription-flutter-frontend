import 'dart:convert';
import 'dart:math';

import '../../generated/cvc/transcription/analysis/v1/types.pb.dart';

const notMentioned = 'Not mentioned';
const notAnswered = 'Not answered';

/// What the AI picked or wrote. Null if it wasn't mentioned.
String? textOf(Answer answer) => switch (answer.whichResult()) {
  Answer_Result.option => answer.option,
  Answer_Result.text => answer.text,
  Answer_Result.notSet => null,
};

/// How sure the AI is in percent, but only if that's low
int? lowConfidenceOf(Answer answer) =>
    answer.hasConfidence() && answer.confidence < 0.6
    // Never rounded up to one that isn't low
    ? min((answer.confidence * 100).round(), 59)
    : null;

/// The question as it's copied, before an answer on the same line
String _label(AnsweredQuestion question) {
  final text = question.text.trim();
  return RegExp(r'[?:.!]$').hasMatch(text) ? text : '$text:';
}

/// The answer as it's copied, also if there is none
String _words(AnsweredQuestion question) {
  if (!question.hasAnswer()) return notAnswered;
  final answer = question.answer;
  final isUnsure = lowConfidenceOf(answer) != null;
  return '${textOf(answer)?.trim() ?? notMentioned}'
      '${isUnsure ? ' (unsure)' : ''}';
}

/// All answers as plain text for the medical notes, with a question on every line.
/// Questions that follow an answer are indented.
String toNotes(List<AnsweredQuestion> questions) => questions
    .map((question) {
      final indent = '  ' * question.depth;
      return '$indent${_label(question)} '
          '${_words(question).replaceAll('\n', '\n$indent  ')}';
    })
    .join('\n');

/// All answers as an HTML table for the medical notes, with two questions and their
/// answers on every row. Questions that follow an answer are in the cell of that answer.
String toHtmlTable(List<AnsweredQuestion> questions) {
  // Editors often ignore other ways to indent
  String lines(String text, {int indent = 0}) =>
      const HtmlEscape(HtmlEscapeMode.element)
          .convert(text)
          .replaceAll('\n', '<br>${'&nbsp;' * indent}');

  final pairs = <(String, List<String>)>[];
  for (final question in questions) {
    if (question.depth == 0 || pairs.isEmpty) {
      pairs.add((lines(question.text.trim()), [lines(_words(question))]));
    } else {
      final indent = 2 * (question.depth - 1);
      pairs.last.$2.add(
        '${'&nbsp;' * indent}'
        '${lines('${_label(question)} ${_words(question)}', indent: indent + 2)}',
      );
    }
  }

  String cell(String html) => '<td valign="top">$html</td>';
  final cells = [
    for (final (question, answers) in pairs) ...[
      cell(question),
      cell(answers.join('<br>')),
    ],
    // Every row needs the same number of cells
    if (pairs.length.isOdd) ...[cell(''), cell('')],
  ];
  final rows = [
    for (var i = 0; i < cells.length; i += 4)
      '<tr>${cells.sublist(i, i + 4).join()}</tr>',
  ];
  return '<table border="1" cellspacing="0" cellpadding="4" '
      'style="border-collapse:collapse">${rows.join()}</table>';
}
