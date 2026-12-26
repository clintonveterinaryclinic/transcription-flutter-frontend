import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/profile/api_keys.dart';
import 'package:frontend/session.dart';

import 'fake_api_keys.dart';

void main() {
  final now = DateTime(2026, 12, 26, 12);
  late FakeApiKeys requests;
  setUp(() => requests = FakeApiKeys.mine());

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder input(String label) => find.widgetWithText(TextFormField, label);
  final expires = find.byType(DropdownButtonFormField<String>);
  final dialog = find.byType(AlertDialog);

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MyApiKeys(requests: requests, now: () => now),
        ),
      ),
    );
    requests.watches.single.add([]);
    await tester.pump();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Create API key'));
  }

  Future<void> pick(WidgetTester tester, String choice) async {
    await tap(tester, expires);
    await tester.tap(find.text(choice).last);
    await tester.pumpAndSettle();
  }

  Future<void> create(WidgetTester tester) => tap(tester, find.text('Create'));

  int inDays(int days) => seconds(now.add(Duration(days: days))).toInt();

  testWidgets('expires in 90 days if they do not pick something else', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('90 days'), findsOneWidget);
    await tester.enterText(input('Name'), ' Exam 1 button ');
    await create(tester);
    expect(requests.requests, [
      ('create', 'Exam 1 button', null, inDays(90), false),
    ]);
  });

  for (final (choice, expiration, never) in [
    ('30 days', inDays(30), false),
    ('1 year', inDays(365), false),
    ('Never', null, true),
  ]) {
    testWidgets('expires: $choice', (tester) async {
      await open(tester);
      await tester.enterText(input('Name'), 'Door');
      await tester.enterText(input('Description (optional)'), 'Exam 1\nleft');
      await pick(tester, choice);
      await create(tester);
      expect(requests.requests, [
        ('create', 'Door', 'Exam 1\nleft', expiration, never),
      ]);
    });
  }

  testWidgets('works until the end of the date they pick', (tester) async {
    await open(tester);
    await tester.enterText(input('Name'), 'Door');
    await pick(tester, 'Until a date');
    // It starts in 30 days
    await tap(tester, find.text('28'));
    await tap(tester, find.text('OK'));
    expect(find.text('Thu, Jan 28'), findsOneWidget);
    await create(tester);
    expect(requests.requests, [
      (
        'create',
        'Door',
        null,
        seconds(DateTime(2027, 1, 28, 23, 59, 59)).toInt(),
        false,
      ),
    ]);
  });

  testWidgets('the server says that the date is missing', (tester) async {
    await open(tester);
    await tester.enterText(input('Name'), 'Door');
    await pick(tester, 'Until a date');
    await tap(tester, find.text('Cancel').last);
    expect(find.text('Pick a date'), findsOneWidget);
    requests.error = RequestException(
      'Required',
      problems: [Problem(field_3: Field.EXPIRATION, message: 'Required')],
    );
    await create(tester);
    expect(requests.requests, [('create', 'Door', null, null, false)]);
    final error = find.descendant(of: expires, matching: find.text('Required'));
    expect(error, findsOneWidget);
    await pick(tester, '30 days');
    expect(error, findsNothing);
    expect(find.text('Pick a date'), findsNothing);
  });

  testWidgets('shows problems next to the input, and stays open', (
    tester,
  ) async {
    await open(tester);
    requests.error = RequestException(
      'all of them',
      problems: [
        Problem(field_3: Field.NAME, message: 'Name required'),
        Problem(field_3: Field.DESCRIPTION, message: 'Too long'),
        Problem(message: 'You already have 5'),
      ],
    );
    await create(tester);
    expect(requests.requests.single, ('create', '', null, inDays(90), false));
    for (final (label, message) in [
      ('Name', 'Name required'),
      ('Description (optional)', 'Too long'),
    ]) {
      expect(
        find.descendant(of: input(label), matching: find.text(message)),
        findsOneWidget,
      );
    }
    expect(find.text('You already have 5'), findsOneWidget);
    expect(find.text(secret), findsNothing);
  });

  testWidgets('canceling creates nothing', (tester) async {
    await open(tester);
    await tester.enterText(input('Name'), 'Door');
    await tap(tester, find.text('Cancel'));
    expect(requests.requests, isEmpty);
    expect(dialog, findsNothing);
  });

  testWidgets('shows the key once, and does not close by accident', (
    tester,
  ) async {
    final logged = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => logged.add(message);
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
    await open(tester);
    await tester.enterText(input('Name'), 'Door');
    await create(tester);
    expect(find.text('API key for Door'), findsOneWidget);
    expect(find.text(secret), findsOneWidget);
    expect(find.textContaining('can\'t be shown again'), findsOneWidget);
    expect(find.textContaining('secret like a password'), findsOneWidget);

    // Next to it, Escape, and the back button of a phone
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(secret), findsOneWidget);

    await tap(tester, find.text('Copy key'));
    expect(copied, secret);
    expect(find.text('Copied'), findsOneWidget);

    await tap(tester, find.text('Close'));
    expect(dialog, findsNothing);
    // Also not in the list
    requests.watches.single.add([apiKey('a', name: 'Door')]);
    await tester.pumpAndSettle();
    expect(find.text('Door'), findsOneWidget);
    expect(find.textContaining(secret), findsNothing);
    debugPrint = print;
    expect(logged.where((line) => line!.contains(secret)), isEmpty);
  });

  testWidgets('fits on a small phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    await pick(tester, 'Until a date');
    await tap(tester, find.text('OK'));
    expect(tester.takeException(), isNull);
    await create(tester);
    expect(find.text(secret), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
