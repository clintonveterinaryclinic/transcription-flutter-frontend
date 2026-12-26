import 'package:flutter/foundation.dart';

import '../../generated/cvc/transcription/analysis/v1/analysis.pbgrpc.dart';
import '../../generated/cvc/transcription/analysis/v1/types.pb.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../session.dart';
import '../trees/trees.dart';

/// The requests for answering the questions of a tree from a transcription. They need at
/// least the STAFF privileges, and [correct] and [again] need DOCTOR. The server checks
/// that. Everyone from staff can see all of them.
///
/// The server gets the answers, so it goes on when the app is closed. All of them throw a
/// [RequestException] if they don't work, except [watch].
class Analyses {
  Analyses(this._session, this.trees);

  final Session _session;

  /// To pick one from
  final Trees trees;

  /// Tells when [canCorrect] may have changed
  Listenable get permissions => trees.permissions;

  /// If they can use [correct] and [again]. The same people can make trees.
  bool get canCorrect => trees.canMake;

  Future<T> _request<T>(
    String failure,
    Future<T> Function(AnalysisServiceClient client) call,
  ) => _session.request(
    (channel, options) => call(
      AnalysisServiceClient(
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

  /// The transcription has to be stopped, and the tree can be anyone's
  Future<Analysis> start(String transcriptionUuid, String treeUuid) async {
    const failure = 'Unable to start the analysis';
    final response = await _request(
      failure,
      (client) => client.startAnalysis(
        StartAnalysisRequest(
          transcriptionUuid: transcriptionUuid,
          treeUuid: treeUuid,
        ),
      ),
    );
    _check(response.hasAnalysis(), response.problems.problems, failure);
    return response.analysis;
  }

  /// Goes on with one that failed
  Future<Analysis> retry(String uuid) async {
    const failure = 'Unable to try again';
    final response = await _request(
      failure,
      (client) =>
          client.retryAnalysis(RetryAnalysisRequest(analysisUuid: uuid)),
    );
    _check(response.hasAnalysis(), response.problems.problems, failure);
    return response.analysis;
  }

  /// Changes the answer to a question, by its index. Without an [option] or [text] it
  /// wasn't mentioned. If the answer is another one, the answers to the questions that
  /// follow it are thrown out, and the AI answers the ones that apply now.
  Future<Analysis> correct(
    String uuid,
    int question, {
    int? option,
    String? text,
  }) async {
    const failure = 'Unable to save the answer';
    final response = await _request(
      failure,
      (client) => client.correctAnswer(
        CorrectAnswerRequest(
          analysisUuid: uuid,
          question: question,
          option: option,
          text: text,
          notMentioned: option == null && text == null ? true : null,
        ),
      ),
    );
    _check(response.hasAnalysis(), response.problems.problems, failure);
    return response.analysis;
  }

  /// Answers everything again in one that is done, except for what was corrected
  Future<Analysis> again(String uuid) async {
    const failure = 'Unable to analyze it again';
    final response = await _request(
      failure,
      (client) => client.analyzeAgain(AnalyzeAgainRequest(analysisUuid: uuid)),
    );
    _check(response.hasAnalysis(), response.problems.problems, failure);
    return response.analysis;
  }

  /// The ones of a transcription, newest first and without their questions
  Future<List<Analysis>> list(String transcriptionUuid) async {
    const failure = 'Unable to get the earlier analyses';
    final response = await _request(
      failure,
      (client) => client.getAnalyses(
        GetAnalysesRequest(transcriptionUuid: transcriptionUuid),
      ),
    );
    _check(response.hasAnalyses(), response.problems.problems, failure);
    return response.analyses.analyses;
  }

  /// All of it, and then all of it again when there are new answers. Ends like
  /// [Session.watch].
  Stream<Analysis> watch(String uuid) => _session
      .watch(
        (channel) => AnalysisServiceClient(
          channel,
          interceptors: _session.interceptors,
        ).watchAnalysis(WatchAnalysisRequest(analysisUuid: uuid)),
      )
      .map((response) => response.analysis);
}
