import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/microphone/v1/microphone.pb.dart';
import 'package:frontend/generated/cvc/transcription/microphone/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/room/v1/room.pb.dart';
import 'package:frontend/generated/cvc/transcription/room/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/transcription.pb.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/user/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/page.dart';
import 'package:frontend/session.dart';

import 'admin/microphones/fake_player.dart';

/// Logged in, with details that are sent by the test
class FakeSession extends Session {
  final watches = <StreamController<User>>[];
  int logouts = 0;

  /// First name, last name and alias of every update
  final updates = <(String?, String?, String?)>[];
  RequestException? updateError;

  @override
  bool isLoggedIn = true;

  /// For the admin menu, its requests have their own tests
  @override
  Future<T> request<T>(Object call, {required String failure}) async =>
      throw RequestException(failure);

  final microphoneServers = StreamController<WatchMicrophoneServersResponse>();
  final rooms = <StreamController<WatchRoomsResponse>>[];

  /// How many are watching the rooms right now
  int get roomWatches => rooms.where((watch) => watch.hasListener).length;
  final audio = StreamController<StreamAudioResponse>();
  final transcription = StreamController<WatchTranscriptionResponse>();

  /// For the rooms and microphones in the admin menu
  @override
  Stream<T> watch<T>(Object call) => switch (T) {
    const (StreamAudioResponse) => audio.stream,
    const (WatchRoomsResponse) => _watchRooms(),
    const (WatchTranscriptionResponse) => transcription.stream,
    _ => microphoneServers.stream,
  } as Stream<T>;

  /// There are none, until the test sends them
  Stream<WatchRoomsResponse> _watchRooms() {
    rooms.add(StreamController()..add(WatchRoomsResponse()));
    return rooms.last.stream;
  }

  void endSession() {
    isLoggedIn = false;
    notifyListeners();
  }

  @override
  Future<void> updateMyDetails({
    String? firstName,
    String? lastName,
    String? alias,
  }) async {
    updates.add((firstName, lastName, alias));
    if (updateError case final error?) throw error;
  }

  @override
  String? get host => 'localhost:8081';

  @override
  Stream<User> watchMyDetails() {
    watches.add(StreamController<User>());
    return watches.last.stream;
  }

  @override
  Future<void> logout() async => logouts++;
}

const disconnected = 'Unable to reach the server. Trying again…';

