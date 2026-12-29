import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/analysis/v1/analysis.pb.dart';
import 'package:frontend/generated/cvc/transcription/analysis/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/apikey/v1/apikey.pb.dart';
import 'package:frontend/generated/cvc/transcription/apikey/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/auth/v1/auth.pb.dart';
import 'package:frontend/generated/cvc/transcription/auth/v1/types.pb.dart'
    as auth;
import 'package:frontend/generated/cvc/transcription/microphone/v1/microphone.pb.dart';
import 'package:frontend/generated/cvc/transcription/microphone/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/room/v1/room.pb.dart';
import 'package:frontend/generated/cvc/transcription/room/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/transcription.pb.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/tree/v1/tree.pb.dart';
import 'package:frontend/generated/cvc/transcription/tree/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/user/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/user/v1/user.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/analysis/analysis_page.dart';
import 'package:frontend/home/analysis/tree_menu.dart';
import 'package:frontend/home/page.dart';
import 'package:frontend/session.dart';

import 'admin/microphones/fake_player.dart';

/// Logged in, with details that are sent by the test
class FakeSession extends Session {
  final watches = <StreamController<User>>[];
  int logouts = 0;

  /// First name, last name and alias of every update
  final updates = <(String?, String?, String?)>[];
  final llmContexts = <String>[];
  RequestException? updateError;

  @override
  bool isLoggedIn = true;

  /// For the admin menu, its requests have their own tests
  @override
  Future<T> request<T>(Object call, {required String failure}) async =>
      switch (T) {
        const (GetTreeResponse) => GetTreeResponse(tree: tree),
        const (GetAnalysesResponse) => GetAnalysesResponse(
          analyses: AnalysisList(),
        ),
        const (StartAnalysisResponse) => StartAnalysisResponse(
          analysis: Analysis(uuid: 'n', treeName: 'Heart exam'),
        ),
        const (CreateApiKeyResponse) => CreateApiKeyResponse(
          created: createdApiKey,
        ),
        _ => throw RequestException(failure),
      } as T;

  final tree = Tree(uuid: 't', name: 'Heart exam', ownerUuid: 'me');
  final trees = StreamController<WatchTreesResponse>();
  CreatedApiKey? createdApiKey;

  final microphoneServers = StreamController<WatchMicrophoneServersResponse>();
  final rooms = <StreamController<WatchRoomsResponse>>[];

  /// How many are watching the rooms right now
  int get roomWatches => rooms.where((watch) => watch.hasListener).length;
  final audio = StreamController<StreamAudioResponse>();
  final transcription = StreamController<WatchTranscriptionResponse>();
  final analysis = StreamController<WatchAnalysisResponse>();

  /// For the rooms and microphones in the admin menu
  @override
  Stream<T> watch<T>(Object call) => switch (T) {
    const (StreamAudioResponse) => audio.stream,
    const (WatchRoomsResponse) => _watchRooms(),
    const (WatchTreesResponse) => trees.stream,
    const (WatchApiKeysResponse) => _watchApiKeys(),
    const (GetSessionsResponse) => _watchMySessions(),
    const (WatchAllSessionsResponse) =>
      (allSessions = StreamController()).stream,
    const (WatchTranscriptionResponse) => transcription.stream,
    const (WatchAnalysisResponse) => analysis.stream,
    _ => microphoneServers.stream,
  } as Stream<T>;

  /// There are none, until the test sends them
  Stream<WatchRoomsResponse> _watchRooms() {
    rooms.add(StreamController()..add(WatchRoomsResponse()));
    return rooms.last.stream;
  }

  /// The last time that someone watched them. There are none, until the test sends them.
  StreamController<GetSessionsResponse>? mySessions;
  StreamController<WatchAllSessionsResponse>? allSessions;

  Stream<GetSessionsResponse> _watchMySessions() {
    mySessions = StreamController()..add(GetSessionsResponse());
    return mySessions!.stream;
  }

  final apiKeys = <StreamController<WatchApiKeysResponse>>[];

  /// How many are watching the API keys right now
  int get apiKeyWatches => apiKeys.where((watch) => watch.hasListener).length;

