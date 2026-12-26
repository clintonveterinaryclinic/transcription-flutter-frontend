import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/tree/v1/tree.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/tree/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/user/v1/types.pb.dart'
    show User, Privileges;
import 'package:frontend/generated/cvc/transcription/user/v1/user.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/analysis/analyses.dart';
import 'package:frontend/home/my_details.dart';
import 'package:frontend/home/trees/trees.dart';
import 'package:frontend/session.dart';

class FakeNoAuth extends NoAuthServiceBase {
  @override
  Future<LoginResponse> login(ServiceCall call, LoginRequest request) async =>
      LoginResponse(sessionToken: 'abc');
}

/// The name of every answer is the request
class FakeTreeServer extends TreeServiceBase {
  Problem? problem;
  final edits = <EditTreeRequest>[];

  Tree? _answer(String name) => problem == null ? Tree(name: name) : null;

  ProblemList? get _problems => switch (problem) {
    null => null,
    final problem => ProblemList(problems: [problem]),
  };

  @override
  Stream<WatchTreesResponse> watchTrees(
    ServiceCall call,
    WatchTreesRequest request,
  ) => Stream.value(WatchTreesResponse(trees: [Tree(name: 'watch')]));

  @override
  Future<GetTreeResponse> getTree(
    ServiceCall call,
    GetTreeRequest request,
  ) async => GetTreeResponse(
    tree: _answer('get ${request.treeUuid}'),
    problems: _problems,
  );

  @override
  Future<AddTreeResponse> addTree(
    ServiceCall call,
    AddTreeRequest request,
  ) async => AddTreeResponse(
    tree: _answer('add ${request.name} ${request.description}'),
    problems: _problems,
  );

  @override
  Future<CopyTreeResponse> copyTree(
    ServiceCall call,
    CopyTreeRequest request,
  ) async => CopyTreeResponse(
    tree: _answer('copy ${request.treeUuid}'),
    problems: _problems,
  );

  @override
  Future<EditTreeResponse> editTree(
    ServiceCall call,
    EditTreeRequest request,
  ) async {
    edits.add(request);
    return EditTreeResponse(
      tree: _answer('edit ${request.treeUuid}'),
      problems: _problems,
    );
  }

  @override
  Future<DeleteTreeResponse> deleteTree(
    ServiceCall call,
    DeleteTreeRequest request,
  ) async => DeleteTreeResponse(
    problem: request.treeUuid == 'a' ? problem : Problem(message: 'Wrong one'),
  );
}

class MySession extends Session {
  final details = StreamController<WatchMyDetailsResponse>();

  @override
  Stream<WatchMyDetailsResponse> watchMyDetails() => details.stream;
}

void main() {
  test('sends the right requests, and throws the problems', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final fake = FakeTreeServer();
    final server = Server.create(services: [FakeNoAuth(), fake]);
    await server.serve(address: '127.0.0.1', port: 0);
    addTearDown(server.shutdown);
    final session = MySession();
    await session.login(
      host: '127.0.0.1:${server.port}',
      username: 'alex',
      password: 'right',
    );
    final me = MyDetails(session);
    addTearDown(me.dispose);
    final trees = Trees(session, me);

    expect((await trees.watch().first).single.name, 'watch');
    expect((await trees.get('a')).name, 'get a');
    expect(
      (await trees.add(name: 'Heart', description: 'Exam')).name,
      'add Heart Exam',
    );
    expect((await trees.copy('a')).name, 'copy a');
    await trees.delete('a');

    // Only what is changed is sent
    expect((await trees.edit('a', name: 'Lungs')).name, 'edit a');
    var edit = fake.edits.last;
    expect(edit.name, 'Lungs');
    expect(edit.hasDescription(), isFalse);
    expect(edit.hasQuestions(), isFalse);
    // These remove them
    await trees.edit('a', description: '', questions: []);
    edit = fake.edits.last;
    expect(edit.hasName(), isFalse);
    expect(edit.hasDescription(), isTrue);
    expect(edit.hasQuestions(), isTrue);
    expect(edit.questions.questions, isEmpty);
    await trees.edit('a', questions: [Question(text: 'Rate?')]);
    expect(fake.edits.last.questions.questions.single.text, 'Rate?');

    // And nothing else for the favorites
    await trees.setFavorite('a', false);
    expect(fake.edits.last, EditTreeRequest(treeUuid: 'a', isFavorite: false));
    expect(fake.edits.last.hasIsFavorite(), isTrue);

    fake.problem = Problem(field_3: Field.NAME, message: 'Too long');
    for (final request in [
      () => trees.get('a'),
      () => trees.add(name: ''),
      () => trees.copy('a'),
      () => trees.edit('a'),
      () => trees.setFavorite('a', true),
      () => trees.delete('a'),
    ]) {
      await expectLater(
        request(),
        throwsA(
          isA<RequestException>()
              .having((e) => e.message, 'message', 'Too long')
              .having((e) => e.problems, 'problems', hasLength(1)),
        ),
      );
    }
  });

  test('only doctors and higher can correct answers and change trees, and only '
      'their own trees', () async {
    final session = MySession();
    final me = MyDetails(session);
    addTearDown(me.dispose);
    final trees = Trees(session, me);
    final analyses = Analyses(session, trees);
    final mine = Tree(ownerUuid: 'me');
    final other = Tree(ownerUuid: 'other');
    expect(trees.canMake, isFalse);
    expect(trees.isMine(mine), isFalse);

    for (final (privileges, canMake) in [
      (Privileges.GUEST, false),
      (Privileges.STAFF, false),
      (Privileges.DOCTOR, true),
      (Privileges.ADMIN, true),
    ]) {
      session.details.add(
        WatchMyDetailsResponse(
          details: User(uuid: 'me', privileges: privileges),
        ),
      );
      await pumpEventQueue();
      expect(trees.canMake, canMake, reason: '$privileges');
      expect(analyses.canCorrect, canMake, reason: '$privileges');
      expect(trees.canEdit(mine), canMake, reason: '$privileges');
      expect(trees.canEdit(other), isFalse, reason: '$privileges');
      expect(trees.isMine(mine), isTrue);
      expect(trees.isMine(other), isFalse);
    }
  });
}
