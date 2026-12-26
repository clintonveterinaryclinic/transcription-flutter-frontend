import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/analysis/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/analysis/analysis_page.dart';
import 'package:frontend/home/analysis/answers.dart';
import 'package:frontend/session.dart';

import 'fake_analyses.dart';

AnsweredQuestion heart(Answer? answer) => AnsweredQuestion(
  index: 0,
  text: 'Heartbeat?',
  options: ['Fast', 'Slow'],
  answer: answer,
);

AnsweredQuestion rate(Answer? answer) =>
    AnsweredQuestion(index: 1, text: 'Rate', depth: 1, answer: answer);

AnsweredQuestion teeth(Answer? answer) => AnsweredQuestion(
  index: 4,
  text: 'Teeth?',
  options: ['Clean', 'Dirty'],
  answer: answer,
);

final fast = heart(Answer(option: 'Fast', confidence: 0.45));
final rate120 = rate(Answer(text: '120'));
final clean = teeth(Answer(option: 'Clean', confidence: 0.9));

void main() {
  late FakeAnalyses analyses;
  setUp(() => analyses = FakeAnalyses());

  Future<void> receive(WidgetTester tester, Analysis analysis) async {
    analyses.watches.last.add(analysis);
    // Not pumpAndSettle, the indicator never settles while it's running
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> open(WidgetTester tester, [Analysis? analysis]) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AnalysisPage(
          analyses: analyses,
          analysis: makeAnalysis(),
          roomName: 'Exam 1',
        ),
      ),
    );
    await receive(
      tester,
      analysis ?? makeAnalysis(questions: [fast, rate120, clean]),
    );
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  final dialog = find.byType(AlertDialog);
  Finder inDialog(Finder finder) =>
      find.descendant(of: dialog, matching: finder);
  List<(String, String)> sent() => [
    for (final request in analyses.requests)
      if (request.$1 != 'watch') request,
  ];
  bool canSave(WidgetTester tester) =>
      tester.widget<FilledButton>(inDialog(find.byType(FilledButton))).enabled;

  testWidgets('only doctors and up can correct', (tester) async {
    analyses.trees.isDoctor.value = false;
    await open(tester);
    expect(find.byIcon(Icons.edit), findsNothing);
    expect(find.text('Analyze again'), findsNothing);
    expect(find.textContaining('to correct it'), findsNothing);
    await tap(tester, 'Heartbeat?');
    expect(dialog, findsNothing);

    analyses.trees.isDoctor.value = true;
    await tester.pump();
    expect(find.byIcon(Icons.edit), findsNWidgets(3));
    expect(find.text('Analyze again'), findsOneWidget);
    expect(find.textContaining('to correct it'), findsOneWidget);
    // Also on the answer itself
    await tap(tester, 'Fast');
    expect(dialog, findsOneWidget);
  });

  testWidgets('picks another option, and shows it right away', (tester) async {
    await open(tester);
    await tap(tester, 'Heartbeat?');
    expect(inDialog(find.textContaining('only 45% sure')), findsOneWidget);
    expect(find.textContaining('thrown out'), findsNothing);
    await tap(tester, 'Slow');
    expect(find.textContaining('are thrown out.'), findsOneWidget);
    await tap(tester, 'Fast');
    expect(find.textContaining('thrown out'), findsNothing);
    await tap(tester, 'Slow');
    analyses.changed = makeAnalysis(
      state: AnalysisState.RUNNING,
      questions: [
        heart(Answer(option: 'Slow', correctedBy: 'trinity')),
        clean,
      ],
    );
    await tap(tester, 'Save');
    expect(dialog, findsNothing);
    expect(sent(), [('correct a 0', '1 null')]);
    // The server didn't send it yet
    expect(find.text('Slow'), findsOneWidget);
    expect(find.text('Corrected by @trinity'), findsOneWidget);
    expect(find.text('Unsure'), findsNothing);
    expect(find.text('Rate'), findsNothing);
    expect(find.textContaining('when all of them are there'), findsOneWidget);
    expect(find.text('Analyze again'), findsNothing);
    final copy = find.widgetWithText(FilledButton, 'Copy answers');
    expect(tester.widget<FilledButton>(copy).enabled, isFalse);
  });

  testWidgets('says that corrected answers are thrown out too', (tester) async {
    await open(
      tester,
      makeAnalysis(
        questions: [
          fast,
          rate(Answer(text: '120', correctedBy: 'trinity')),
          clean,
        ],
      ),
    );
    await tap(tester, 'Heartbeat?');
    await tap(tester, 'Not mentioned');
    expect(
      find.textContaining('thrown out, also the corrected ones.'),
      findsOneWidget,
    );
    await tap(tester, 'Save');
    expect(sent(), [('correct a 0', 'null null')]);

    // Nothing is below this one
    await receive(tester, makeAnalysis(questions: [fast, rate120, clean]));
    await tap(tester, 'Teeth?');
    await tap(tester, 'Dirty');
    expect(find.textContaining('thrown out'), findsNothing);
  });

  testWidgets('agrees with the AI by saving the same answer', (tester) async {
    await open(tester);
    await tap(tester, 'Heartbeat?');
    await tap(tester, 'Save');
    expect(sent(), [('correct a 0', '0 null')]);

    // Doing that again changes nothing
    await receive(
      tester,
      makeAnalysis(
        questions: [heart(Answer(option: 'Fast', correctedBy: 'trinity'))],
      ),
    );
    await tap(tester, 'Heartbeat?');
    expect(
      inDialog(find.text('Now: Fast, corrected by @trinity')),
      findsOneWidget,
    );
    await tap(tester, 'Save');
    expect(dialog, findsNothing);
    expect(sent(), hasLength(1));
  });

  testWidgets('types an answer, also without one yet', (tester) async {
    await open(
      tester,
      makeAnalysis(
        state: AnalysisState.FAILED,
        questions: [fast, rate(null), teeth(null)],
      ),
    );
    await tap(tester, 'Teeth?');
    expect(find.text('There is no answer yet.'), findsOneWidget);
    expect(canSave(tester), isFalse);
    await tap(tester, 'Cancel');

    await tap(tester, 'Rate');
    expect(canSave(tester), isFalse);
    await tester.enterText(find.byType(TextField), ' 130 ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(sent(), [('correct a 1', 'null 130')]);
  });

  testWidgets('an open question can be not mentioned', (tester) async {
    await open(tester);
    await tap(tester, 'Rate');
    await tap(tester, 'Not mentioned');
    final box = find.byType(CheckboxListTile);
    expect(tester.widget<CheckboxListTile>(box).value, isTrue);
    // Typing is also picking
    await tester.enterText(find.byType(TextField), '140');
    await tester.pump();
    expect(tester.widget<CheckboxListTile>(box).value, isFalse);
    await tap(tester, 'Not mentioned');
    await tap(tester, 'Save');
    expect(sent(), [('correct a 1', 'null null')]);
  });

  testWidgets('works with the keyboard', (tester) async {
    await open(tester);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    for (var i = 0; i < 10 && !tester.any(dialog); i++) {
      await press(LogicalKeyboardKey.tab);
      final focused = FocusManager.instance.primaryFocus!.context!;
      final isQuestion = find
          .descendant(
            of: find.byElementPredicate((element) => element == focused),
            matching: find.text('Heartbeat?'),
          )
          .evaluate()
          .isNotEmpty;
      if (isQuestion) await press(LogicalKeyboardKey.enter);
    }
    expect(dialog, findsOneWidget);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    expect(dialog, findsNothing);
    expect(sent(), [('correct a 0', '1 null')]);
  });

  testWidgets('shows why it was refused where it belongs', (tester) async {
    await open(tester);
    RequestException refusal(Field field, String message) =>
        RequestException.fromProblems([
          Problem(field_3: field, message: message),
        ], fallback: 'Unable to save the answer');

    await tap(tester, 'Rate');
    await tester.enterText(find.byType(TextField), 'too long');
    await tester.pump();
    analyses.error = refusal(Field.TEXT, 'At most 2000 characters');
    await tap(tester, 'Save');
    TextField field() => tester.widget(find.byType(TextField));
    expect(field().decoration!.errorText, 'At most 2000 characters');
    await tester.enterText(find.byType(TextField), 'shorter');
    await tester.pump();
    expect(field().decoration!.errorText, isNull);

    // Losing the privileges keeps it open too
    analyses.trees.isDoctor.value = false;
    analyses.error = const RequestException('Only doctors can do this');
    await tap(tester, 'Save');
    expect(find.text('Only doctors can do this'), findsOneWidget);
    expect(find.text('shorter'), findsOneWidget);
    expect(field().decoration!.errorText, isNull);
    analyses.trees.isDoctor.value = true;
    await tap(tester, 'Cancel');

    await tap(tester, 'Teeth?');
    await tap(tester, 'Dirty');
    analyses.error = refusal(Field.ANSWER, 'Pick one of the options');
    await tap(tester, 'Save');
    expect(inDialog(find.text('Pick one of the options')), findsOneWidget);
    await tap(tester, 'Clean');
    expect(find.text('Pick one of the options'), findsNothing);
    analyses.error = refusal(Field.QUESTION, 'It doesn\'t apply');
    await tap(tester, 'Dirty');
    await tap(tester, 'Save');
    expect(inDialog(find.text('It doesn\'t apply')), findsOneWidget);
  });

  testWidgets('keeps what they typed when the analysis changes', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, 'Rate');
    // Nothing was typed yet, so it shows the new one
    await receive(
      tester,
      makeAnalysis(
        questions: [
          fast,
          rate(Answer(text: '125')),
        ],
      ),
    );
    expect(inDialog(find.widgetWithText(TextField, '125')), findsOneWidget);
    await tester.enterText(find.byType(TextField), '130 at rest');
    await receive(
      tester,
      makeAnalysis(
        questions: [
          fast,
          rate(Answer(text: '90')),
        ],
      ),
    );
    expect(find.text('130 at rest'), findsOneWidget);
    expect(find.text('Now: 90'), findsOneWidget);

    // Someone corrected the question above it
    await receive(tester, makeAnalysis(questions: [heart(Answer()), clean]));
    expect(find.text('130 at rest'), findsOneWidget);
    expect(find.textContaining('doesn\'t apply anymore'), findsOneWidget);
    expect(canSave(tester), isFalse);
    await receive(tester, makeAnalysis(questions: [fast, rate120]));
    await tap(tester, 'Save');
    expect(sent(), [('correct a 1', 'null 130 at rest')]);
  });

  testWidgets('copies corrected answers without unsure', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await open(
      tester,
      makeAnalysis(
        questions: [
          heart(Answer(option: 'Slow', correctedBy: 'trinity')),
          rate(Answer(text: '60', correctedBy: 'trinity')),
          teeth(Answer(correctedBy: 'trinity')),
        ],
      ),
    );
    await tap(tester, 'Copy answers');
    expect(copied, 'Heartbeat? Slow\n  Rate: 60\nTeeth? $notMentioned');
  });

  testWidgets('analyzes again only when done, and asks first', (tester) async {
    await open(tester);
    for (final state in [AnalysisState.RUNNING, AnalysisState.FAILED]) {
      await receive(tester, makeAnalysis(state: state, questions: [fast]));
      expect(find.text('Analyze again'), findsNothing);
    }
    await receive(tester, makeAnalysis(questions: [fast]));
    await tap(tester, 'Analyze again');
    expect(find.textContaining('Corrected answers stay'), findsOneWidget);
    await tap(tester, 'Cancel');
    expect(sent(), isEmpty);

    analyses.error = const RequestException('It isn\'t done');
    await tap(tester, 'Analyze again');
    await tap(tester, 'Analyze again');
    expect(find.text('It isn\'t done'), findsOneWidget);
    analyses
      ..error = null
      ..changed = makeAnalysis(
        state: AnalysisState.RUNNING,
        questions: [heart(null)],
      );
    await tap(tester, 'Analyze again');
    await tap(tester, 'Analyze again');
    expect(sent(), [('again', 'a'), ('again', 'a')]);
    expect(find.text('It isn\'t done'), findsNothing);
    expect(find.text('Answering…'), findsOneWidget);
    expect(find.text('Analyze again'), findsNothing);
  });

  testWidgets('fits on a narrow phone', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 500)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final long = 'A long option about the heartbeat after a walk ' * 3;
    await open(
      tester,
      makeAnalysis(
        questions: [
          AnsweredQuestion(
            text: long,
            options: [for (var i = 0; i < 12; i++) '$i $long'],
            answer: Answer(option: '3 $long', confidence: 0.1),
          ),
          rate120,
        ],
      ),
    );
    await tap(tester, long);
    expect(dialog, findsOneWidget);
    await tester.ensureVisible(find.text('Not mentioned'));
    await tester.pumpAndSettle();
    await tap(tester, 'Not mentioned');
    await tap(tester, 'Save');
    expect(sent(), [('correct a 0', 'null null')]);
  });
}
