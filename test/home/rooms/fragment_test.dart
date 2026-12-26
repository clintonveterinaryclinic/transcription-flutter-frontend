import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/room/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/types.pb.dart';
import 'package:frontend/home/admin/rooms/room_admin.dart';
import 'package:frontend/home/rooms/fragment.dart';
import 'package:frontend/session.dart';

import '../analysis/fake_analyses.dart';
import '../chat/fake_chats.dart';
import '../transcription/fake_recorder.dart';

class FakeRoomAdmin extends RoomAdmin {
  FakeRoomAdmin() : super(Session());

  final watches = <StreamController<List<Room>>>[];

  @override
  Stream<List<Room>> watch() {
    watches.add(StreamController());
    return watches.last.stream;
  }
}

void main() {
  late FakeRoomAdmin admin;
  late FakeRecorder recorder;
  setUp(() {
    admin = FakeRoomAdmin();
    recorder = FakeRecorder();
  });

  Room room({Transcription? last, bool hasMicrophone = true}) => Room(
    uuid: 'room',
    name: 'Exam 1',
    microphone: hasMicrophone ? RoomMicrophone() : null,
    transcription: last,
  );

  Future<void> show(WidgetTester tester, List<Room> rooms) async {
    if (admin.watches.isEmpty) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RoomsFragment(
              admin: admin,
              recorder: recorder,
              chats: FakeChats(),
              analyses: FakeAnalyses(),
            ),
          ),
        ),
      );
    }
    admin.watches.last.add(rooms);
    await tester.pumpAndSettle();
  }

  bool isEnabled(WidgetTester tester, String label) => tester
      .widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      )
      .enabled;

  testWidgets('has the buttons that fit what the room is doing', (
    tester,
  ) async {
    Future<void> check(List<String> buttons, {bool canView = true}) async {
      for (final label in ['Start', 'Pause', 'Resume', 'Stop']) {
        expect(
          find.text(label),
          buttons.contains(label) ? findsOneWidget : findsNothing,
          reason: label,
        );
      }
      // It's only the latest one if the room isn't being recorded, also while paused
      final view = buttons.contains('Stop')
          ? 'View transcription'
          : 'View latest transcription';
      expect(isEnabled(tester, view), canView);
    }

    await show(tester, [room()]);
    await check(['Start'], canView: false);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    await show(tester, [
      room(last: makeTranscription(RecordingState.RECORDING)),
    ]);
    await check(['Pause', 'Stop']);
    expect(find.textContaining('Recording · 1:0'), findsOneWidget);
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();

    await show(tester, [room(last: makeTranscription(RecordingState.PAUSED))]);
    await check(['Resume', 'Stop']);
    expect(find.text('Paused · 1:05'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();

    // The last one can still be read
    await show(tester, [room(last: makeTranscription(RecordingState.STOPPED))]);
    await check(['Start']);
    expect(find.text('Not recording'), findsOneWidget);
    expect(recorder.requests, [
      ('start', 'room'),
      ('pause', 'a'),
      ('resume', 'a'),
      ('stop', 'a'),
    ]);

    await tester.tap(find.text('View latest transcription'));
    await tester.pump(const Duration(seconds: 1));
    expect(recorder.requests.last, ('watch', 'a'));
  });

  testWidgets('shows problems', (tester) async {
    await show(tester, [room(hasMicrophone: false)]);
    expect(isEnabled(tester, 'Start'), isFalse);
    expect(find.textContaining('Needs a microphone'), findsOneWidget);

    await show(tester, [
      room(
        last: makeTranscription(
          RecordingState.RECORDING,
          problem: 'It is unplugged.',
        ),
      ),
    ]);
    expect(
      find.text('It is unplugged. What is said now is lost.'),
      findsOneWidget,
    );

    recorder.error = const RequestException('Too many rooms');
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(find.text('Too many rooms'), findsOneWidget);
    expect(isEnabled(tester, 'Stop'), isTrue);

    await show(tester, []);
    expect(find.text('There are no rooms yet'), findsOneWidget);
  });
}
