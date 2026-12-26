import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/microphone/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/room/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/admin/microphones/microphone_admin.dart';
import 'package:frontend/home/admin/rooms/room_admin.dart';
import 'package:frontend/home/admin/rooms/section.dart';
import 'package:frontend/session.dart';

class FakeRoomAdmin extends RoomAdmin {
  FakeRoomAdmin() : super(Session());

  final watches = <StreamController<List<Room>>>[];

  /// Every change that was asked for
  final requests = <Object>[];
  RequestException? error;

  @override
  Stream<List<Room>> watch() {
    watches.add(StreamController());
    return watches.last.stream;
  }

  Future<Room> _answer(Object request, String? name) async {
    requests.add(request);
    if (error case final error?) throw error;
    return Room(name: name);
  }

  @override
  Future<Room> add({required String name, MicrophoneId? microphone}) =>
      _answer(('add', name, microphone), name);

  @override
  Future<Room> edit(
    String uuid, {
    String? name,
    MicrophoneId? microphone,
    bool removeMicrophone = false,
  }) => _answer((uuid, name, microphone, remove: removeMicrophone), name);

  @override
  Future<void> delete(String uuid) => _answer(('delete', uuid), null);
}

class FakeMicrophoneAdmin extends MicrophoneAdmin {
  FakeMicrophoneAdmin() : super(Session());

  final servers = StreamController<List<MicrophoneServer>>();

  @override
  Stream<List<MicrophoneServer>> watchServers() => servers.stream;
}

