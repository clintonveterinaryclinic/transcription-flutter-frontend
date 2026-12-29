import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/auth/v1/types.pb.dart'
    as auth;
import 'package:frontend/home/admin/sessions/section.dart';
import 'package:frontend/home/profile/sessions.dart';
import 'package:frontend/home/sessions/sessions.dart';
import 'package:frontend/session.dart';

/// The sessions are sent by the test
mixin Fake<T> {
  final watches = <StreamController<List<T>>>[];
  final requests = <String>[];
  RequestException? error;

  /// The requests wait for it, if there is one
  Completer<void>? wait;

  Stream<List<T>> watch() {
    watches.add(StreamController());
    return watches.last.stream;
  }

  Future<void> answer(String request) async {
    requests.add(request);
    await wait?.future;
    if (error case final error?) throw error;
  }
}

class FakeMine extends MySessions with Fake<auth.Session> {
  FakeMine() : super(Session());

  @override
  Future<void> logout(String uuid) => answer(uuid);

  @override
  Future<void> logoutEverywhere() => answer('everywhere');
}

class FakeAdmin extends SessionAdmin with Fake<auth.UserSessions> {
  FakeAdmin() : super(Session());

  @override
  Future<void> logout(String userUuid, String sessionUuid) =>
      answer('$userUuid $sessionUuid');

  @override
  Future<void> logoutUser(String userUuid) => answer(userUuid);
}

auth.Session session(String uuid, {String? device, bool isThis = false}) =>
    auth.Session(
      uuid: uuid,
      device: device ?? 'Device $uuid',
      expiration: Int64(DateTime(2027, 1, 5, 9).millisecondsSinceEpoch ~/ 1000),
      isThisSession: isThis,
    );

