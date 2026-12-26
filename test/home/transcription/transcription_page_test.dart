import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/transcription/v1/transcription.pb.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/types.pb.dart';
import 'package:frontend/home/transcription/fragment.dart';
import 'package:frontend/home/transcription/recording_status.dart';
import 'package:frontend/home/transcription/transcription_page.dart';
import 'package:frontend/session.dart';

import 'fake_recorder.dart';

void main() {
  late FakeRecorder recorder;
  setUp(() => recorder = FakeRecorder());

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

    await tester.tap(find.text('Stop'));
    await send(tester, [], state: RecordingState.STOPPED);
    expect(recorder.requests.last, ('stop', 'a'));
    expect(find.text('Stop'), findsNothing);
    expect(find.textContaining('Started by Thomas Anderson'), findsOneWidget);
    expect(find.text('three'), findsOneWidget);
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
            body: TranscriptionsFragment(recorder: recorder, isOpen: isOpen),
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
