import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/generated/cvc/transcription/microphone/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/admin/microphones/settings_editor.dart';
import 'package:frontend/session.dart';

// testWidgets, so the test decides when the timers are done
void main() {
  const gain = Field.GAIN_DB;
  const highPass = Field.HIGH_PASS_HZ;

  /// What was sent, and the answers to it
  late List<Map<Field, double>> sent;
  late List<Completer<MicrophoneSettings>> answers;
  late SettingsEditor editor;
  setUp(() {
    sent = [];
    answers = [];
    editor = SettingsEditor(MicrophoneSettings(gainDb: 1), (changed) {
      sent.add(changed);
      answers.add(Completer());
      return answers.last.future;
    });
  });

  testWidgets('sends while dragging, but not every change', (tester) async {
    addTearDown(editor.dispose);
    editor.startDragging(gain);
    for (var i = 2; i <= 6; i++) {
      editor.change(gain, i.toDouble());
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(sent, [
      {gain: 6},
    ]);

    // One request at a time, and only the last value
    editor.change(gain, 7);
    editor.change(gain, 8);
    await tester.pump(const Duration(seconds: 1));
    expect(sent, hasLength(1));
    answers.last.complete(MicrophoneSettings(gainDb: 6));
    await tester.pump();
    expect(editor.value(gain), 8);
    await tester.pump(const Duration(milliseconds: 250));
    expect(sent.last, {gain: 8});
    answers.last.complete(MicrophoneSettings(gainDb: 8));

    // Right away once it's let go
    editor.change(gain, 9);
    editor.stopDragging();
    await tester.pump();
    expect(sent, hasLength(3));
    expect(sent.last, {gain: 9});
  });

  testWidgets('older values do not jump back', (tester) async {
    addTearDown(editor.dispose);
    editor.startDragging(gain);
    editor.follow(MicrophoneSettings(gainDb: 2));
    expect(editor.value(gain), 1);
    editor.change(gain, 9);
    editor.follow(MicrophoneSettings(gainDb: 3, highPassHz: 50));
    expect(editor.value(gain), 9);
    // The other ones are followed
    expect(editor.value(highPass), 50);
    editor.stopDragging();
    editor.follow(MicrophoneSettings(gainDb: 4));
    expect(editor.value(gain), 9);

    answers.single.complete(MicrophoneSettings(gainDb: 9));
    await tester.pump();
    editor.follow(MicrophoneSettings(gainDb: 5));
    expect(editor.value(gain), 9);

    // It's followed again after a while
    await tester.pump(const Duration(seconds: 2));
    expect(editor.value(gain), 5);
  });

  testWidgets('keeps the saved value if the server sends nothing', (
    tester,
  ) async {
    addTearDown(editor.dispose);
    editor.turn(highPass, on: true);
    expect(sent.single, {highPass: 80});
    // Rounded by the server
    answers.single.complete(MicrophoneSettings(gainDb: 1, highPassHz: 81));
    await tester.pump(const Duration(seconds: 3));
    expect(editor.value(highPass), 81);
  });

  testWidgets('dragging without a change sends nothing', (tester) async {
    addTearDown(editor.dispose);
    editor.startDragging(gain);
    editor.stopDragging();
    await tester.pump(const Duration(seconds: 1));
    expect(sent, isEmpty);
    editor.follow(MicrophoneSettings(gainDb: 2));
    expect(editor.value(gain), 2);
  });

  testWidgets('a filter gets its last value back', (tester) async {
    addTearDown(editor.dispose);
    editor.change(highPass, 200);
    editor.turn(highPass, on: false);
    expect(editor.value(highPass), 0);
    editor.turn(highPass, on: true);
    expect(editor.value(highPass), 200);
  });

  testWidgets('a filter also gets a value back that was already saved', (
    tester,
  ) async {
    addTearDown(editor.dispose);
    editor.follow(MicrophoneSettings(gainDb: 1, highPassHz: 120));
    editor.turn(highPass, on: false);
    editor.turn(highPass, on: true);
    expect(editor.value(highPass), 120);
  });

  testWidgets('problems go to their field, and the value goes back', (
    tester,
  ) async {
    addTearDown(editor.dispose);
    Future<void> fail(RequestException error) async {
      editor.change(gain, 30);
      await tester.pump(const Duration(seconds: 1));
      answers.last.completeError(error);
      await tester.pump();
      expect(editor.value(gain), 1);
    }

    await fail(
      RequestException(
        'both',
        problems: [
          Problem(field_3: gain, message: 'Too much'),
          Problem(field_3: Field.MICROPHONE_UUID, message: 'Unplugged'),
        ],
      ),
    );
    expect(editor.fieldErrors, {gain: 'Too much'});
    expect(editor.error, 'Unplugged');

    await fail(const RequestException('Offline'));
    expect(editor.fieldErrors, isEmpty);
    expect(editor.error, 'Offline');
  });

  testWidgets('the last change is sent if it is closed meanwhile', (
    tester,
  ) async {
    editor.turn(highPass, on: true);
    editor.turn(highPass, on: false);
    editor.dispose();
    answers.last.complete(MicrophoneSettings(highPassHz: 80));
    await tester.pump();
    expect(sent.last, {highPass: 0});
    answers.last.complete(MicrophoneSettings());
    await tester.pump();
  });
}