void main() {
  Future<void> open(WidgetTester tester, Widget body) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: body)));
    await tester.pump();
  }

  Future<void> send<T>(WidgetTester tester, Fake<T> fake, List<T> all) async {
    fake.watches.last.add(all);
    // It shows a loading indicator first
    await tester.pump();
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder tile(String uuid) => find.byKey(ValueKey(uuid));
  Finder logoutOf(String uuid) =>
      find.descendant(of: tile(uuid), matching: find.byType(IconButton));
  Finder inDialog(String text) => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.textContaining(text),
  );
  final yes = find.widgetWithText(FilledButton, 'Log out');
  bool isEnabled(WidgetTester tester, Finder finder) =>
      tester.widget<IconButton>(finder).onPressed != null;
  const disconnected = 'Unable to reach the server. Trying again…';

  group('your own', () {
    late FakeMine mine;
    setUp(() => mine = FakeMine());
    Future<void> openMine(WidgetTester tester, List<auth.Session> all) async {
      await open(
        tester,
        SingleChildScrollView(child: MySessionsSection(requests: mine)),
      );
      await send(tester, mine, all);
    }

    testWidgets('show the device, and which one is this one', (tester) async {
      await openMine(tester, [
        session('a', device: 'Android'),
        session('b', device: 'Front desk', isThis: true),
        session('c', device: ''),
      ]);
      String details(String uuid) =>
          (tester.widget<ListTile>(tile(uuid)).subtitle! as Text).data!;
      expect(find.text('Android'), findsOneWidget);
      expect(find.text('Unknown device'), findsOneWidget);
      expect(find.byIcon(Icons.smartphone), findsOneWidget);
      expect(details('a'), 'Expires Jan 5, 2027, 9:00 AM');
      expect(details('b'), 'This device\nExpires Jan 5, 2027, 9:00 AM');
      // That's what the button of the profile is for
      expect(logoutOf('a'), findsOneWidget);
      expect(logoutOf('b'), findsNothing);
    });

    testWidgets('can be logged out one by one, after asking', (tester) async {
      await openMine(tester, [session('a'), session('b', isThis: true)]);
      await tap(tester, logoutOf('a'));
      expect(inDialog('Device a'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect(mine.requests, isEmpty);

      await tap(tester, logoutOf('a'));
      mine.wait = Completer();
      await tap(tester, yes);
      expect(mine.requests, ['a']);
      expect(isEnabled(tester, logoutOf('a')), isFalse);
      mine.wait!.complete();
      await tester.pumpAndSettle();
      expect(find.text('The device was logged out'), findsOneWidget);
      // Only the server changes the list
      expect(tile('a'), findsOneWidget);
      await send(tester, mine, [session('b', isThis: true)]);
      expect(tile('a'), findsNothing);
    });

    testWidgets('can be logged out everywhere, if there are others', (
      tester,
    ) async {
      final everywhere = find.widgetWithText(
        OutlinedButton,
        'Log out everywhere',
      );
      await openMine(tester, [session('b', isThis: true)]);
      expect(everywhere, findsNothing);
      await send(tester, mine, [session('a'), session('b', isThis: true)]);
      await tap(tester, everywhere);
      expect(inDialog('also on this one'), findsOneWidget);
      mine.error = const RequestException('It did not work');
      await tap(tester, yes);
      expect(mine.requests, ['everywhere']);
      expect(find.text('It did not work'), findsOneWidget);
    });

    testWidgets('try again when the connection is lost', (tester) async {
      await openMine(tester, [session('a')]);
      mine.watches.last.addError(const GrpcError.unavailable());
      await tester.pump();
      await tester.pump();
      expect(find.text(disconnected), findsOneWidget);
      expect(tile('a'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await send(tester, mine, [session('c')]);
      expect(find.text(disconnected), findsNothing);
      expect(tile('c'), findsOneWidget);
    });
  });

  group('of everyone', () {
    late FakeAdmin admin;
    setUp(() => admin = FakeAdmin());
    final users = [
      auth.UserSessions(
        userUuid: 'u1',
        username: 'neo',
        firstName: 'Thomas',
        lastName: 'Anderson',
        sessions: [session('a'), session('b', isThis: true)],
      ),
      auth.UserSessions(
        userUuid: 'u2',
        username: 'trinity',
        sessions: [session('c')],
      ),
    ];
    Future<void> openAll(WidgetTester tester) async {
      await open(tester, SessionsSection(admin: admin));
      await send(tester, admin, users);
    }

    Finder everywhere(String userUuid) => find.descendant(
      of: tile(userUuid),
      matching: find.text('Log out everywhere'),
    );

    testWidgets('are below the header of their user', (tester) async {
      await openAll(tester);
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      final neo = find.textContaining('Thomas Anderson  @neo');
      final trinity = find.textContaining('@trinity');
      final order = [neo, tile('a'), tile('b'), trinity, tile('c')];
      expect([
        for (final finder in order) top(finder),
      ], [for (final finder in order) top(finder)]..sort());
      expect(logoutOf('b'), findsNothing);
      expect(find.text('Log out everywhere'), findsNWidgets(2));
    });

    testWidgets('can be logged out one by one, after asking', (tester) async {
      await openAll(tester);
      await tap(tester, logoutOf('c'));
      expect(inDialog('Device c of @trinity'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect(admin.requests, isEmpty);
      await tap(tester, logoutOf('c'));
      await tap(tester, yes);
      expect(admin.requests, ['u2 c']);
      expect(find.text('The device was logged out'), findsOneWidget);
    });

    testWidgets('can be logged out for a whole user', (tester) async {
      await openAll(tester);
      await tap(tester, everywhere('u2'));
      expect(inDialog('@trinity everywhere?'), findsOneWidget);
      expect(inDialog('That\'s you'), findsNothing);
      admin.wait = Completer();
      await tap(tester, yes);
      expect(admin.requests, ['u2']);
      expect(isEnabled(tester, logoutOf('c')), isFalse);
      expect(isEnabled(tester, logoutOf('a')), isTrue);
      admin.wait!.complete();
      await tester.pumpAndSettle();
      expect(isEnabled(tester, logoutOf('c')), isTrue);

      // So nobody logs out themselves by accident
      await tap(tester, everywhere('u1'));
      expect(inDialog('That\'s you'), findsOneWidget);
      admin.error = const RequestException('User not found');
      await tap(tester, yes);
      expect(find.text('User not found'), findsOneWidget);
    });

    testWidgets('try again when the connection is lost', (tester) async {
      await open(tester, SessionsSection(admin: admin));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      admin.watches.last.addError(const GrpcError.unavailable());
      await tester.pump();
      await tester.pump();
      expect(find.text(disconnected), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await send(tester, admin, users);
      expect(find.text(disconnected), findsNothing);
      expect(tile('a'), findsOneWidget);
    });

    testWidgets('fit on a small phone', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, SessionsSection(admin: admin));
      await send(tester, admin, [
        auth.UserSessions(
          userUuid: 'u',
          username: 'someone_with_a_long_username_without_spaces',
          firstName: 'Averyveryverylongname' * 3,
          lastName: 'Last',
          sessions: [session('a', device: 'averyverylonghostname' * 4)],
        ),
      ]);
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Log out everywhere'));
      expect(tester.takeException(), isNull);
    });
  });
}
