import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/user/v1/types.pb.dart'
    hide State;
import 'package:frontend/generated/cvc/transcription/user/v1/types.pb.dart'
    as types
    show State;
import 'package:frontend/generated/cvc/transcription/user/v1/user.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/admin/user_admin.dart';
import 'package:frontend/home/my_details.dart';
import 'package:frontend/home/users/search.dart';
import 'package:frontend/session.dart';

/// Logged in with these privileges, and finds the user of [admin]
class FakeSession extends Session {
  FakeSession(this.admin, this.privileges);

  final FakeUserAdmin admin;
  final Privileges privileges;

  @override
  Stream<WatchMyDetailsResponse> watchMyDetails() {
    final details = StreamController<WatchMyDetailsResponse>();
    details.add(
      WatchMyDetailsResponse(
        details: User(uuid: 'me', privileges: privileges),
      ),
    );
    return details.stream;
  }

  @override
  Future<List<User>> searchForUsers(String query) async =>
      admin._record(('search', query), query == 'nobody' ? [] : [admin.user]);
}

/// Has one user, and records the requests instead of sending them
class FakeUserAdmin extends UserAdmin {
  FakeUserAdmin() : super(Session());

  User user = User(
    uuid: 'uuid',
    username: 'neo',
    firstName: 'Thomas',
    lastName: 'Anderson',
    privileges: Privileges.NONE,
    state: types.State.PENDING_APPROVAL,
  );
  final requests = <Object>[];
  RequestException? error;

  /// Privileges are changed once this is done
  Future<void>? hold;

  T _record<T>(Object request, T result) {
    requests.add(request);
    if (error case final error?) throw error;
    return result;
  }

  @override
  Future<User> register({
    required String username,
    required String firstName,
    required String lastName,
    String? alias,
    int? userCode,
    required Privileges? privileges,
    required String password,
  }) async => user = _record(
    (username, firstName, lastName, alias, userCode, privileges, password),
    User(
      uuid: 'new',
      username: username,
      firstName: firstName,
      lastName: lastName,
      privileges: privileges,
      state: types.State.ACTIVE,
    ),
  );

  @override
  Future<User> updateDetails(
    String uuid, {
    String? firstName,
    String? lastName,
    String? alias,
  }) async {
    _record(('details', uuid, firstName, lastName, alias), null);
    return user = user.deepCopy()..firstName = firstName ?? user.firstName;
  }

  @override
  Future<void> changePassword(String uuid, String password) async =>
      _record(('password', uuid, password), null);

  @override
  Future<void> resetPasswordAttempts(String uuid) async =>
      _record(('reset attempts', uuid), null);

  @override
  Future<User> updateState(String uuid, types.State state) async {
    _record(('state', uuid, state), null);
    return user = user.deepCopy()..state = state;
  }

  @override
  Future<User> updatePrivileges(String uuid, Privileges privileges) async {
    _record(('privileges', uuid, privileges), null);
    await hold;
    return user = user.deepCopy()..privileges = privileges;
  }
}