  /// There are none, until the test sends them
  Stream<WatchApiKeysResponse> _watchApiKeys() {
    apiKeys.add(StreamController()..add(WatchApiKeysResponse()));
    return apiKeys.last.stream;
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
    String? llmContext,
  }) async {
    if (llmContext != null) llmContexts.add(llmContext);
    updates.add((firstName, lastName, alias));
    if (updateError case final error?) throw error;
  }

  @override
  String? get host => 'localhost:8081';

  @override
  Stream<WatchMyDetailsResponse> watchMyDetails() {
    watches.add(StreamController<User>());
    return watches.last.stream.map(
      (user) => WatchMyDetailsResponse(details: user, llmContext: 'A vet'),
    );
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

  testWidgets('staff can tell the AI about themselves', (tester) async {
    const button = 'About you, for the AI';
    await openProfile(tester);
    session.watches.single.add(User(privileges: Privileges.GUEST));
    await tester.pumpAndSettle();
    expect(find.text(button), findsNothing);
    session.watches.single.add(User(privileges: Privileges.STAFF));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(button));
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
    await tester.enterText(find.text('A vet'), 'A vet\nfor cats ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(session.llmContexts, ['A vet\nfor cats']);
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

  group('an analysis closes when', () {
    for (final (name, leave) in [
      (
        'they are not staff anymore',
        () => session.watches.single.add(User(privileges: Privileges.GUEST)),
      ),
      ('the session ends', () => session.endSession()),
    ]) {
      for (final isStarted in [false, true]) {
        testWidgets('$name, ${isStarted ? 'started' : 'in the menu'}', (
          tester,
        ) async {
          final stopped = Transcription(
            uuid: 'a',
            state: RecordingState.STOPPED,
          );
          await tester.pumpWidget(
            MaterialApp(home: HomePage(session: session)),
          );
          session.watches.single.add(User(privileges: Privileges.STAFF));
          await tester.pumpAndSettle();
          session.rooms.single.add(
            WatchRoomsResponse(rooms: [Room(transcription: stopped)]),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('View latest transcription'));
          session.transcription.add(
            WatchTranscriptionResponse(
              transcription: stopped,
              newChunks: [TranscriptionChunk(text: 'Hi')],
            ),
          );
          await tester.pump();
          await tester.pumpAndSettle();
          await tester.tap(find.text('Analyze'));
          session.trees.add(
            WatchTreesResponse(
              trees: [session.tree.deepCopy()..questionCount = 1],
            ),
          );
          await tester.pump();
          await tester.pumpAndSettle();
          final open = isStarted
              ? find.byType(AnalysisPage)
              : find.byType(TreeMenu);
          if (isStarted) {
            await tester.tap(find.text('Heart exam'));
            session.analysis.add(WatchAnalysisResponse(analysis: Analysis()));
            await tester.pump();
            await tester.pumpAndSettle();
          }
          expect(open, findsOneWidget);

          leave();
          await tester.pumpAndSettle();
          expect(open, findsNothing);
          expect(find.text('Hi'), findsNothing);
          expect(session.analysis.hasListener, isFalse);
        });
      }
    }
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

  group('API keys', () {
    final key = ApiKey(name: 'Exam 1 button', ownerUsername: 'neo');

    testWidgets(
      'everyone has their own in the profile, only while it is open',
      (tester) async {
        await tester.pumpWidget(MaterialApp(home: HomePage(session: session)));
        session.watches.single.add(User(privileges: Privileges.NONE));
        await tester.pumpAndSettle();
        expect(session.apiKeyWatches, 0);

        await tester.tap(menu('Profile'));
        await tester.pumpAndSettle();
        expect(session.apiKeyWatches, 1);
        expect(find.text('Create API key'), findsOneWidget);
        session.apiKeys.single.add(WatchApiKeysResponse(apiKeys: [key]));
        await tester.pumpAndSettle();
        expect(find.text('Exam 1 button'), findsOneWidget);
        expect(find.textContaining('@neo'), findsNothing);
        // The ones of everyone
        expect(menu('Admin'), findsNothing);
        expect(find.textContaining('every user'), findsNothing);

        await tester.tap(menu('Rooms'));
        await tester.pumpAndSettle();
        expect(session.apiKeyWatches, 0);
      },
    );

    testWidgets('admins have the ones of everyone, until they are not an admin '
        'anymore', (tester) async {
      await tester.pumpWidget(MaterialApp(home: HomePage(session: session)));
      session.watches.single.add(User(privileges: Privileges.ADMIN));
      await tester.pumpAndSettle();
      await tester.tap(menu('Admin'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'API keys'));
      await tester.pumpAndSettle();
      session.apiKeys.single.add(WatchApiKeysResponse(apiKeys: [key]));
      await tester.pumpAndSettle();
      expect(find.textContaining('@neo'), findsOneWidget);
      await tester.tap(find.text('Delete keys of every user'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      session.watches.single.add(User(privileges: Privileges.DOCTOR));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('every user'), findsNothing);
      expect(session.apiKeyWatches, 0);
    });

    testWidgets('a new one is not shown anymore when the session ends', (
      tester,
    ) async {
      session.createdApiKey = CreatedApiKey(details: key, key: 'uuid.secret');
      await openProfile(tester);
      session.watches.single.add(User());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Create API key'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create API key'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(find.text('uuid.secret'), findsOneWidget);
      session.endSession();
      await tester.pumpAndSettle();
      expect(find.text('uuid.secret'), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
    });

    testWidgets('only say once that the server cannot be reached', (
      tester,
    ) async {
      await openProfile(tester);
      session.watches.single.add(User());
      await tester.pumpAndSettle();
      session.apiKeys.single.addError(const GrpcError.unavailable());
      await tester.pump();
      await tester.pump();
      expect(find.text(disconnected), findsOneWidget);
      session.watches.single.addError(const GrpcError.unavailable());
      await tester.pump();
      await tester.pump();
      expect(find.text(disconnected), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  testWidgets(
    'everyone has their own sessions in the profile, only while it is '
    'open',
    (tester) async {
      await tester.pumpWidget(MaterialApp(home: HomePage(session: session)));
      session.watches.single.add(User(privileges: Privileges.NONE));
      await tester.pumpAndSettle();
      expect(session.mySessions, isNull);

      await tester.tap(menu('Profile'));
      await tester.pump();
      session.mySessions!.add(
        GetSessionsResponse(sessions: [auth.Session(device: 'Front desk')]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Front desk'), findsOneWidget);
      expect(session.allSessions, isNull);

      await tester.tap(menu('Rooms'));
      await tester.pumpAndSettle();
      expect(session.mySessions!.hasListener, isFalse);
    },
  );

  testWidgets('admins have the sessions of everyone', (tester) async {
    await tester.pumpWidget(MaterialApp(home: HomePage(session: session)));
    session.watches.single.add(User(privileges: Privileges.ADMIN));
    await tester.pumpAndSettle();
    await tester.tap(menu('Admin'));
    await tester.pumpAndSettle();
    final tab = find.widgetWithText(Tab, 'Sessions');
    await tester.ensureVisible(tab);
    await tester.pumpAndSettle();
    await tester.tap(tab);
    await tester.pump();
    session.allSessions!.add(
      WatchAllSessionsResponse(
        users: [
          auth.UserSessions(
            username: 'neo',
            sessions: [auth.Session(device: 'Front desk')],
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Front desk'), findsOneWidget);

    session.watches.single.add(User(privileges: Privileges.DOCTOR));
    await tester.pumpAndSettle();
    expect(find.text('Front desk'), findsNothing);
    expect(session.allSessions!.hasListener, isFalse);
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

  group('question trees', () {
    void setPrivileges(Privileges privileges) =>
        session.watches.single.add(User(uuid: 'me', privileges: privileges));

    Future<void> open(WidgetTester tester, Privileges privileges) async {
      await openProfile(tester);
      setPrivileges(privileges);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Question trees'));
      await tester.tap(find.text('Question trees'));
      session.trees.add(WatchTreesResponse(trees: [session.tree]));
      // It shows a loading indicator first
      await tester.pump();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Heart exam'));
      await tester.pumpAndSettle();
    }

    final name = find.widgetWithText(TextField, 'Name');

    testWidgets('everyone can see them', (tester) async {
      await open(tester, Privileges.GUEST);
      expect(find.text('Questions'), findsOneWidget);
      expect(name, findsNothing);
    });

    testWidgets('stay open without losing what they typed when they are not '
        'staff anymore', (tester) async {
      await open(tester, Privileges.DOCTOR);
      await tester.enterText(name, 'Eyes');
      setPrivileges(Privileges.GUEST);
      await tester.pumpAndSettle();
      expect(find.text('Eyes'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Unable to save'), findsOneWidget);
      expect(find.text('Eyes'), findsOneWidget);
    });

    testWidgets('close when the session ends, also with changes', (
      tester,
    ) async {
      await open(tester, Privileges.DOCTOR);
      await tester.enterText(name, 'Eyes');
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Leave without saving?'), findsOneWidget);
      session.endSession();
      await tester.pumpAndSettle();
      expect(find.text('Leave without saving?'), findsNothing);
      expect(find.text('Eyes'), findsNothing);
      expect(session.trees.hasListener, isFalse);
      expect(find.byType(HomePage), findsOneWidget);
    });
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