void main() {
  late FakeSession session;
  setUp(() => session = FakeSession());

  Finder menu(String label) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );
  final logoutButton = find.text('Log out');

  Future<void> openProfile(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: HomePage(session: session)));
    await tester.tap(menu('Profile'));
    // Not pumpAndSettle, the loading indicator never settles
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('starts on the rooms, without a log out button', (tester) async {
    await tester.pumpWidget(MaterialApp(home: HomePage(session: session)));
    expect(menu('Transcriptions'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Rooms'), findsOneWidget);
    expect(logoutButton, findsNothing);
    expect(find.byIcon(Icons.logout), findsNothing);
  });

  testWidgets('profile shows the details and updates them', (tester) async {
    await openProfile(tester);
    expect(find.widgetWithText(AppBar, 'Profile'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    session.watches.single.add(
      User(
        username: 'neo',
        firstName: 'Thomas',
        lastName: 'Anderson',
        alias: 'The One',
        userCode: 42,
        privileges: Privileges.DOCTOR,
      ),
    );
    await tester.pumpAndSettle();
    for (final text in [
      'TA',
      'Thomas Anderson',
      '@neo',
      'The One',
      '42',
      'Doctor',
      'localhost:8081',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }

    // Without the optional ones
    session.watches.single.add(User(firstName: 'Neo', lastName: 'Anderson'));
    await tester.pumpAndSettle();
    expect(find.text('Neo Anderson'), findsOneWidget);
    expect(find.text('Alias'), findsNothing);
    expect(find.text('Not set'), findsOneWidget);
  });

  testWidgets('tries again when the connection is lost', (tester) async {
    await openProfile(tester);
    session.watches.single.add(User(firstName: 'Neo', lastName: 'Anderson'));
    await tester.pumpAndSettle();

    session.watches.single.addError(const GrpcError.unavailable());
    await tester.pump();
    await tester.pump();
    expect(find.text(disconnected), findsOneWidget);
    // Still shows what it had
    expect(find.text('Neo Anderson'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    expect(session.watches, hasLength(2));
    session.watches.last.add(User(firstName: 'Thomas', lastName: 'Anderson'));
    await tester.pumpAndSettle();
    expect(find.text(disconnected), findsNothing);
    expect(find.text('Thomas Anderson'), findsOneWidget);
  });

  testWidgets('can log out before the details are there', (tester) async {
    await openProfile(tester);
    await tester.tap(logoutButton);
    await tester.pump();
    expect(session.logouts, 1);
  });

  testWidgets('only admins have the admin menu', (tester) async {
    await openProfile(tester);
    expect(menu('Admin'), findsNothing);
    session.watches.single.add(User(privileges: Privileges.DOCTOR));
    await tester.pumpAndSettle();
    expect(menu('Admin'), findsNothing);

    session.watches.single.add(User(privileges: Privileges.ADMIN));
    await tester.pumpAndSettle();
    // Stays on the same page
    expect(find.widgetWithText(AppBar, 'Profile'), findsOneWidget);
    await tester.tap(menu('Admin'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Admin'), findsOneWidget);
    expect(find.text('Unable to search'), findsOneWidget);

    // Not an admin anymore
    session.watches.single.add(User(privileges: Privileges.DOCTOR));
    await tester.pumpAndSettle();
    expect(menu('Admin'), findsNothing);
    expect(find.widgetWithText(AppBar, 'Rooms'), findsOneWidget);
  });

  testWidgets('only staff and higher can see rooms and transcriptions', (
    tester,
  ) async {
    const refused = 'Only staff, doctors, and admins can see this';
    await tester.pumpWidget(MaterialApp(home: HomePage(session: session)));
    session.watches.single.add(User(privileges: Privileges.GUEST));
    await tester.pumpAndSettle();
    expect(find.text(refused), findsOneWidget);
    expect(session.roomWatches, 0);

    session.watches.single.add(User(privileges: Privileges.STAFF));
    await tester.pumpAndSettle();
    session.rooms.single.add(
      WatchRoomsResponse(
        rooms: [
          Room(
            name: 'Exam 1',
            transcription: Transcription(uuid: 'a'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('View transcription'));
    await tester.pump(const Duration(seconds: 1));
    session.transcription.add(
      WatchTranscriptionResponse(newChunks: [TranscriptionChunk(text: 'Hi')]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hi'), findsOneWidget);

    // Not staff anymore
    session.watches.single.add(User(privileges: Privileges.GUEST));
    await tester.pumpAndSettle();
    expect(find.text('Hi'), findsNothing);
    expect(find.text(refused), findsOneWidget);
    expect(session.roomWatches, 0);
    expect(session.transcription.hasListener, isFalse);
  });

  testWidgets('admins only watch the microphones while their tab is open', (
    tester,
  ) async {
    session.microphoneServers.add(WatchMicrophoneServersResponse());
    await tester.pumpWidget(MaterialApp(home: HomePage(session: session)));
    session.watches.single.add(User(privileges: Privileges.ADMIN));
    await tester.pumpAndSettle();
    await tester.tap(menu('Admin'));
    await tester.pumpAndSettle();
    // The one of the menu
    expect(session.roomWatches, 1);
    await tester.tap(find.widgetWithText(Tab, 'Rooms'));
    await tester.pump();
    session.rooms.last.add(WatchRoomsResponse(rooms: [Room(name: 'Exam 1')]));
    await tester.pumpAndSettle();
    expect(find.text('Exam 1'), findsOneWidget);

    await tester.tap(find.text('Users'));
    await tester.pumpAndSettle();
    expect(session.roomWatches, 1);
    expect(session.microphoneServers.hasListener, isFalse);
  });

  group('listening to a microphone stops when', () {
    late FakePlayer player;
    setUp(() => player = FakePlayer());

    Future<void> listen(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ListenableBuilder(
            listenable: session,
            builder: (context, _) => session.isLoggedIn
                ? HomePage(session: session, makePlayer: () => player)
                : const Text('Login page'),
          ),
        ),
      );
      session.watches.single.add(User(privileges: Privileges.ADMIN));
      session.microphoneServers.add(
        WatchMicrophoneServersResponse(
          microphoneServers: [
            MicrophoneServer(
              online: true,
              microphones: [Microphone(name: 'Yeti')],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(menu('Admin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Microphones'));
      await tester.pumpAndSettle();
      expect(find.text('Search for users'), findsNothing);
      await tester.tap(find.text('Listen'));
      await tester.pumpAndSettle();
      expect(find.text('Listening to Yeti'), findsOneWidget);
      expect(player.isOpen, isTrue);
      expect(session.audio.hasListener, isTrue);
    }

    for (final (name, leave) in <(String, Future<void> Function(WidgetTester))>[
      ('another tab is opened', (tester) => tester.tap(find.text('Users'))),
      ('another menu is opened', (tester) => tester.tap(menu('Profile'))),
      (
        'they are not an admin anymore',
        (tester) async =>
            session.watches.single.add(User(privileges: Privileges.STAFF)),
      ),
      ('the session ends', (tester) async => session.endSession()),
      ('the page is gone', (tester) => tester.pumpWidget(const SizedBox())),
    ]) {
      testWidgets(name, (tester) async {
        await listen(tester);
        await leave(tester);
        // Right away, not after an animation
        await tester.pump();
        await tester.pump();
        expect(player.isOpen, isFalse);
        expect(session.audio.hasListener, isFalse);
        expect(session.microphoneServers.hasListener, isFalse);
        await tester.pumpAndSettle();
        expect(find.text('Listening to Yeti'), findsNothing);
      });
    }
  });

  group('edit profile', () {
    final dialog = find.byType(AlertDialog);
    Finder input(String label) => find.widgetWithText(TextFormField, label);

    Future<void> openDialog(WidgetTester tester) async {
      await openProfile(tester);
      expect(find.text('Edit profile'), findsNothing);
      session.watches.single.add(
        User(firstName: 'Thomas', lastName: 'Anderson', alias: 'Neo'),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit profile'));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    testWidgets('only sends what was edited', (tester) async {
      await openDialog(tester);
      await tester.enterText(input('First name'), ' Tom ');
      await tester.enterText(input('Alias (optional)'), '');
      await save(tester);
      expect(session.updates, [('Tom', null, '')]);
      expect(dialog, findsNothing);

      // The page only changes once the server sends the new details
      expect(find.text('Thomas Anderson'), findsOneWidget);
      session.watches.single.add(User(firstName: 'Tom', lastName: 'Anderson'));
      await tester.pumpAndSettle();
      expect(find.text('Tom Anderson'), findsOneWidget);
    });

    testWidgets('sends nothing if nothing was edited', (tester) async {
      await openDialog(tester);
      await save(tester);
      expect(session.updates, isEmpty);
      expect(dialog, findsNothing);
    });

    testWidgets('cancel sends nothing', (tester) async {
      await openDialog(tester);
      await tester.enterText(input('First name'), 'Tom');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(session.updates, isEmpty);
      expect(dialog, findsNothing);
    });

    testWidgets('problems show on their input until it is edited', (
      tester,
    ) async {
      await openDialog(tester);
      session.updateError = RequestException(
        'all of them',
        problems: [
          Problem(field_3: Field.FIRST_NAME, message: 'Required'),
          Problem(field_3: Field.ALIAS, message: 'Too long'),
          Problem(message: 'Server error'),
        ],
      );
      Finder errorIn(String label, String message) =>
          find.descendant(of: input(label), matching: find.text(message));

      await tester.enterText(input('First name'), '');
      await save(tester);
      expect(dialog, findsOneWidget);
      expect(errorIn('First name', 'Required'), findsOneWidget);
      expect(errorIn('Alias (optional)', 'Too long'), findsOneWidget);
      expect(find.text('Server error'), findsOneWidget);

      await tester.enterText(input('First name'), 'Tom');
      await tester.pumpAndSettle();
      expect(find.text('Required'), findsNothing);
      expect(find.text('Too long'), findsOneWidget);

      session.updateError = null;
      await save(tester);
      expect(session.updates.last, ('Tom', null, null));
      expect(dialog, findsNothing);
    });

    testWidgets('closes when the session ends', (tester) async {
      await openDialog(tester);
      session.endSession();
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      // Only the dialog, not the page behind it
      expect(find.byType(HomePage), findsOneWidget);
    });
  });

  testWidgets('stops watching when the page is gone', (tester) async {
    await openProfile(tester);
    expect(session.watches.single.hasListener, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(session.watches.single.hasListener, isFalse);
  });
}