void main() {
  late FakeUserAdmin admin;
  setUp(() => admin = FakeUserAdmin());

  Future<void> openList(
    WidgetTester tester, {
    Privileges as = Privileges.ADMIN,
  }) async {
    final session = FakeSession(admin, as);
    final me = MyDetails(session);
    addTearDown(me.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UserSearch(session: session, me: me, userAdmin: admin),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openUser(WidgetTester tester) async {
    await openList(tester);
    await tester.tap(find.text('Thomas Anderson'));
    await tester.pumpAndSettle();
    expect(find.text('User'), findsOneWidget);
    admin.requests.clear();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('searches once they stop typing', (tester) async {
    await openList(tester);
    expect(admin.requests, [('search', '')]);
    expect(find.text('@neo'), findsOneWidget);
    expect(find.text('Pending approval'), findsOneWidget);
    expect(find.text('None'), findsNothing);

    await tester.enterText(find.byType(TextField), 'nob');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(admin.requests, [('search', ''), ('search', 'nobody')]);
    expect(find.text('Nobody was found'), findsOneWidget);
  });

  testWidgets('only admins can manage the user they view', (tester) async {
    admin.user.userCode = 42;
    await openList(tester, as: Privileges.STAFF);
    await tester.tap(find.text('Thomas Anderson'));
    await tester.pumpAndSettle();
    for (final text in ['@neo', '42', 'Privileges']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('State'), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Add user'), findsNothing);
  });

  testWidgets('adding a user', (tester) async {
    await openList(tester);
    admin.requests.clear();
    await tap(tester, 'Add user');
    Finder input(String label) => find.widgetWithText(TextFormField, label);

    // The server says what is missing
    admin.error = RequestException(
      'Required',
      problems: [
        for (final field in [Field.USERNAME, Field.PRIVILEGES, Field.PASSWORD])
          Problem(field_3: field, message: 'Required'),
      ],
    );
    await tap(tester, 'Add');
    expect(admin.requests, [('', '', '', null, null, null, '')]);
    for (final label in ['Username', 'Password']) {
      expect(
        find.descendant(of: input(label), matching: find.text('Required')),
        findsOneWidget,
      );
    }

    // The other one is on the privileges
    expect(find.text('Required'), findsNWidgets(3));

    admin.error = null;
    for (final (label, text) in [
      ('Username', 'trinity'),
      ('First name', 'Trin'),
      ('Last name', 'Ity'),
      ('User code (optional)', 'a42'),
      ('Password', 'Passw0rd!'),
    ]) {
      await tester.ensureVisible(input(label));
      await tester.enterText(input(label), text);
    }
    // Making an admin has to be confirmed, and can be changed after canceling
    await tap(tester, 'Privileges');
    await tap(tester, 'Admin');
    await tap(tester, 'Add');
    expect(find.text('Make trinity an admin?'), findsOneWidget);
    await tap(tester, 'Cancel');
    expect(admin.requests, hasLength(1));
    await tap(tester, 'Admin');
    await tap(tester, 'Doctor');
    await tap(tester, 'Add');
    expect(admin.requests.skip(1), [
      ('trinity', 'Trin', 'Ity', null, 42, Privileges.DOCTOR, 'Passw0rd!'),
      ('search', ''),
    ]);
    expect(find.text('@trinity was added'), findsOneWidget);
    expect(find.text('@trinity'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
  });

  testWidgets('user code is always visible, but can\'t be edited', (
    tester,
  ) async {
    await openUser(tester);
    expect(find.text('Not set'), findsOneWidget);

    admin.user.userCode = 42;
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openUser(tester);
    expect(find.text('42'), findsOneWidget);
    await tap(tester, 'Edit details');
    final input = find.widgetWithText(TextFormField, 'User code');
    expect(
      find.descendant(of: input, matching: find.text('42')),
      findsOneWidget,
    );
    expect(tester.widget<TextFormField>(input).enabled, isFalse);
    await tap(tester, 'Save');
    expect(admin.requests, isEmpty);
  });

  testWidgets('shows why a search failed', (tester) async {
    admin.error = const RequestException('Unable to search');
    await openList(tester);
    expect(find.text('Unable to search'), findsOneWidget);

    admin.error = null;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to search'), findsNothing);
    expect(find.text('@neo'), findsOneWidget);
  });

  testWidgets('approving a user updates the page and the list', (tester) async {
    await openUser(tester);
    // They don't have any until they are approved
    expect(find.text('Privileges'), findsNothing);
    await tap(tester, 'Pending approval');
    await tap(tester, 'Active');
    expect(admin.requests, [('state', 'uuid', types.State.ACTIVE)]);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Privileges'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(admin.requests.last, ('search', ''));
    expect(find.text('Active'), findsOneWidget);
  });

  testWidgets('pending users who still have privileges show them', (
    tester,
  ) async {
    admin.user.privileges = Privileges.DOCTOR;
    await openList(tester);
    expect(find.text('Pending approval'), findsOneWidget);
    expect(find.text('Doctor'), findsOneWidget);
    await openUser(tester);
    expect(find.text('Privileges'), findsOneWidget);
    expect(find.text('Doctor'), findsOneWidget);
  });

  testWidgets('locking someone out has to be confirmed', (tester) async {
    await openUser(tester);
    await tap(tester, 'Pending approval');
    await tap(tester, 'Disabled');
    await tap(tester, 'Cancel');
    expect(admin.requests, isEmpty);

    await tap(tester, 'Pending approval');
    await tap(tester, 'Disabled');
    await tap(tester, 'Change');
    expect(admin.requests, [('state', 'uuid', types.State.DISABLED)]);
  });

  testWidgets('only making someone an admin has to be confirmed', (
    tester,
  ) async {
    admin.user.state = types.State.ACTIVE;
    await openUser(tester);
    await tap(tester, 'None');
    await tap(tester, 'Doctor');
    expect(admin.requests, [('privileges', 'uuid', Privileges.DOCTOR)]);

    await tap(tester, 'Doctor');
    await tap(tester, 'Admin');
    expect(admin.requests, hasLength(1));
    await tap(tester, 'Make admin');
    expect(admin.requests.last, ('privileges', 'uuid', Privileges.ADMIN));
  });

  testWidgets('can go back before a change is done', (tester) async {
    admin.user.state = types.State.ACTIVE;
    await openUser(tester);
    final hold = Completer<void>();
    admin.hold = hold.future;
    await tap(tester, 'None');
    await tap(tester, 'Doctor');
    await tester.pageBack();
    await tester.pumpAndSettle();
    hold.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(admin.user.privileges, Privileges.DOCTOR);
  });

  testWidgets('shows why a change was refused', (tester) async {
    admin.user.state = types.State.ACTIVE;
    await openUser(tester);
    admin.error = const RequestException('Not allowed');
    await tap(tester, 'None');
    await tap(tester, 'Staff');
    expect(find.text('Not allowed'), findsOneWidget);
    expect(find.text('None'), findsOneWidget);
  });

  testWidgets('editing the details', (tester) async {
    await openUser(tester);
    await tap(tester, 'Edit details');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'First name'),
      'Tom',
    );
    await tap(tester, 'Save');
    expect(admin.requests, [('details', 'uuid', 'Tom', null, null)]);
    expect(find.text('Tom Anderson'), findsOneWidget);
  });

  testWidgets('changing the password', (tester) async {
    await openUser(tester);
    await tap(tester, 'Change password');
    final input = find.widgetWithText(TextFormField, 'New password');

    // Blank is sent too, so the server can say that it's required
    admin.error = RequestException(
      'Required',
      problems: [Problem(field_3: Field.PASSWORD, message: 'Required')],
    );
    await tap(tester, 'Save');
    expect(admin.requests, [('password', 'uuid', '')]);
    expect(
      find.descendant(of: input, matching: find.text('Required')),
      findsOneWidget,
    );

    admin.error = null;
    await tester.enterText(input, ' as typed ');
    await tap(tester, 'Save');
    expect(admin.requests.last, ('password', 'uuid', ' as typed '));
    expect(find.text('The password was changed'), findsOneWidget);
  });

  testWidgets('resetting the password attempts', (tester) async {
    await openUser(tester);
    await tap(tester, 'Reset password attempts');
    expect(admin.requests, [('reset attempts', 'uuid')]);
    expect(
      find.text('Thomas Anderson can try to log in again'),
      findsOneWidget,
    );
  });
}
