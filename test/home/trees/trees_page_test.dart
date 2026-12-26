import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/tree/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/trees/grouped_trees.dart';
import 'package:frontend/home/trees/tree_page.dart';
import 'package:frontend/home/trees/trees_page.dart';
import 'package:frontend/session.dart';

import 'fake_trees.dart';

void main() {
  late FakeTrees trees;
  setUp(() => trees = FakeTrees());

  Future<void> show(WidgetTester tester, List<Tree> all) async {
    await tester.pumpWidget(MaterialApp(home: TreesPage(trees: trees)));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    trees.watches.last.add(all);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder menuOf(String name) => find.byTooltip('Copy or delete $name');

  testWidgets('shows favorites first, then their own, then those of others', (
    tester,
  ) async {
    await show(tester, [
      makeTree(uuid: 'a', name: 'Eyes', owner: 'trinity', count: 1),
      makeTree(uuid: 'b', description: 'For every visit', count: 12),
      makeTree(uuid: 'c', name: 'Teeth', isFavorite: true),
    ]);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    final order = [
      'Favorites',
      'Teeth',
      'My trees',
      'Heart exam',
      'Trees of others',
      'Eyes',
    ];
    expect(order.map(top).toList(), order.map(top).toList()..sort());
    expect(find.text('For every visit'), findsOneWidget);
    expect(find.textContaining('12 questions · Changed '), findsOneWidget);
    expect(find.textContaining('@trinity · 1 question · '), findsOneWidget);
    expect(find.textContaining('@neo'), findsNothing);

    trees.watches.last.add([]);
    await tester.pumpAndSettle();
    expect(find.textContaining('There are no question trees'), findsOneWidget);
    expect(find.text('My trees'), findsNothing);
  });

  testWidgets('can be searched by name, description and username', (
    tester,
  ) async {
    await show(tester, [
      makeTree(uuid: 'a', name: 'Eyes', owner: 'trinity'),
      makeTree(uuid: 'b', description: 'For every visit'),
      makeTree(uuid: 'c', name: 'Teeth'),
    ]);
    Future<void> search(String text, List<String> found) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
      for (final name in ['Eyes', 'Heart exam', 'Teeth']) {
        expect(
          find.widgetWithText(TreeTile, name),
          found.contains(name) ? findsOneWidget : findsNothing,
          reason: '$name with "$text"',
        );
      }
    }

    await search(' TEETH ', ['Teeth']);
    await search('every visit', ['Heart exam']);
    await search('@tri', ['Eyes']);
    await search('nothing', []);
    expect(find.text('No question tree was found'), findsOneWidget);

    // What they typed stays when the list changes
    trees.watches.last.add([makeTree(uuid: 'd', name: 'Nothing special')]);
    await tester.pumpAndSettle();
    expect(find.text('Nothing special'), findsOneWidget);
    await search('', []);
    expect(find.text('Nothing special'), findsOneWidget);
  });

  testWidgets('keeps the list when the connection is lost', (tester) async {
    await show(tester, [makeTree()]);
    trees.watches.last.addError(const GrpcError.unavailable());
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to reach the server'), findsOneWidget);
    expect(find.text('Heart exam'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(trees.watches, hasLength(2));
  });

  testWidgets('others can only open them', (tester) async {
    await show(tester, [makeTree()]);
    expect(find.text('Add tree'), findsOneWidget);
    trees.isDoctor.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Add tree'), findsNothing);
    expect(menuOf('Heart exam'), findsNothing);
    await tap(tester, find.text('Heart exam'));
    expect(find.byType(TreePage), findsOneWidget);
    expect(find.text('Save'), findsNothing);
  });

  testWidgets('only their own can be a favorite', (tester) async {
    final eyes = makeTree(uuid: 'b', name: 'Eyes', owner: 'trinity');
    await show(tester, [makeTree(), eyes]);
    expect(find.byIcon(Icons.star_border), findsOneWidget);
    await tap(tester, find.byTooltip('Add Heart exam to favorites'));
    expect(trees.requests, [('favorite t', true)]);

    trees.watches.last.add([makeTree(isFavorite: true), eyes]);
    await tester.pumpAndSettle();
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('My trees'), findsNothing);
    trees.error = const RequestException('Not allowed');
    await tap(tester, find.byTooltip('Remove Heart exam from favorites'));
    expect(trees.requests.last, ('favorite t', false));
    expect(find.text('Not allowed'), findsOneWidget);

    // It's still a favorite, but they can't change that
    trees.isDoctor.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.byType(FavoriteButton), findsNothing);
  });

  testWidgets('adds one and opens it', (tester) async {
    await show(tester, []);
    await tap(tester, find.text('Add tree'));
    trees.error = RequestException(
      'Required',
      problems: [Problem(field_3: Field.NAME, message: 'Required')],
    );
    await tap(tester, find.text('Add'));
    expect(trees.requests, [('add', ('', null))]);
    expect(find.text('Required'), findsOneWidget);

    trees.error = null;
    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Eyes');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Description (optional)'),
      'Both',
    );
    await tap(tester, find.text('Add'));
    expect(trees.requests.skip(1), [('add', ('Eyes', 'Both')), ('get', 'new')]);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('deletes their own after asking', (tester) async {
    await show(tester, [
      makeTree(),
      makeTree(uuid: 'b', name: 'Eyes', owner: 'x'),
    ]);
    await tap(tester, menuOf('Eyes'));
    expect(find.text('Copy to my library'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    Future<void> delete(String answer) async {
      await tap(tester, menuOf('Heart exam'));
      await tap(tester, find.text('Delete'));
      expect(find.text('Delete Heart exam?'), findsOneWidget);
      await tap(tester, find.text(answer));
    }

    await delete('Cancel');
    expect(trees.requests, isEmpty);
    trees.error = RequestException('Not found');
    await delete('Delete');
    expect(find.text('Not found'), findsOneWidget);
    trees.error = null;
    await delete('Delete');
    expect(trees.requests.last, ('delete', 't'));
    expect(find.text('Heart exam was deleted'), findsOneWidget);
  });

  testWidgets('copies one and opens the copy', (tester) async {
    final eyes = makeTree(uuid: 'b', name: 'Eyes', owner: 'trinity');
    trees.tree = eyes;
    await show(tester, [eyes]);
    await tap(tester, menuOf('Eyes'));
    await tap(tester, find.text('Copy to my library'));
    expect(trees.requests, [('copy', 'b'), ('get', 'copy')]);
    // It's theirs, so they can change it
    expect(find.text('Save'), findsOneWidget);
  });
}
