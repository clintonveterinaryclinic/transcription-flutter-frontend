import '../generated/cvc/transcription/util/problem.pb.dart';

/// Splits the problems of a request into errors for the inputs on the screen,
/// and a general message for the rest.
///
/// [inputs] are the fields that have an input. A problem that is about another
/// field, or about none, goes in the general message so it's never lost. That
/// includes fields that were added to the server after this app was built.
({Map<Field, String> fieldErrors, String? general}) splitProblems(
  Iterable<Problem> problems,
  Set<Field> inputs,
) {
  final fieldErrors = <Field, String>{};
  // A set, because a problem about two fields is sent once for each
  final general = <String>{};
  for (final problem in problems) {
    // NO_FIELD if it isn't set
    final field = problem.field_3;
    if (inputs.contains(field)) {
      fieldErrors.update(
        field,
        (other) => '$other\n${problem.message}',
        ifAbsent: () => problem.message,
      );
    } else {
      general.add(problem.message);
    }
  }
  return (
    fieldErrors: fieldErrors,
    general: general.isEmpty ? null : general.join('\n'),
  );
}