void main() {
  const yeti = (server: 'reception', microphone: 'yeti');
  late FakeRoomAdmin admin;
  late FakeMicrophoneAdmin microphones;
  setUp(() {
    admin = FakeRoomAdmin();
    microphones = FakeMicrophoneAdmin();
  });

  List<MicrophoneServer> reception({
    bool online = true,
    Map<String, String> names = const {'yeti': 'Yeti', 'ball': 'Snowball'},
  }) => [
    MicrophoneServer(
      uuid: 'reception',
      name: 'Reception',
      online: online,
      microphones: [
        for (final MapEntry(key: uuid, value: name) in names.entries)
          Microphone(uuid: uuid, name: name, port: 'port of $uuid'),
      ],
    ),
  ];

  Room room(String name, [String? microphone]) => Room(
    uuid: name.toLowerCase(),
    name: name,
    microphone: microphone == null
        ? null
        : RoomMicrophone(
            microphoneServerUuid: 'reception',
            microphoneUuid: microphone,
          ),
  );

  Future<void> open(
    WidgetTester tester, [
    List<Room>? rooms,
    List<MicrophoneServer>? servers,
  ]) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RoomsSection(admin: admin, microphoneAdmin: microphones),
        ),
      ),
    );
    if (rooms == null) return;
    admin.watches.last.add(rooms);
    microphones.servers.add(servers ?? reception());
    await tester.pumpAndSettle();
  }

  Finder inTile(String name, String text) => find.descendant(
    of: find.widgetWithText(ListTile, name),
    matching: find.text(text),
  );
  final dialog = find.byType(AlertDialog);
  final name = find.widgetWithText(TextFormField, 'Name');

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openMicrophones(WidgetTester tester) =>
      tap(tester, find.byType(DropdownButtonFormField<String>));

  group('list', () {
    testWidgets('waits for both, and then follows the changes', (tester) async {
      await open(tester);
      admin.watches.single.add([]);
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // Already there, but it needs both
      final add = find.text('Add room');
      final position = tester.getRect(add);
      await tester.tap(add);
      await tester.pump();
      expect(dialog, findsNothing);
      microphones.servers.add([]);
      await tester.pump();
      await tester.pump();
      // Without an animation
      expect(tester.getRect(add), position);
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text('There are no rooms yet'), findsOneWidget);

      admin.watches.single.add([room('Exam 1')]);
      await tester.pumpAndSettle();
      expect(inTile('Exam 1', 'No microphone'), findsOneWidget);
    });

    testWidgets('shows the microphone of each room', (tester) async {
      await open(tester, [room('Exam 1', 'yeti'), room('Exam 2', 'gone')]);
      expect(inTile('Exam 1', 'Yeti (Reception)'), findsOneWidget);
      expect(
        inTile('Exam 2', 'Its microphone isn\'t plugged in'),
        findsOneWidget,
      );

      microphones.servers.add(reception(online: false));
      await tester.pumpAndSettle();
      expect(inTile('Exam 1', 'Yeti (Reception), offline'), findsOneWidget);
    });

    testWidgets('tries again when the connection is lost', (tester) async {
      const disconnected = 'Unable to reach the server. Trying again…';
      await open(tester, [room('Exam 1')]);
      admin.watches.single.addError('lost');
      await tester.pumpAndSettle();
      expect(find.text(disconnected), findsOneWidget);
      expect(find.text('Exam 1'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      admin.watches.last.add([room('Exam 2')]);
      await tester.pumpAndSettle();
      expect(admin.watches, hasLength(2));
      expect(find.text(disconnected), findsNothing);
      expect(find.text('Exam 2'), findsOneWidget);
    });
  });

  group('add', () {
    testWidgets('with a microphone that is free', (tester) async {
      await open(tester, [room('Exam 1', 'ball')]);
      await tap(tester, find.text('Add room'));
      await tester.enterText(name, ' Exam 2 ');
      await openMicrophones(tester);
      expect(find.text('Snowball (Reception)').hitTestable(), findsNothing);
      await tap(tester, find.text('Yeti (Reception)').last);
      await tap(tester, find.text('Add'));
      expect(admin.requests, [('add', 'Exam 2', yeti)]);
      expect(dialog, findsNothing);
      expect(find.text('Exam 2 was added'), findsOneWidget);
    });

    testWidgets('the server says what is missing', (tester) async {
      await open(tester, []);
      await tap(tester, find.text('Add room'));
      admin.error = RequestException(
        'Required',
        problems: [Problem(field_3: Field.NAME, message: 'Required')],
      );
      await tap(tester, find.text('Add'));
      expect(admin.requests, [('add', '', null)]);
      expect(
        find.descendant(of: name, matching: find.text('Required')),
        findsOneWidget,
      );
    });

    testWidgets('without any microphones', (tester) async {
      await open(tester, [], []);
      await tap(tester, find.text('Add room'));
      expect(find.textContaining('There are no microphones'), findsOneWidget);
      await tester.enterText(name, 'Exam 1');
      await tap(tester, find.text('Add'));
      expect(admin.requests, [('add', 'Exam 1', null)]);
    });

    testWidgets('tells the same microphones apart', (tester) async {
      await open(
        tester,
        [],
        reception(names: {'a': 'Yeti', 'b': 'Yeti', 'c': 'Snowball'}),
      );
      await tap(tester, find.text('Add room'));
      await openMicrophones(tester);
      for (final label in [
        'Yeti (Reception, port of a)',
        'Yeti (Reception, port of b)',
        'Snowball (Reception)',
      ]) {
        expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
      }
    });
  });

  group('edit', () {
    testWidgets('only sends the name if only that changed', (tester) async {
      // Unplugged, so the server would refuse it if it was sent
      await open(tester, [room('Exam 1', 'gone')]);
      await tap(tester, find.text('Exam 1'));
      expect(find.textContaining('The one it has now'), findsOneWidget);
      await tester.enterText(name, 'Surgery');
      await tap(tester, find.text('Save'));
      expect(admin.requests, [('exam 1', 'Surgery', null, remove: false)]);
    });

    testWidgets('changes the microphone', (tester) async {
      await open(tester, [room('Exam 1', 'ball')]);
      await tap(tester, find.text('Exam 1'));
      await openMicrophones(tester);
      await tap(tester, find.text('Yeti (Reception)').last);
      await tap(tester, find.text('Save'));
      expect(admin.requests, [('exam 1', null, yeti, remove: false)]);
    });

    testWidgets('removes the microphone', (tester) async {
      await open(tester, [room('Exam 1', 'yeti')]);
      await tap(tester, find.text('Exam 1'));
      await openMicrophones(tester);
      await tap(tester, find.text('No microphone').last);
      await tap(tester, find.text('Save'));
      expect(admin.requests, [('exam 1', null, null, remove: true)]);
    });

    testWidgets('sends nothing if nothing changed', (tester) async {
      await open(tester, [room('Exam 1', 'yeti')]);
      await tap(tester, find.text('Exam 1'));
      await tap(tester, find.text('Save'));
      expect(admin.requests, isEmpty);
      expect(dialog, findsNothing);
    });

    testWidgets('shows why a microphone was refused', (tester) async {
      await open(tester, [room('Exam 1')]);
      await tap(tester, find.text('Exam 1'));
      await openMicrophones(tester);
      await tap(tester, find.text('Yeti (Reception)').last);
      admin.error = RequestException(
        'Taken',
        problems: [Problem(field_3: Field.MICROPHONE_UUID, message: 'Taken')],
      );
      await tap(tester, find.text('Save'));
      expect(
        find.descendant(
          of: find.byType(DropdownButtonFormField<String>),
          matching: find.text('Taken'),
        ),
        findsOneWidget,
      );
    });
  });

  group('delete', () {
    final delete = find.byTooltip('Delete Exam 1');

    testWidgets('asks first', (tester) async {
      await open(tester, [room('Exam 1')]);
      await tap(tester, delete);
      await tap(tester, find.text('Cancel'));
      expect(admin.requests, isEmpty);

      await tap(tester, delete);
      await tap(tester, find.text('Delete'));
      expect(admin.requests, [('delete', 'exam 1')]);
      expect(find.text('Exam 1 was deleted'), findsOneWidget);
    });

    testWidgets('shows why it did not work', (tester) async {
      await open(tester, [room('Exam 1')]);
      admin.error = const RequestException('Room not found');
      await tap(tester, delete);
      await tap(tester, find.text('Delete'));
      expect(find.text('Room not found'), findsOneWidget);
    });
  });

  testWidgets('fits on a small phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const long = 'Blue Microphones Yeti Stereo Microphone';
    await open(tester, [
      room('The operating room at the end of the hallway', 'a'),
    ], reception(names: {'a': long, 'b': long}));
    await tap(tester, find.byType(ListTile));
    await openMicrophones(tester);
    expect(tester.takeException(), isNull);
  });
}
