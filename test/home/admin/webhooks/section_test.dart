import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/room/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/generated/cvc/transcription/webhook/v1/types.pb.dart';
import 'package:frontend/home/admin/rooms/room_admin.dart';
import 'package:frontend/home/admin/webhooks/section.dart';
import 'package:frontend/home/admin/webhooks/webhook_admin.dart';
import 'package:frontend/session.dart';

class FakeWebhookAdmin extends WebhookAdmin {
  FakeWebhookAdmin() : super(Session());

  final webhooks = StreamController<List<Webhook>>();

  /// Every change that was asked for
  final requests = <Object>[];
  RequestException? error;

  @override
  Stream<List<Webhook>> watch() => webhooks.stream;

  Future<Webhook> _answer(Object request) async {
    requests.add(request);
    if (error case final error?) throw error;
    return webhook('new', 'exam 2', WebhookVerb.STOP);
  }

  @override
  Future<Webhook> add({required String roomUuid, WebhookVerb? verb}) =>
      _answer(('add', roomUuid, verb));

  @override
  Future<Webhook> edit(
    String uuid, {
    String? roomUuid,
    WebhookVerb? verb,
    WebhookState? state,
  }) => _answer((uuid, roomUuid, verb, state));

  @override
  Future<void> delete(String uuid) => _answer(('delete', uuid));
}

class FakeRoomAdmin extends RoomAdmin {
  FakeRoomAdmin() : super(Session());

  final rooms = StreamController<List<Room>>();

  @override
  Stream<List<Room>> watch() => rooms.stream;
}

Webhook webhook(
  String uuid,
  String room,
  WebhookVerb verb, {
  WebhookState state = WebhookState.ACTIVE,
  WebhookCall? lastCall,
}) => Webhook(
  uuid: uuid,
  url: 'http://clinic/webhook/$uuid',
  state: state,
  action: WebhookAction(roomUuid: room, verb: verb),
  lastCall: lastCall,
);

