import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/analysis/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/tree/v1/types.pb.dart';
import 'package:frontend/home/analysis/tree_menu.dart';
import 'package:frontend/session.dart';

import '../trees/fake_trees.dart';
import 'fake_analyses.dart';

void main() {
  late FakeAnalyses analyses;
  Analysis? picked;
  setUp(() {
    analyses = FakeAnalyses();
    picked = null;
  });

  Future<void> show(WidgetTester tester, List<Tree> all) async {
    // So all of them are visible
    tester.view.physicalSize = const Size(2400, 3000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await TreeMenu(
              analyses: analyses,
              transcriptionUuid: 'a',
            ).show(context),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    analyses.trees.watches.last.add(all);
    await tester.pumpAndSettle();
  }

  final all = [
    makeTree(uuid: 'a', name: 'Eyes', owner: 'trinity', count: 1),
    makeTree(uuid: 'b', description: 'For every visit', count: 2),
    makeTree(uuid: 'c', name: 'Teeth', isFavorite: true, count: 3),
    makeTree(uuid: 'd', name: 'Empty'),
  ];

  testWidgets('has groups, and finds them by what they show', (tester) async {
    await show(tester, all);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    final order = [
      'Favorites',
      'Teeth',
      'My trees',
      'Heart exam',
      'Trees of others',
      'Eyes',
    ].map(top).toList();
    expect(order, [...order]..sort());
    expect(find.text('@trinity · 1 question'), findsOneWidget);

    for (final (search, name) in [
      (' TEETH ', 'Teeth'),
      ('every visit', 'Heart exam'),
      ('@trin', 'Eyes'),
    ]) {
      await tester.enterText(find.byType(TextField), search);
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsOneWidget, reason: search);
      expect(find.widgetWithText(ListTile, name), findsOneWidget);
    }
    expect(find.text('Favorites'), findsNothing);
    await tester.enterText(find.byType(TextField), 'nothing');
    await tester.pumpAndSettle();
    expect(find.text('No question tree was found'), findsOneWidget);
  });

  testWidgets('stays open when it can\'t be started', (tester) async {
    await show(tester, all);
    // Has no questions
    expect(find.textContaining('it has no questions yet'), findsOneWidget);
    await tester.tap(find.text('Empty'));
    expect(analyses.requests, isEmpty);

    analyses.error = const RequestException('Nothing was said');
    await tester.tap(find.text('Eyes'));
    await tester.pumpAndSettle();
    expect(analyses.requests, [('start a', 'a')]);
    expect(find.text('Nothing was said'), findsOneWidget);

    analyses.error = null;
    await tester.tap(find.text('Teeth'));
    await tester.pumpAndSettle();
    expect(analyses.requests.last, ('start a', 'c'));
    expect(find.byType(TreeMenu), findsNothing);
    expect(picked?.uuid, 'n');
  });

  testWidgets('canceling while it starts only closes the menu', (tester) async {
    final delay = Completer<void>();
    analyses.delay = delay.future;
    await show(tester, all);
    await tester.tap(find.text('Eyes'));
    await tester.pump();
    // Only one at a time
    await tester.tap(find.text('Teeth'));
    await tester.tap(find.text('Cancel'));
    delay.complete();
    await tester.pumpAndSettle();
    expect(analyses.requests, hasLength(1));
    expect(find.text('Open'), findsOneWidget);
    expect(picked, isNull);
  });

  testWidgets('says when there are none, or no connection', (tester) async {
    await show(tester, []);
    expect(find.textContaining('There are no question trees'), findsOneWidget);
    analyses.trees.watches.last.addError(const GrpcError.unavailable());
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to reach the server'), findsOneWidget);
  });
}
