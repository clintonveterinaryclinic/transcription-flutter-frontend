import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/main.dart';
import 'package:frontend/session.dart';

/// Records logins instead of sending them to a server
class FakeSession extends Session {
  final logins = <(String, String?, int?, String)>[];
  RequestException? error;

  @override
  Future<void> login({
    required String host,
    String? username,
    int? userCode,
    required String password,
  }) async {
    logins.add((host, username, userCode, password));
    if (error case final error?) throw error;
  }
}

const usernameError = 'Enter a username or user code';
const passwordError = 'Enter your password';
const hostError = 'Enter the server to log in to';

void main() {
  late FakeSession session;
  setUp(() => session = FakeSession());

  final host = find.widgetWithText(TextFormField, 'Server');
  final username = find.widgetWithText(TextFormField, 'Username');
  final userCode = find.widgetWithText(TextFormField, 'User code');
  final password = find.widgetWithText(TextFormField, 'Password');
  final loginButton = find.widgetWithText(FilledButton, 'Log in');

  bool isEnabled(WidgetTester tester, Finder field) =>
      tester.widget<TextFormField>(field).enabled;

  testWidgets('filling in the username or user code disables the other', (
    tester,
  ) async {
    await tester.pumpWidget(TranscriptionApp(session: session));
    expect(isEnabled(tester, username), isTrue);
    expect(isEnabled(tester, userCode), isTrue);

    await tester.enterText(username, 'alex');
    await tester.pump();
    expect(isEnabled(tester, userCode), isFalse);

    await tester.enterText(username, '');
    await tester.pump();
    await tester.enterText(userCode, '42');
    await tester.pump();
    expect(isEnabled(tester, username), isFalse);
    expect(isEnabled(tester, userCode), isTrue);
  });

  testWidgets('errors show after submitting and clear once fixed', (
    tester,
  ) async {
    await tester.pumpWidget(TranscriptionApp(session: session));
    expect(find.text(usernameError), findsNothing);

    await tester.tap(loginButton);
    await tester.pumpAndSettle();
    expect(find.text(usernameError), findsOneWidget);
    expect(find.text(passwordError), findsOneWidget);

    expect(find.text(hostError), findsOneWidget);
    expect(session.logins, isEmpty);

    await tester.enterText(host, 'localhost');
    await tester.enterText(userCode, '42');
    await tester.enterText(password, 'password');
    await tester.pumpAndSettle();
    expect(find.text(usernameError), findsNothing);
    expect(find.text(passwordError), findsNothing);
    expect(find.text(hostError), findsNothing);
  });

  testWidgets('user code only accepts digits', (tester) async {
    await tester.pumpWidget(TranscriptionApp(session: session));
    await tester.enterText(userCode, '4a-2');
    await tester.pump();
    expect(find.text('42'), findsOneWidget);
  });

  testWidgets('password is hidden', (tester) async {
    await tester.pumpWidget(TranscriptionApp(session: session));
    final field = tester.widget<TextField>(
      find.descendant(of: password, matching: find.byType(TextField)),
    );
    expect(field.obscureText, isTrue);
  });

  testWidgets('logs in with only the username or the user code', (
    tester,
  ) async {
    await tester.pumpWidget(TranscriptionApp(session: session));
    await tester.enterText(host, ' localhost:8081 ');
    await tester.enterText(username, 'alex ');
    await tester.enterText(password, ' pass word ');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.enterText(username, '');
    await tester.pump();
    await tester.enterText(userCode, '42');
    await tester.pump();
    await tester.tap(loginButton);
    await tester.pumpAndSettle();

    expect(session.logins, [
      ('localhost:8081', 'alex', null, ' pass word '),
      ('localhost:8081', null, 42, ' pass word '),
    ]);
  });

  testWidgets('shows why the login failed', (tester) async {
    session.error = const RequestException('Invalid username or password');
    await tester.pumpWidget(TranscriptionApp(session: session));
    await tester.enterText(host, 'localhost');
    await tester.enterText(username, 'alex');
    await tester.enterText(password, 'password');
    await tester.pump();
    await tester.tap(loginButton);
    await tester.pumpAndSettle();
    expect(find.text('Invalid username or password'), findsOneWidget);
    expect(tester.widget<FilledButton>(loginButton).enabled, isTrue);
  });

  /// Tries to log in, and the server answers with these problems
  Future<void> failLogin(
    WidgetTester tester,
    Finder public,
    List<Problem> problems,
  ) async {
    session.error = RequestException('all of them', problems: problems);
    await tester.pumpWidget(TranscriptionApp(session: session));
    await tester.enterText(host, 'localhost');
    await tester.enterText(public, '42');
    await tester.enterText(password, 'password');
    await tester.pump();
    await tester.tap(loginButton);
    await tester.pumpAndSettle();
  }

  Finder errorIn(Finder field, String message) =>
      find.descendant(of: field, matching: find.text(message));

  const invalid = 'Invalid username or password';
  List<Problem> wrongPassword(Field public) => [
    for (final field in [public, Field.PASSWORD])
      Problem(field_3: field, message: invalid),
  ];

  for (final (field, input) in [
    (Field.USERNAME, username),
    (Field.USER_CODE, userCode),
  ]) {
    testWidgets('problems with $field show on its input until edited', (
      tester,
    ) async {
      await failLogin(tester, input, wrongPassword(field));
      expect(errorIn(input, invalid), findsOneWidget);
      expect(errorIn(password, invalid), findsOneWidget);
      // Not also as a general message
      expect(find.text(invalid), findsNWidgets(2));

      await tester.enterText(password, 'another');
      await tester.pumpAndSettle();
      expect(find.text(invalid), findsNothing);
    });
  }

  testWidgets('can try again without editing anything', (tester) async {
    await failLogin(tester, username, wrongPassword(Field.USERNAME));
    await tester.tap(loginButton);
    await tester.pumpAndSettle();
    expect(session.logins, hasLength(2));
    expect(errorIn(username, invalid), findsOneWidget);
  });

  testWidgets('problems without an input show as a general message', (
    tester,
  ) async {
    await failLogin(tester, username, [
      Problem(message: 'Too many wrong passwords'),
      Problem(field_3: Field.ALIAS, message: 'Not on this page'),
      Problem(field_3: Field.PASSWORD, message: 'Required'),
    ]);
    expect(
      find.text('Too many wrong passwords\nNot on this page'),
      findsOneWidget,
    );
    expect(errorIn(password, 'Required'), findsOneWidget);
  });

  testWidgets('only the username and user code are boxed together', (
    tester,
  ) async {
    await tester.pumpWidget(TranscriptionApp(session: session));
    final box = find.byType(Card);
    for (final field in [username, userCode]) {
      expect(find.descendant(of: box, matching: field), findsOneWidget);
    }
    for (final field in [host, password]) {
      expect(find.descendant(of: box, matching: field), findsNothing);
    }
  });
}