void main() {
  const start = WebhookVerb.START;
  late FakeWebhookAdmin admin;
  late FakeRoomAdmin rooms;
  setUp(() {
    admin = FakeWebhookAdmin();
    rooms = FakeRoomAdmin();
  });

  Future<void> open(
    WidgetTester tester,
    List<Webhook> webhooks, [
    List<String> names = const ['Exam 1', 'Exam 2'],
  ]) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WebhooksSection(admin: admin, roomAdmin: rooms),
        ),
      ),
    );
    admin.webhooks.add(webhooks);
    rooms.rooms.add([
      for (final name in names) Room(uuid: name.toLowerCase(), name: name),
    ]);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final dialog = find.byType(AlertDialog);
  Finder input(String label) =>
      find.widgetWithText(DropdownButtonFormField<String>, label);
  Finder inDialog(String text) =>
      find.descendant(of: dialog, matching: find.textContaining(text));

  Future<void> pick(WidgetTester tester, String label, String value) async {
    await tap(tester, input(label));
    await tap(tester, find.text(value).last);
  }

  WebhookCall call({String? problem}) => WebhookCall(
    time: Int64(1798300000),
    action: WebhookAction(roomUuid: 'exam 1', verb: WebhookVerb.PAUSE),
    roomName: 'Lobby',
    problem: problem,
  );

  group('list', () {
    testWidgets('is sorted by room, and shows deleted ones', (tester) async {
      await open(tester, [
        webhook('a', 'gone', start),
        webhook('b', 'exam 2', start),
        webhook('c', 'exam 1', WebhookVerb.STOP),
        webhook('d', 'exam 1', start),
      ]);
      expect(
        [
          for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
            (tile.title! as Text).data,
        ],
        [
          'Start recording in Exam 1',
          'Stop recording in Exam 1',
          'Start recording in Exam 2',
          'Start recording in a deleted room',
        ],
      );
    });

    testWidgets('says when it was called and if that worked', (tester) async {
      await open(tester, [
        webhook('a', 'exam 1', start),
        webhook('b', 'exam 1', start, lastCall: call()),
        webhook(
          'c',
          'exam 1',
          start,
          state: WebhookState.DISABLED,
          lastCall: call(problem: 'Offline'),
        ),
      ]);
      expect(find.text('Never called'), findsOneWidget);
      expect(find.textContaining(RegExp('^Last called .*2026')), findsOne);
      expect(
        find.textContaining(RegExp(r'^Disabled · Didn.t work on .*: Offline$')),
        findsOneWidget,
      );
    });

    testWidgets('without any webhooks', (tester) async {
      await open(tester, []);
      expect(find.textContaining('There are no webhooks yet'), findsOneWidget);
    });
  });

  group('add', () {
    testWidgets('and then shows its URL', (tester) async {
      await open(tester, []);
      await tap(tester, find.text('Add webhook'));
      await pick(tester, 'Room', 'Exam 2');
      await pick(tester, 'Action', 'Stop recording');
      await tap(tester, find.text('Add'));
      expect(admin.requests, [('add', 'exam 2', WebhookVerb.STOP)]);
      // Also before the server sent the list again
      expect(inDialog('http://clinic/webhook/new'), findsOneWidget);
      expect(inDialog('Stop recording in Exam 2'), findsOneWidget);
    });

    testWidgets('the server says what is missing', (tester) async {
      await open(tester, []);
      await tap(tester, find.text('Add webhook'));
      admin.error = RequestException(
        'Required',
        problems: [
          for (final field in [Field.ROOM_UUID, Field.VERB])
            Problem(field_3: field, message: 'Required'),
        ],
      );
      await tap(tester, find.text('Add'));
      expect(admin.requests, [('add', '', null)]);
      for (final label in ['Room', 'Action']) {
        expect(
          find.descendant(of: input(label), matching: find.text('Required')),
          findsOneWidget,
        );
      }
    });

    testWidgets('without any rooms', (tester) async {
      await open(tester, [], []);
      await tap(tester, find.text('Add webhook'));
      expect(inDialog('There are no rooms yet'), findsOneWidget);
    });
  });

  group('view', () {
    testWidgets('copies the URL', (tester) async {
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
      await open(tester, [webhook('a', 'exam 1', start)]);
      await tap(tester, find.byType(ListTile));
      expect(inDialog('Never'), findsOneWidget);
      await tap(tester, find.byTooltip('Copy URL'));
      expect(copied, 'http://clinic/webhook/a');
      expect(find.byTooltip('Copied'), findsOneWidget);
    });

    testWidgets('follows the changes', (tester) async {
      await open(tester, [webhook('a', 'exam 1', start)]);
      await tap(tester, find.byType(ListTile));
      admin.webhooks.add([
        webhook(
          'a',
          'exam 1',
          start,
          state: WebhookState.DISABLED,
          lastCall: call(problem: 'Offline'),
        ),
      ]);
      await tester.pumpAndSettle();
      expect(inDialog('Disabled, calling it does nothing'), findsOneWidget);
      // What it did then, not what it does now
      expect(inDialog('Pause recording in Lobby'), findsOneWidget);
      expect(inDialog('It didn\'t work: Offline'), findsOneWidget);

      admin.webhooks.add([]);
      await tester.pumpAndSettle();
      expect(inDialog('It was deleted.'), findsOneWidget);
    });

    testWidgets('edits only what was changed', (tester) async {
      await open(tester, [webhook('a', 'exam 1', start)]);
      await tap(tester, find.byType(ListTile));
      await tap(tester, find.text('Edit'));
      await pick(tester, 'Action', 'Pause recording');
      await tap(tester, find.text('Save'));
      expect(admin.requests, [('a', null, WebhookVerb.PAUSE, null)]);
      expect(dialog, findsNothing);
      expect(find.text('The webhook was saved'), findsOneWidget);
    });

    testWidgets('edits one of a deleted room', (tester) async {
      await open(tester, [webhook('a', 'gone', start)]);
      await tap(tester, find.byType(ListTile));
      await tap(tester, find.text('Edit'));
      await pick(tester, 'Room', 'Exam 2');
      await tap(tester, find.text('Save'));
      expect(admin.requests, [('a', 'exam 2', null, null)]);
    });
  });

  testWidgets('disables and enables', (tester) async {
    await open(tester, [webhook('a', 'exam 1', start)]);
    await tap(tester, find.byType(Switch));
    admin.webhooks.add([
      webhook('a', 'exam 1', start, state: WebhookState.DISABLED),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Disabled · Never called'), findsOneWidget);
    await tap(tester, find.byType(Switch));
    expect(admin.requests, [
      ('a', null, null, WebhookState.DISABLED),
      ('a', null, null, WebhookState.ACTIVE),
    ]);
  });

  testWidgets('asks before deleting, and shows problems', (tester) async {
    await open(tester, [webhook('a', 'exam 1', start)]);
    await tap(tester, find.byTooltip('Delete'));
    expect(inDialog('Start recording in Exam 1.'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(admin.requests, isEmpty);

    admin.error = const RequestException('Webhook not found');
    await tap(tester, find.byTooltip('Delete'));
    await tap(tester, find.text('Delete'));
    expect(admin.requests, [('delete', 'a')]);
    expect(find.text('Webhook not found'), findsOneWidget);
  });

  testWidgets('fits on a small phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const name = 'The operating room at the end of the hallway';
    await open(
      tester,
      [
        webhook(
          '7e5c1c2e-0f6e-4d3a-9a55-0c4b7d1f2a63',
          name.toLowerCase(),
          start,
          state: WebhookState.DISABLED,
          lastCall: call(
            problem: 'The microphone server of this room is offline',
          ),
        ),
      ],
      [name],
    );
    await tap(tester, find.byType(ListTile));
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Edit'));
    await tap(tester, input('Room'));
    expect(tester.takeException(), isNull);
  });
}
