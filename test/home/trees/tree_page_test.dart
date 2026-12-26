import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/tree/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/trees/tree_page.dart';
import 'package:frontend/session.dart';

import 'fake_trees.dart';

void main() {
  late FakeTrees trees;
  setUp(() {
    trees = FakeTrees();
    trees.tree = makeTree(
      description: 'For every visit',
      questions: makeQuestions(),
    );
  });

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showTree(context, trees, trees.tree),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final save = find.widgetWithText(FilledButton, 'Save');
  bool canSave(WidgetTester tester) =>
      tester.widget<FilledButton>(save).enabled;
  Finder input(String label) => find.widgetWithText(TextField, label);
  Finder option(int number) => input('Option $number');

  /// The button of the question or option with this text
  Finder button(String text, String tooltip) {
    final y = find.text(text);
    return find.descendant(
      of: find.ancestor(of: y, matching: find.byType(Row)).last,
      matching: find.byTooltip(tooltip),
    );
  }

  Future<void> move(WidgetTester tester, String text, String action) async {
    await tap(tester, button(text, 'Move or remove'));
    await tap(tester, find.text(action));
  }

  /// Saves, and gives what was sent
  Future<Object?> saved(WidgetTester tester) async {
    await tap(tester, save);
    return trees.requests.last.$2;
  }

  testWidgets('only sends what was changed', (tester) async {
    await show(tester);
    expect(canSave(tester), isFalse);
    expect(find.text('Answered in words'), findsNWidgets(2));
    expect(find.textContaining('like "Something else"'), findsOneWidget);

    await tester.enterText(input('Name'), ' Heart ');
    await tester.pump();
    expect(await saved(tester), (
      name: 'Heart',
      description: null,
      questions: null,
    ));
    expect(find.text('Saved'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Heart'), findsOneWidget);
    expect(canSave(tester), isFalse);

    trees.tree = trees.tree.deepCopy()..name = 'Heart';
    await tester.enterText(input('Description (optional)'), '');
    await tester.pump();
    expect(await saved(tester), (name: null, description: '', questions: null));
  });

  testWidgets('the star is sent right away, and keeps what they typed', (
    tester,
  ) async {
    await show(tester);
    await tester.enterText(input('Name'), 'Hearts');
    await tap(tester, find.byTooltip('Add Heart exam to favorites'));
    expect(trees.requests.last, ('favorite t', true));
    expect(find.text('Hearts'), findsOneWidget);
    expect(canSave(tester), isTrue);

    final remove = find.byTooltip('Remove Heart exam from favorites');
    trees.error = const RequestException('Not allowed');
    await tap(tester, remove);
    expect(find.text('Not allowed'), findsOneWidget);
    expect(remove, findsOneWidget);
    trees.error = null;

    // It isn't something to save
    await tester.enterText(input('Name'), 'Heart exam');
    await tester.pump();
    expect(canSave(tester), isFalse);
  });

  testWidgets('trees of others have no star', (tester) async {
    trees.tree = makeTree(owner: 'trinity');
    await show(tester);
    expect(find.byIcon(Icons.star_border), findsNothing);
  });

  testWidgets('adds questions, options and follow-ups', (tester) async {
    trees.tree = makeTree();
    await show(tester);
    await tap(tester, find.text('Add question'));
    final ok = find.widgetWithText(FilledButton, 'OK');
    expect(tester.widget<FilledButton>(ok).enabled, isFalse);
    await tester.enterText(input('Question'), 'Heartbeat? ');
    await tester.enterText(option(1), 'Normal');
    await tester.pump();
    expect(tester.widget<FilledButton>(ok).enabled, isFalse);
    // Enter goes to the next one, and adds one after the last one
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    tester.testTextInput.enterText(' normal ');
    await tester.pump();
    expect(find.text('Already in the list'), findsOneWidget);
    expect(tester.widget<FilledButton>(ok).enabled, isFalse);
    tester.testTextInput.enterText(' Fast ');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    tester.testTextInput.enterText('Oops');
    await tester.pump();
    expect(find.byTooltip('Delete option'), findsNWidgets(3));
    await tap(tester, find.byTooltip('Delete option').last);
    expect(find.text('Oops'), findsNothing);
    expect(find.byTooltip('Delete option'), findsNothing);
    // Empty ones are left out
    await tap(tester, find.text('Add option'));
    await tap(tester, ok);

    await tap(tester, button('Fast', 'Add a follow-up question'));
    expect(find.text('If it\'s "Fast"'), findsOneWidget);
    await tester.enterText(input('Question'), 'Rate?');
    await tap(tester, find.text('Free Text'));
    expect(find.byType(TextField), findsNWidgets(3)); // Two are of the page
    await tap(tester, ok);
    expect(find.text('Answered in words'), findsOneWidget);

    await tap(tester, find.text('Add question'));
    await tester.enterText(input('Question'), 'Eating?');
    await tap(tester, find.text('Yes/No'));
    expect(find.text('Add option'), findsNothing);
    await tap(tester, ok);
    expect(find.text('Yes or no'), findsOneWidget);
    await tap(tester, button('No', 'Add a follow-up question'));
    await tester.enterText(input('Question'), 'Since when?');
    await tap(tester, find.text('Free Text'));
    await tap(tester, ok);
    // Yes and no can't be changed by themselves
    await tap(tester, find.text('Yes'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(button('Yes', 'Move or remove'), findsNothing);

    // Canceling adds nothing
    await tap(tester, find.text('Add question'));
    await tester.enterText(input('Question'), 'Oops');
    await tap(tester, find.text('Cancel'));

    expect(await saved(tester), (
      name: null,
      description: null,
      questions:
          'Heartbeat?[Normal, Fast(Rate?)] Eating?[Yes, No(Since when?)]',
    ));
  });

  testWidgets('asks something else if it was not mentioned', (tester) async {
    await show(tester);
    const notMentioned = 'Not mentioned';
    await tap(tester, button(notMentioned, 'Add a follow-up question'));
    expect(find.text('If it\'s not mentioned'), findsOneWidget);
    await tester.enterText(input('Question'), 'Why not?');
    await tap(tester, find.text('Yes/No'));
    final ok = find.widgetWithText(FilledButton, 'OK');
    await tap(tester, ok);
    // Also for yes or no, that one is first because it's below the other question
    expect(find.text('Yes'), findsOneWidget);
    expect(find.text(notMentioned), findsNWidgets(2));
    expect(button(notMentioned, 'Move or remove'), findsNothing);
    await tap(tester, button(notMentioned, 'Add a follow-up question').last);
    await tester.enterText(input('Question'), 'Ask again?');
    await tap(tester, find.text('Free Text'));
    await tap(tester, ok);
    const sent =
        'Heartbeat?[Normal, Fast(Rate?), '
        'else(Why not?[Yes, No, else(Ask again?)])]';
    expect(await saved(tester), (
      name: null,
      description: null,
      questions: '$sent Notes?',
    ));

    // It stays when the options change or with yes or no, but not without options
    await tap(tester, find.text('Heartbeat?'));
    await tester.enterText(option(1), 'Fine');
    await tap(tester, ok);
    expect(find.text('Why not?'), findsOneWidget);
    await tap(tester, find.text('Heartbeat?'));
    await tap(tester, find.text('Yes/No'));
    expect(find.textContaining('follow "Fast".'), findsOneWidget);
    await tap(tester, find.text('Free Text'));
    expect(find.textContaining('"Fast" and "Not ment'), findsOneWidget);
    await tap(tester, ok);
    expect(await saved(tester), (
      name: null,
      description: null,
      questions: 'Heartbeat? Notes?',
    ));
  });

  testWidgets('many options scroll instead of filling the window', (
    tester,
  ) async {
    trees.tree = makeTree();
    await show(tester); // The window is 800 by 600
    await tap(tester, find.text('Add question'));
    final add = find.text('Add option');
    for (var count = 2; count < 20; count++) {
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      // Can add the next one right away
      expect(add.hitTestable(), findsOneWidget);
    }
    final popup = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(Material),
    );
    expect(tester.getSize(popup.first).height, 450);
    expect(find.text('OK').hitTestable(), findsOneWidget);
    expect(option(20).hitTestable(), findsOneWidget);
  });

  testWidgets('changes the type and options of a question', (tester) async {
    await show(tester);
    final ok = find.widgetWithText(FilledButton, 'OK');
    const lost = 'This also removes the questions that follow "Fast".';
    await tap(tester, find.text('Heartbeat?'));
    expect(find.text('Edit question'), findsOneWidget);
    // Going to another tab and back keeps the options
    await tap(tester, find.text('Free Text'));
    expect(find.text(lost), findsOneWidget);
    await tap(tester, find.text('Set Options'));
    expect(find.text(lost), findsNothing);
    await tester.enterText(option(2), 'Too fast');
    await tap(tester, find.text('Add option'));
    await tester.enterText(option(3), 'Slow');
    await tester.pump();
    await tap(tester, find.byTooltip('Delete option').first);
    await tap(tester, ok);
    expect(await saved(tester), (
      name: null,
      description: null,
      questions: 'Heartbeat?[Too fast(Rate?), Slow] Notes?',
    ));

    trees.tree = makeTree(questions: makeQuestions());
    await tap(tester, find.text('Notes?'));
    await tap(tester, find.text('Yes/No'));
    await tap(tester, ok);
    await tap(tester, find.text('Notes?'));
    expect(
      find.text('The answer is yes, no, or not mentioned.'),
      findsOneWidget,
    );
    await tap(tester, find.text('Free Text'));
    await tap(tester, ok);
    expect(find.text('Yes'), findsNothing);
  });

  testWidgets('changes, moves and removes', (tester) async {
    await show(tester);
    await tap(tester, find.text('Rate?'));
    await tester.enterText(input('Question'), 'How fast?');
    await tester.pump();
    await tap(tester, find.text('OK'));
    await move(tester, 'Fast', 'Move up');
    await move(tester, 'Heartbeat?', 'Move down');
    expect(await saved(tester), (
      name: null,
      description: null,
      questions: 'Notes? Heartbeat?[Fast(How fast?), Normal]',
    ));

    // The first one can't go up
    await move(tester, 'Notes?', 'Move up');
    expect(canSave(tester), isFalse);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    // Only asks if there is something below it
    await move(tester, 'Notes?', 'Remove');
    expect(find.text('Notes?'), findsNothing);
    await move(tester, 'Fast', 'Remove');
    expect(find.text('Remove "Fast"?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(find.text('Fast'), findsOneWidget);
    await move(tester, 'Fast', 'Remove');
    await tap(tester, find.widgetWithText(FilledButton, 'Remove'));
    expect(await saved(tester), (
      name: null,
      description: null,
      questions: 'Heartbeat?[Normal]',
    ));
  });

  testWidgets('keeps what they typed if saving fails, and says why', (
    tester,
  ) async {
    await show(tester);
    await tester.enterText(input('Name'), 'Too long');
    await move(tester, 'Notes?', 'Remove');
    trees.error = RequestException(
      'all of them',
      problems: [
        Problem(field_3: Field.NAME, message: 'At most 64'),
        Problem(field_3: Field.QUESTIONS, message: 'Too few options'),
      ],
    );
    await tap(tester, save);
    expect(
      find.descendant(of: input('Name'), matching: find.text('At most 64')),
      findsOneWidget,
    );
    expect(find.text('Too few options'), findsOneWidget);
    expect(find.text('Too long'), findsOneWidget);
    expect(find.text('Notes?'), findsNothing);

    // Not a doctor anymore
    trees.isDoctor.value = false;
    trees.error = RequestException('Not allowed');
    await tap(tester, save);
    expect(find.text('Not allowed'), findsOneWidget);
    expect(find.text('Too long'), findsOneWidget);
    expect(canSave(tester), isTrue);
  });

  testWidgets('asks before leaving with changes', (tester) async {
    await show(tester);
    await tester.enterText(input('Name'), 'Eyes');
    await tester.pump();
    await tap(tester, find.byType(BackButton));
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(find.text('Eyes'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    await tap(tester, find.text('Leave'));
    expect(find.text('Open'), findsOneWidget);

    await tap(tester, find.text('Open'));
    await tap(tester, find.byType(BackButton));
    expect(find.text('Open'), findsOneWidget);
    expect(trees.requests, [('get', 't'), ('get', 't')]);
  });

  testWidgets('can only be read if it is of someone else', (tester) async {
    trees.tree.ownerUuid = trees.tree.ownerUsername = 'trinity';
    await show(tester);
    expect(find.textContaining('a tree of @trinity'), findsOneWidget);
    expect(find.text('For every visit'), findsOneWidget);
    expect(find.text('Rate?'), findsOneWidget);
    expect(find.text('Not mentioned'), findsNothing); // Nothing follows it
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(IconButton), findsOneWidget); // Only going back
    expect(find.text('Add question'), findsNothing);
    expect(save, findsNothing);

    trees.error = RequestException('Too many trees');
    await tap(tester, find.text('Copy to my library'));
    expect(find.text('Too many trees'), findsOneWidget);
    trees.error = null;
    await tap(tester, find.text('Copy to my library'));
    expect(trees.requests.skip(2), [('copy', 't'), ('get', 'copy')]);
    expect(save, findsOneWidget);
    // Not back to the one it was copied from
    await tap(tester, find.byType(BackButton));
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('can only be read without the privileges', (tester) async {
    trees.isDoctor.value = false;
    await show(tester);
    expect(find.textContaining('Only doctors and admins'), findsOneWidget);
    expect(find.text('Copy to my library'), findsNothing);
    expect(save, findsNothing);
  });

  testWidgets('can try again if it does not load', (tester) async {
    trees.error = RequestException('No connection');
    await show(tester);
    expect(find.text('No connection'), findsOneWidget);
    trees.error = null;
    await tap(tester, find.text('Try again'));
    expect(find.text('Heartbeat?'), findsOneWidget);
  });

  testWidgets('fits on a small phone with 10 levels', (tester) async {
    tester.view.physicalSize = const Size(320, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var question = Question(text: 'What is the deepest question of them all?');
    for (var level = 9; level > 0; level--) {
      question = Question(
        text: 'Question $level?',
        options: [
          Option(text: 'No $level'),
          Option(text: 'Yes $level', questions: [question]),
        ],
      );
    }
    trees.tree = makeTree(questions: [question]);
    await show(tester);
    // An overflow would fail the test
    final deepest = find.textContaining('deepest');
    expect(tester.getSize(deepest).width, greaterThan(80));
    await tap(tester, button('Yes 9', 'Add a follow-up question'));
    expect(find.text('If it\'s "Yes 9"'), findsOneWidget);
    await tap(tester, find.text('Free Text'));
  });
}
