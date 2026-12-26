import 'package:flutter/foundation.dart';

import '../../generated/cvc/transcription/tree/v1/tree.pbgrpc.dart';
import '../../generated/cvc/transcription/tree/v1/types.pb.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../session.dart';
import '../my_details.dart';

/// The requests for question trees. Everyone can see all of them, but making and
/// changing them needs at least the DOCTOR privileges. The server checks that.
///
/// All of them throw a [RequestException] if they don't work, except [watch].
class Trees {
  Trees(this._session, this._me);

  /// Name of the routes of the pages with trees. They can stay open when someone isn't
  /// staff anymore, because everyone can see trees.
  static const routeName = 'trees';

  final Session _session;
  final MyDetails _me;

  /// Tells when [canMake] may have changed
  Listenable get permissions => _me;

  /// If they can add and copy trees
  bool get canMake => _me.isDoctor;

  bool isMine(Tree tree) => tree.ownerUuid == _me.user?.uuid;

  /// If they can change and delete it. Nobody can for someone else, also not admins.
  bool canEdit(Tree tree) => canMake && isMine(tree);

  Future<T> _request<T>(
    String failure,
    Future<T> Function(TreeServiceClient client) call,
  ) => _session.request(
    (channel, options) => call(
      TreeServiceClient(
        channel,
        options: options,
        interceptors: _session.interceptors,
      ),
    ),
    failure: failure,
  );

  static void _check(bool worked, List<Problem> problems, String failure) {
    if (worked) return;
    throw RequestException.fromProblems(problems, fallback: failure);
  }

  /// The ones of everyone sorted by name and without their questions, and then all of
  /// them again every time one changes. Ends like [Session.watch].
  Stream<List<Tree>> watch() => _session
      .watch(
        (channel) => TreeServiceClient(
          channel,
          interceptors: _session.interceptors,
        ).watchTrees(WatchTreesRequest()),
      )
      .map((response) => response.trees);

  /// With its questions
  Future<Tree> get(String uuid) async {
    const failure = 'Unable to get the question tree';
    final response = await _request(
      failure,
      (client) => client.getTree(GetTreeRequest(treeUuid: uuid)),
    );
    _check(response.hasTree(), response.problems.problems, failure);
    return response.tree;
  }

  /// Without questions, [edit] adds those
  Future<Tree> add({required String name, String? description}) async {
    const failure = 'Unable to add the question tree';
    final response = await _request(
      failure,
      (client) =>
          client.addTree(AddTreeRequest(name: name, description: description)),
    );
    _check(response.hasTree(), response.problems.problems, failure);
    return response.tree;
  }

  /// Copies one of anyone to their own library. Completes with the new one.
  Future<Tree> copy(String uuid) async {
    const failure = 'Unable to copy the question tree';
    final response = await _request(
      failure,
      (client) => client.copyTree(CopyTreeRequest(treeUuid: uuid)),
    );
    _check(response.hasTree(), response.problems.problems, failure);
    return response.tree;
  }

  Future<Tree> _edit(EditTreeRequest request) async {
    const failure = 'Unable to save';
    final response = await _request(
      failure,
      (client) => client.editTree(request),
    );
    _check(response.hasTree(), response.problems.problems, failure);
    return response.tree;
  }

  /// Leaves the ones that are null as they are. A blank [description] removes it, and
  /// [questions] replaces all of them.
  Future<Tree> edit(
    String uuid, {
    String? name,
    String? description,
    List<Question>? questions,
  }) => _edit(
    EditTreeRequest(
      treeUuid: uuid,
      name: name,
      description: description,
      questions: questions == null ? null : QuestionList(questions: questions),
    ),
  );

  /// Favorites are the first ones they see. Only for their own trees, and doesn't change
  /// when it was last updated.
  Future<void> setFavorite(String uuid, bool isFavorite) =>
      _edit(EditTreeRequest(treeUuid: uuid, isFavorite: isFavorite));

  /// Can't be undone
  Future<void> delete(String uuid) async {
    const failure = 'Unable to delete the question tree';
    final response = await _request(
      failure,
      (client) => client.deleteTree(DeleteTreeRequest(treeUuid: uuid)),
    );
    _check(!response.hasProblem(), [response.problem], failure);
  }
}
