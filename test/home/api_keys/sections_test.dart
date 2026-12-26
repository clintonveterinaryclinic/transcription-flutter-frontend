import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/apikey/v1/types.pb.dart';
import 'package:frontend/home/admin/api_keys/section.dart';
import 'package:frontend/home/profile/api_keys.dart';
import 'package:frontend/session.dart';

import 'fake_api_keys.dart';

/// What the section in the profile and the one of the admins both do
void main() {
  for (final isForEveryone in [false, true]) {
    group(isForEveryone ? 'of everyone' : 'of yourself', () {
      late FakeApiKeys requests;
      late DateTime now;
      setUp(() {
        requests = isForEveryone ? FakeApiKeys.everyone() : FakeApiKeys.mine();
        now = DateTime(2026, 12, 26, 12);
      });

      Future<void> open(WidgetTester tester, [List<ApiKey>? all]) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: isForEveryone
                  ? ApiKeysSection(requests: requests, now: () => now)
                  : SingleChildScrollView(
                      child: MyApiKeys(requests: requests, now: () => now),
                    ),
            ),
          ),
        );
        if (all == null) return tester.pump();
        requests.watches.single.add(all);
        // It shows a loading indicator first
        await tester.pump();
        await tester.pumpAndSettle();
      }

      Future<void> tap(WidgetTester tester, Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      String details(WidgetTester tester, String uuid) {
        final tile = tester.widget<ListTile>(find.byKey(ValueKey(uuid)));
        return (tile.subtitle! as Text).data!;
      }

      bool isEnabled(WidgetTester tester, String text) => tester
          .widget<ButtonStyleButton>(
            find.ancestor(
              of: find.text(text),
              matching: find.bySubtype<ButtonStyleButton>(),
            ),
          )
          .enabled;

      final dialog = find.byType(AlertDialog);
      Finder inDialog(String text) =>
          find.descendant(of: dialog, matching: find.textContaining(text));
      final all = isForEveryone ? 'keys of every user' : 'all';

      testWidgets('shows the details', (tester) async {
        await open(tester, [
          apiKey('a', name: 'Exam 1 button', description: 'On the wall'),
          apiKey(
            'b',
            state: ApiKeyState.PAUSED,
            expires: DateTime(2027, 1, 5, 9),
            owner: 'trinity',
          ),
          apiKey(
            'c',
            state: ApiKeyState.PAUSED,
            expires: DateTime(2026, 12, 26, 11),
          ),
        ]);
        const created = 'Created Dec 25, 2026, 3:30 PM';
        String owner(String name) => isForEveryone ? '@$name\n' : '';
        expect(find.text('Exam 1 button'), findsOneWidget);
        expect(
          details(tester, 'a'),
          '${owner('neo')}On the wall\nActive\nNever expires\n$created',
        );
        expect(
          details(tester, 'b'),
          '${owner('trinity')}Paused\nExpires Jan 5, 2027, 9:00 AM\n$created',
        );
        expect(
          details(tester, 'c'),
          '${owner('neo')}Expired Dec 26, 2026, 11:00 AM\n$created',
        );
      });

      testWidgets('expires while it is open', (tester) async {
        await open(tester, [
          apiKey('a', expires: DateTime(2026, 12, 26, 12, 0, 10)),
          apiKey('b'),
        ]);
        now = DateTime(2026, 12, 26, 12, 0, 9);
        await tester.pump(const Duration(seconds: 9));
        await tester.pump();
        expect(details(tester, 'a'), contains('Active'));
        expect(find.byTooltip('Pause'), findsNWidgets(2));

        now = DateTime(2026, 12, 26, 12, 0, 10);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(
          details(tester, 'a'),
          contains('Expired Dec 26, 2026, 12:00 PM'),
        );
        expect(details(tester, 'b'), contains('Active'));
        // Only the other one can still be paused
        expect(find.byTooltip('Pause'), findsOneWidget);
        expect(find.byTooltip('Delete'), findsNWidgets(2));
      });

      testWidgets('pauses and resumes one without asking', (tester) async {
        await open(tester, [apiKey('a')]);
        requests.wait = Completer();
        await tap(tester, find.byTooltip('Pause'));
        // Not twice
        await tap(tester, find.byTooltip('Pause'));
        requests.wait!.complete();
        await tester.pumpAndSettle();
        expect(find.text('The API key is paused'), findsOneWidget);
        // Only the server changes the list
        expect(details(tester, 'a'), contains('Active'));

        requests.watches.single.add([apiKey('a', state: ApiKeyState.PAUSED)]);
        await tester.pump();
        await tester.pumpAndSettle();
        await tap(tester, find.byTooltip('Resume'));
        expect(requests.requests, [('pause', 'a'), ('resume', 'a')]);
      });

      testWidgets('asks before deleting one, and shows problems', (
        tester,
      ) async {
        await open(tester, [apiKey('a', name: 'Exam 1 button')]);
        await tap(tester, find.byTooltip('Delete'));
        expect(inDialog('Exam 1 button'), findsOneWidget);
        expect(inDialog('stop working right away'), findsOneWidget);
        expect(inDialog('can\'t be undone'), findsOneWidget);
        expect(inDialog('@neo'), isForEveryone ? findsOneWidget : findsNothing);
        await tap(tester, find.text('Cancel'));
        expect(requests.requests, isEmpty);

        requests.error = const RequestException('API key not found');
        await tap(tester, find.byTooltip('Delete'));
        await tap(tester, find.text('Delete'));
        expect(requests.requests, [('delete', 'a')]);
        expect(find.text('API key not found'), findsOneWidget);
      });

      for (final (action, undone) in [('Pause', false), ('Delete', true)]) {
        testWidgets('asks before: $action all', (tester) async {
          await open(tester, [apiKey('a')]);
          await tap(tester, find.text('$action $all'));
          expect(inDialog('stop working right away'), findsOneWidget);
          expect(
            inDialog('can\'t be undone'),
            undone ? findsOneWidget : findsNothing,
          );
          // So admins know that it's not only for their own ones
          for (final text in ['of every user?', 'your own']) {
            expect(
              inDialog(text),
              isForEveryone ? findsOneWidget : findsNothing,
            );
          }
          await tap(tester, find.text('Cancel'));
          expect(requests.requests, isEmpty);

          await tap(tester, find.text('$action $all'));
          requests.wait = Completer();
          await tap(tester, inDialog('$action all').last);
          expect(requests.requests, ['${action.toLowerCase()} all']);
          expect(isEnabled(tester, '$action $all'), isFalse);
          requests.wait!.complete();
          await tester.pumpAndSettle();
          expect(isEnabled(tester, '$action $all'), isTrue);
          expect(find.byType(SnackBar), findsOneWidget);
        });
      }

      testWidgets('can only pause all if there is one that is not paused', (
        tester,
      ) async {
        await open(tester, [apiKey('a', state: ApiKeyState.PAUSED)]);
        expect(isEnabled(tester, 'Pause $all'), isFalse);
        expect(isEnabled(tester, 'Delete $all'), isTrue);
        requests.watches.single.add([]);
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.text('Pause $all'), findsNothing);
        expect(find.text('Delete $all'), findsNothing);
      });

      testWidgets('says what they are for if there are none', (tester) async {
        await open(tester, []);
        expect(find.textContaining('without logging in'), findsOneWidget);
      });

      testWidgets('tries again when the connection is lost', (tester) async {
        const disconnected = 'Unable to reach the server. Trying again…';
        await open(tester);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        requests.watches.single.addError(const GrpcError.unavailable());
        await tester.pump();
        await tester.pump();
        expect(find.text(disconnected), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        await tester.pump(const Duration(seconds: 5));
        requests.watches.last.add([apiKey('a')]);
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.text(disconnected), findsNothing);
        expect(find.text('Key a'), findsOneWidget);

        // Still shows what it had
        requests.watches.last.close();
        await tester.pump();
        await tester.pump();
        expect(find.text(disconnected), findsOneWidget);
        expect(find.text('Key a'), findsOneWidget);
      });

      testWidgets('fits on a small phone', (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await open(tester, [
          apiKey(
            'a',
            name: 'The button at the end of the hallway ' * 2,
            description: 'Averyveryverylongwordwithoutanyspaces' * 3,
            expires: DateTime(2027),
            owner: 'someone_with_a_long_username',
          ),
        ]);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Delete $all'));
        await tap(tester, find.text('Delete $all'));
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('admins can not create one for someone else', (tester) async {
    final requests = FakeApiKeys.everyone();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ApiKeysSection(requests: requests)),
      ),
    );
    requests.watches.single.add([apiKey('a')]);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.textContaining('Create API key'), findsNothing);
  });
}
