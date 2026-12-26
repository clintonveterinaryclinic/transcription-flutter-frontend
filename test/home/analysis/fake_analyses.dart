import 'dart:async';

import 'package:fixnum/fixnum.dart';

import 'package:frontend/generated/cvc/transcription/analysis/v1/types.pb.dart';
import 'package:frontend/home/analysis/analyses.dart';
import 'package:frontend/session.dart';

import '../trees/fake_trees.dart';

/// Answers what the test wants
class FakeAnalyses extends Analyses {
  FakeAnalyses() : super(Session(), FakeTrees());

  @override
  FakeTrees get trees => super.trees as FakeTrees;

  /// Every request, with what was sent
  final requests = <(String, String)>[];
  RequestException? error;

  /// What [list] answers
  List<Analysis> earlier = [];

  /// Starting one waits for this
  Future<void>? delay;

  final watches = <StreamController<Analysis>>[];

  Future<T> _answer<T>(String request, String sent, T answer) async {
    requests.add((request, sent));
    if (error case final error?) throw error;
    return answer;
  }

  @override
  Future<Analysis> start(String transcriptionUuid, String treeUuid) async {
    await delay;
    return _answer(
      'start $transcriptionUuid',
      treeUuid,
      makeAnalysis(uuid: 'n', state: AnalysisState.RUNNING),
    );
  }

  @override
  Future<Analysis> retry(String uuid) =>
      _answer('retry', uuid, makeAnalysis(state: AnalysisState.RUNNING));

  /// What [correct] and [again] answer
  Analysis changed = makeAnalysis(state: AnalysisState.RUNNING);

  @override
  Future<Analysis> correct(
    String uuid,
    int question, {
    int? option,
    String? text,
  }) => _answer('correct $uuid $question', '$option $text', changed);

  @override
  Future<Analysis> again(String uuid) => _answer('again', uuid, changed);

  @override
  Future<List<Analysis>> list(String transcriptionUuid) =>
      _answer('list', transcriptionUuid, earlier);

  @override
  Stream<Analysis> watch(String uuid) {
    requests.add(('watch', uuid));
    watches.add(StreamController());
    return watches.last.stream;
  }
}

Analysis makeAnalysis({
  String uuid = 'a',
  AnalysisState state = AnalysisState.DONE,
  String? problem,
  List<AnsweredQuestion>? questions,
}) => Analysis(
  uuid: uuid,
  username: 'neo',
  treeName: 'Heart exam',
  created: Int64(1766700000),
  state: state,
  problem: problem,
  questions: questions,
);
