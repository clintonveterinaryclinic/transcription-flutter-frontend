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

/// All answers as plain text for the medical notes, with a question on every line.
/// Questions that follow an answer are indented.
String toNotes(List<AnsweredQuestion> questions) => questions
    .map((question) {
      final indent = '  ' * question.depth;
      final text = question.text.trim();
      final separator = RegExp(r'[?:.!]$').hasMatch(text) ? '' : ':';
      final answer = question.answer;
      final words = question.hasAnswer()
          ? textOf(answer)?.trim() ?? notMentioned
          : notAnswered;
      final isUnsure = question.hasAnswer() && lowConfidenceOf(answer) != null;
      return '$indent$text$separator '
          '${words.replaceAll('\n', '\n$indent  ')}'
          '${isUnsure ? ' (unsure)' : ''}';
    })
    .join('\n');
