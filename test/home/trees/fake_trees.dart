import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';

import 'package:frontend/generated/cvc/transcription/tree/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/user/v1/user.pb.dart';
import 'package:frontend/home/my_details.dart';
import 'package:frontend/home/trees/trees.dart';
import 'package:frontend/session.dart';

/// Never gets any details
class _SilentSession extends Session {
  @override
  Stream<WatchMyDetailsResponse> watchMyDetails() =>
      StreamController<WatchMyDetailsResponse>().stream;
}

/// Answers what the test wants. The user is `me`.
class FakeTrees extends Trees {
  FakeTrees() : super(_SilentSession(), MyDetails(_SilentSession()));

  /// Every request, with what was sent
  final requests = <(String, Object?)>[];
  RequestException? error;

  /// What [get] and [copy] answer
  Tree tree = makeTree();

  final watches = <StreamController<List<Tree>>>[];

  final isDoctor = ValueNotifier(true);

  @override
  Listenable get permissions => isDoctor;

  @override
  bool get canMake => isDoctor.value;

  @override
  bool isMine(Tree tree) => tree.ownerUuid == 'me';

  Future<Tree> _answer(String request, Object? sent, Tree answer) async {
    requests.add((request, sent));
    if (error case final error?) throw error;
    return answer;
  }

  @override
  Stream<List<Tree>> watch() {
    watches.add(StreamController());
    return watches.last.stream;
  }

  @override
  Future<Tree> get(String uuid) => _answer('get', uuid, tree);

  @override
  Future<Tree> add({required String name, String? description}) {
    tree = makeTree(uuid: 'new', name: name);
    return _answer('add', (name, description), tree);
  }

  @override
  Future<Tree> copy(String uuid) {
    tree = tree.deepCopy()
      ..uuid = 'copy'
      ..ownerUuid = 'me'
      ..ownerUsername = 'neo';
    return _answer('copy', uuid, tree);
  }

  /// Answers with what was changed, like the server
  @override
  Future<Tree> edit(
    String uuid, {
    String? name,
    String? description,
    List<Question>? questions,
  }) {
    final edited = tree.deepCopy();
    if (name != null) edited.name = name;
    if (description != null) edited.description = description;
    if (questions != null) {
      edited.questions
        ..clear()
        ..addAll(questions);
    }
    return _answer('edit $uuid', (
      name: name,
      description: description,
      questions: questions == null ? null : describe(questions),
    ), edited);
  }

  @override
  Future<void> setFavorite(String uuid, bool isFavorite) =>
      _answer('favorite $uuid', isFavorite, tree);

  @override
  Future<void> delete(String uuid) => _answer('delete', uuid, tree);
}

/// Like `Heartbeat?[Normal, Fast(Rate?), else(Why?)]`
String describe(List<Question> questions) => questions
    .map((question) {
      final options = question.options
          .map(
            (option) => option.questions.isEmpty
                ? option.text
                : '${option.text}(${describe(option.questions)})',
          )
          .followedBy([
            if (question.notMentioned.isNotEmpty)
              'else(${describe(question.notMentioned)})',
          ]);
      return options.isEmpty
          ? question.text
          : '${question.text}[${options.join(', ')}]';
    })
    .join(' ');

Tree makeTree({
  String uuid = 't',
  String name = 'Heart exam',
  String owner = 'me',
  String? description,
  int count = 0,
  bool isFavorite = false,
  List<Question>? questions,
}) => Tree(
  uuid: uuid,
  name: name,
  description: description,
  updated: Int64(1766700000),
  questionCount: count,
  isFavorite: isFavorite,
  questions: questions,
  ownerUuid: owner,
  ownerUsername: owner == 'me' ? 'neo' : owner,
);

/// `Heartbeat?[Normal, Fast(Rate?)] Notes?`
List<Question> makeQuestions() => [
  Question(
    text: 'Heartbeat?',
    options: [
      Option(text: 'Normal'),
      Option(
        text: 'Fast',
        questions: [Question(text: 'Rate?')],
      ),
    ],
  ),
  Question(text: 'Notes?'),
];
