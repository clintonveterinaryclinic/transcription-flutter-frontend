import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/analysis/v1/types.pb.dart';
import 'package:frontend/home/analysis/analysis_page.dart';
import 'package:frontend/home/analysis/answers.dart';
import 'package:frontend/session.dart';

import 'fake_analyses.dart';

AnsweredQuestion question(String text, {int depth = 0, Answer? answer}) =>
    AnsweredQuestion(text: text, depth: depth, answer: answer);

final questions = [
  question('Heartbeat?', answer: Answer(option: 'Fast', confidence: 0.45)),
  question('Rate', depth: 1, answer: Answer(text: '120\nor more')),
  question('Eating?', answer: Answer(option: 'Yes', confidence: 0.6)),
  question('Teeth?', answer: Answer()),
];

void main() {
  late FakeAnalyses analyses;
  setUp(() => analyses = FakeAnalyses());

  Future<void> open(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: AnalysisPage(
        analyses: analyses,
        analysis: makeAnalysis(state: AnalysisState.RUNNING),
        roomName: 'Exam 1',
      ),
    ),
  );

  Future<void> receive(WidgetTester tester, Analysis analysis) async {
    analyses.watches.last.add(analysis);
    // Not pumpAndSettle, the indicator never settles while it's running
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('shows the answers as they come in', (tester) async {
    await open(tester);
    expect(find.text('Heart exam'), findsOneWidget);
    expect(find.textContaining('Exam 1 · Started by @neo · '), findsOneWidget);
    expect(find.textContaining('can be wrong'), findsOneWidget);
    await receive(
      tester,
      makeAnalysis(
        state: AnalysisState.RUNNING,
        questions: [question('Heartbeat?'), question('Teeth?')],
      ),
    );
    expect(find.text('Answering…'), findsNWidgets(2));
    // Not while there are answers missing
    expect(find.textContaining('when all of them are there'), findsOneWidget);
    final copy = find.widgetWithText(FilledButton, 'Copy answers');
    expect(tester.widget<FilledButton>(copy).enabled, isFalse);

    await receive(tester, makeAnalysis(questions: questions));
    expect(find.text('Answering…'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Fast'), findsOneWidget);
    expect(find.text('Not mentioned'), findsOneWidget);
    expect(find.textContaining('can be wrong'), findsOneWidget);
    double left(String text) => tester.getTopLeft(find.text(text)).dx;
    expect(left('Rate'), greaterThan(left('Heartbeat?')));

    // Only for the one below 60%
    analyses.trees.isDoctor.value = false;
    await tester.pump();
    await tester.tap(find.text('Unsure'));
    await tester.pumpAndSettle();
    expect(find.textContaining('only 45% sure'), findsOneWidget);
  });

  testWidgets('copies the answers for the notes', (tester) async {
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
    await open(tester);
    await receive(tester, makeAnalysis(questions: questions));
    await tester.tap(find.text('Copy answers'));
    await tester.pumpAndSettle();
    expect(
      copied,
      'Heartbeat? Fast (unsure)\n'
      '  Rate: 120\n'
      '    or more\n'
      'Eating? Yes\n'
      'Teeth? Not mentioned',
    );
    expect(find.text('Answers copied'), findsOneWidget);
    expect(toNotes([question('Rate?')]), 'Rate? Not answered');
  });

  testWidgets('says why it doesn\'t go on, and tries again', (tester) async {
    await open(tester);
    Analysis analysis(AnalysisState state) => makeAnalysis(
      state: state,
      problem: 'The AI is offline.',
      questions: [question('Rate?')],
    );
    await receive(tester, analysis(AnalysisState.RUNNING));
    expect(find.text('The AI is offline. Trying again…'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);

    await receive(tester, analysis(AnalysisState.FAILED));
    expect(find.text('The AI is offline.'), findsOneWidget);
    expect(find.text('Not answered'), findsOneWidget);
    analyses.error = const RequestException('Not allowed');
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(analyses.requests.last, ('retry', 'a'));
    expect(find.text('Not allowed'), findsOneWidget);
    analyses.error = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Not allowed'), findsNothing);
  });

  testWidgets('keeps the answers when the connection is lost', (tester) async {
    await open(tester);
    await receive(tester, makeAnalysis(questions: questions));
    analyses.watches.last.addError(const GrpcError.unavailable());
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to reach the server'), findsOneWidget);
    expect(find.text('Fast'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(analyses.watches, hasLength(2));

    analyses.watches.last.addError(const GrpcError.notFound());
    await tester.pumpAndSettle();
    expect(find.textContaining('doesn\'t exist anymore'), findsOneWidget);
  });

  testWidgets('deep questions fit on a narrow phone', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    final text = 'How is the heartbeat after a long walk? ' * 3;
    await receive(
      tester,
      makeAnalysis(
        questions: [
          for (var depth = 0; depth < 10; depth++)
            question(
              text,
              depth: depth,
              answer: Answer(option: text, confidence: 0.1),
            ),
        ],
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.text(text).last).width, greaterThan(170));
  });
}
