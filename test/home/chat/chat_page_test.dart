import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/chat/v1/chat.pb.dart';
import 'package:frontend/generated/cvc/transcription/chat/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/types.pb.dart';
import 'package:frontend/home/chat/chat_page.dart';
import 'package:frontend/home/chat/fragment.dart';
import 'package:frontend/session.dart';

import 'fake_chats.dart';

void main() {
  late FakeChats chats;
  setUp(() => chats = FakeChats());

  ChatChunk chunk(Actor actor, String text) =>
      ChatChunk(actor: actor, text: text);

  Future<void> receive(
    WidgetTester tester,
    Chat chat, [
    List<ChatChunk> chunks = const [],
    String? draft,
  ]) async {
    chats.watches.last.add(
      WatchChatResponse(chat: chat, newChunks: chunks, draft: draft),
    );
    // Not pumpAndSettle, the indicator never settles while it's answering
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> open(WidgetTester tester, {Chat? chat}) => tester.pumpWidget(
    MaterialApp(
      home: ChatPage(
        chats: chats,
        chat: chat,
        transcription: chat == null
            ? Transcription(uuid: 't', roomName: 'Exam 1')
            : null,
      ),
    ),
  );

  final answering = makeChat(state: ChatState.ANSWERING);
  final sendButton = find.widgetWithIcon(IconButton, Icons.send);
  bool canSend(WidgetTester tester) =>
      tester.widget<IconButton>(sendButton).onPressed != null;

  testWidgets('starts with the first message, and shows the answer', (
    tester,
  ) async {
    await open(tester);
    expect(find.textContaining('can be wrong'), findsOneWidget);
    await tester.tap(sendButton);
    expect(chats.requests, isEmpty, reason: 'nothing to send');

    chats.error = const RequestException('Nothing was said');
    await tester.enterText(find.byType(TextField), ' How is it? ');
    await tester.tap(sendButton);
    await tester.pump();
    expect(chats.requests.single, ('start t', 'How is it?'));
    expect(find.text('Nothing was said'), findsOneWidget);
    expect(find.text(' How is it? '), findsOneWidget, reason: 'not lost');

    chats.error = null;
    await tester.testTextInput.receiveAction(TextInputAction.newline);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(chats.requests.last, ('watch', 'c'));
    expect(find.text('Nothing was said'), findsNothing);

    await receive(tester, answering, [
      chunk(Actor.CONTEXT, 'The dog is fine'),
      chunk(Actor.USER, 'How is it?'),
    ]);
    expect(find.text('How is it?'), findsOneWidget);
    expect(find.text('Reading…'), findsOneWidget);
    expect(find.text('The dog is fine'), findsNothing);
    expect(canSend(tester), isFalse);

    await receive(tester, answering, [], 'It is');
    expect(find.text('It is'), findsOneWidget);
    expect(find.text('Reading…'), findsNothing);

    await receive(tester, makeChat(), [chunk(Actor.AI, 'It is fine')]);
    expect(find.text('It is'), findsNothing);
    expect(find.text('It is fine'), findsOneWidget);
    await tester.tap(find.text('What the AI knows'));
    await tester.pumpAndSettle();
    expect(find.text('The dog is fine'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Thanks');
    await tester.tap(sendButton);
    await tester.pumpAndSettle();
    expect(chats.requests.last, ('send c', 'Thanks'));
    expect(find.text('Thanks'), findsNothing, reason: 'the input is empty');
  });

  testWidgets('tries again when it gave up', (tester) async {
    await open(tester, chat: makeChat());
    await receive(
      tester,
      makeChat(state: ChatState.ANSWERING, problem: 'The AI is offline.'),
      [chunk(Actor.USER, 'Hi')],
    );
    expect(find.text('The AI is offline. Trying again…'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    await receive(tester, makeChat(problem: 'The AI is offline.'));
    expect(find.text('The AI is offline.'), findsOneWidget);
    expect(canSend(tester), isTrue);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(chats.requests.last, ('retry', 'c'));
  });

  testWidgets('a chat of someone else can only be read', (tester) async {
    await open(tester, chat: makeChat(user: 'trinity'));
    await receive(tester, makeChat(user: 'trinity', problem: 'Offline.'), [
      chunk(Actor.USER, 'Hi'),
    ]);
    expect(find.text('Hi'), findsOneWidget);
    expect(find.textContaining('chat of @trinity'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('connects again without repeating it', (tester) async {
    await open(tester, chat: makeChat());
    await receive(tester, answering, [chunk(Actor.USER, 'Hi')], 'Hel');
    chats.watches.last.addError(const GrpcError.unavailable());
    await tester.pump();
    expect(find.textContaining('Trying again'), findsOneWidget);
    expect(find.text('Hel'), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await receive(tester, makeChat(), [
      chunk(Actor.USER, 'Hi'),
      chunk(Actor.AI, 'Hello'),
    ]);
    expect(find.textContaining('Trying again'), findsNothing);
    expect(find.text('Hi'), findsOneWidget);
    expect(find.text('Hello'), findsOneWidget);

    chats.watches.last.addError(const GrpcError.notFound());
    await tester.pumpAndSettle();
    expect(find.textContaining('doesn\'t exist anymore'), findsOneWidget);
  });

  testWidgets('lists the chats, and admins can see all of them', (
    tester,
  ) async {
    chats
      ..canSeeEveryone = true
      ..pages.addAll([
        ChatList(chats: [makeChat(uuid: 'a')], hasMore: true),
        ChatList(
          chats: [makeChat(uuid: 'b', problem: 'Offline.')],
        ),
        ChatList(
          chats: [makeChat(uuid: 'd', user: 'trinity')],
        ),
        ChatList(
          chats: [makeChat(uuid: 'd', user: 'trinity')],
        ),
      ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatsFragment(chats: chats, isOpen: true)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show older ones'));
    await tester.pumpAndSettle();
    expect(chats.requests, [('list', ''), ('list', 'a')]);
    expect(find.text('Question a'), findsOneWidget);
    expect(find.text('Question b'), findsOneWidget);
    expect(find.textContaining('No answer'), findsOneWidget);
    expect(find.textContaining('@'), findsNothing);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(chats.requests.last, ('list everyone', ''));
    expect(find.text('Question a'), findsNothing);
    expect(find.textContaining('@trinity'), findsOneWidget);

    await tester.tap(find.text('Question d'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(chats.requests.last, ('watch', 'd'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(chats.requests.last, ('list everyone', ''));
  });
}
