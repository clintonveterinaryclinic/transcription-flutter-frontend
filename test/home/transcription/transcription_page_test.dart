import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/analysis/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/transcription.pb.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/types.pb.dart';
import 'package:frontend/home/analysis/analysis_page.dart';
import 'package:frontend/home/transcription/fragment.dart';
import 'package:frontend/home/transcription/recording_status.dart';
import 'package:frontend/home/transcription/transcription_page.dart';
import 'package:frontend/session.dart';

import '../analysis/fake_analyses.dart';
import '../chat/fake_chats.dart';
import '../trees/fake_trees.dart';
import 'fake_recorder.dart';

void main() {
  late FakeRecorder recorder;
  late FakeChats chats;
  late FakeAnalyses analyses;
  setUp(() {
    recorder = FakeRecorder();
    chats = FakeChats();
    analyses = FakeAnalyses();
  });

  TranscriptionChunk chunk(int seconds, String text) =>
      TranscriptionChunk(timeDiffMs: Int64(seconds * 1000), text: text);

  Future<void> send(
    WidgetTester tester,
    List<TranscriptionChunk> chunks, {
    TranscriptionChunk? draft,
    RecordingState state = RecordingState.RECORDING,
  }) async {
    recorder.watches.last.add(
      WatchTranscriptionResponse(
        transcription: makeTranscription(state),
        newChunks: chunks,
        draft: draft,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: TranscriptionPage(
        recorder: recorder,
        chats: chats,
        analyses: analyses,
        transcription: makeTranscription(RecordingState.RECORDING),
      ),
    ),
  );

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  testWidgets('shows the text and what is being said', (tester) async {
    await open(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await send(tester, []);
    expect(find.text('Nothing was said yet'), findsOneWidget);

    await send(tester, [chunk(0, 'one')], draft: chunk(70, 'thr'));
    expect(find.text('0:00'), findsOneWidget);
    expect(find.text('1:10'), findsOneWidget);
    expect(find.text('thr'), findsOneWidget);

    // The text from before a pause can come later than the text after it
    await send(tester, [chunk(70, 'three')]);
    await send(tester, [chunk(30, 'two')]);
    expect(find.text('thr'), findsNothing);
    expect(top(tester, 'one'), lessThan(top(tester, 'two')));
    expect(top(tester, 'two'), lessThan(top(tester, 'three')));

    expect(find.text('Ask AI'), findsNothing);
    expect(find.text('Analyze'), findsNothing);
    await tester.tap(find.text('Stop'));
    await send(tester, [], state: RecordingState.STOPPED);
    expect(recorder.requests.last, ('stop', 'a'));
    expect(find.text('Stop'), findsNothing);
    expect(
      find.textContaining('Started by Thomas Anderson (@neo)'),
      findsOneWidget,
    );
    expect(find.text('three'), findsOneWidget);

    await tester.tap(find.text('Ask AI'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hi');
    await tester.tap(find.byIcon(Icons.send));
    expect(chats.requests.first, ('start a', 'Hi'));
  });

  testWidgets('analyzes with a question tree, and opens the earlier ones', (
    tester,
  ) async {
    await open(tester);
    await send(tester, [], state: RecordingState.STOPPED);
    expect(find.text('Analyze'), findsNothing, reason: 'nothing was said');
    await send(tester, [chunk(0, 'one')], state: RecordingState.STOPPED);
    expect(analyses.requests, [('list', 'a')]);
    expect(find.text('Earlier analyses'), findsNothing);
    final analyze = find.widgetWithIcon(FilledButton, Icons.auto_awesome);
    expect(
      tester.getTopRight(analyze).dx,
      lessThan(tester.getTopLeft(find.text('Ask AI')).dx),
    );

    await tester.tap(analyze);
    await tester.pump();
    analyses.trees.watches.last.add([makeTree(count: 1)]);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Heart exam'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(analyses.requests.skip(1), [('start a', 't'), ('watch', 'n')]);
    expect(find.byType(AnalysisPage), findsOneWidget);
    expect(find.textContaining('Exam 1 · Started by @neo'), findsOneWidget);

    analyses.earlier = [makeAnalysis(uuid: 'n', state: AnalysisState.FAILED)];
    analyses.watches.last.add(analyses.earlier.single);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Earlier analyses'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Didn\'t work'), findsOneWidget);
    await tester.tap(find.text('Heart exam'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AnalysisPage), findsOneWidget);
    expect(analyses.requests.last, ('watch', 'n'));
  });

  testWidgets('says why the earlier analyses are missing', (tester) async {
    analyses.error = const RequestException('Unable to reach it');
    await open(tester);
    await send(tester, [chunk(0, 'one')], state: RecordingState.STOPPED);
    expect(find.text('Unable to reach it'), findsOneWidget);
    analyses
      ..error = null
      ..earlier = [makeAnalysis()];
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to reach it'), findsNothing);
    expect(find.text('Earlier analyses'), findsOneWidget);
  });

  testWidgets('the buttons wrap on a narrow phone', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    analyses.earlier = [makeAnalysis()];
    await open(tester);
    await send(tester, [chunk(0, 'one')], state: RecordingState.STOPPED);
    expect(
      top(tester, 'Earlier analyses'),
      greaterThan(top(tester, 'Analyze')),
    );
  });

  testWidgets('doesn\'t repeat the text after connecting again', (
    tester,
  ) async {
    await open(tester);
    await send(tester, [chunk(0, 'one')], draft: chunk(1, 'tw'));
    recorder.watches.last.addError(const GrpcError.unavailable());
    await tester.pumpAndSettle();
    expect(find.textContaining('Trying again'), findsOneWidget);
    expect(find.text('one'), findsOneWidget);
    expect(find.text('tw'), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await send(tester, [chunk(0, 'one'), chunk(1, 'two')]);
    expect(find.textContaining('Trying again'), findsNothing);
    expect(find.text('one'), findsOneWidget);
    expect(find.text('two'), findsOneWidget);
  });

  testWidgets('follows the end, unless they scroll up', (tester) async {
    await open(tester);
    await send(tester, [
      for (var i = 0; i < 200; i++) chunk(i, 'line $i ' * (1 + i % 40)),
    ]);
    Future<bool> shows(int number) async {
      await send(tester, [chunk(1000 + number, 'new $number')]);
      return find.text('new $number').evaluate().isNotEmpty;
    }

    final list = find.byType(ListView);
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    expect(position.extentAfter, 0, reason: 'opens at the end');
    expect(await shows(1), isTrue);
    expect(await shows(2), isTrue);
    await tester.drag(list, const Offset(0, 400));
    await tester.pumpAndSettle();
    final before = position.pixels;
    expect(await shows(3), isFalse);
    expect(position.pixels, before);
  });

  testWidgets('one that is stopped opens at the beginning', (tester) async {
    await open(tester);
    await send(tester, [
      for (var i = 0; i < 200; i++) chunk(i, 'line $i'),
    ], state: RecordingState.STOPPED);
    expect(find.text('line 0'), findsOneWidget);
  });

  testWidgets('says when it is gone', (tester) async {
    await open(tester);
    recorder.watches.last.addError(const GrpcError.notFound());
    await tester.pumpAndSettle();
    expect(find.text('This transcription was deleted'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(recorder.watches, hasLength(1));
  });

  testWidgets('lists the past ones, a page at a time', (tester) async {
    Future<void> show({required bool isOpen}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TranscriptionsFragment(
              recorder: recorder,
              chats: chats,
              analyses: analyses,
              isOpen: isOpen,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    TranscriptionList page(String room, {bool hasMore = false}) =>
        TranscriptionList(
          transcriptions: [
            makeTranscription(RecordingState.STOPPED, uuid: room, room: room),
          ],
          hasMore: hasMore,
        );

    await show(isOpen: false);
    expect(recorder.requests, isEmpty);
    recorder.error = const RequestException('Unable to reach it');
    await show(isOpen: true);
    await tester.pumpAndSettle();
    expect(find.text('Unable to reach it'), findsOneWidget);

    recorder
      ..error = null
      ..pages.addAll([page('Exam 1', hasMore: true), page('Exam 2')]);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('· 1:05'), findsOneWidget);
    await tester.tap(find.text('Show older ones'));
    await tester.pumpAndSettle();
    expect(recorder.requests.last, ('list', 'Exam 1'));
    expect(find.text('Exam 1'), findsOneWidget);
    expect(find.text('Exam 2'), findsOneWidget);
    expect(find.text('Show older ones'), findsNothing);

    recorder.pages.add(TranscriptionList());
    await show(isOpen: false);
    await show(isOpen: true);
    await tester.pumpAndSettle();
    expect(find.text('There are no transcriptions yet'), findsOneWidget);
  });

  test('formats times', () {
    expect(formatTime(const Duration(seconds: 5)), '0:05');
    expect(formatTime(const Duration(minutes: 64, seconds: 5)), '1:04:05');
    final behind = makeTranscription(RecordingState.RECORDING);
    expect(
      lengthOf(behind, DateTime(2020)),
      const Duration(seconds: 65),
      reason: 'never goes back',
    );
  });
}
