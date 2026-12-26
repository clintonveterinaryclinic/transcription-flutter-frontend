import '../../generated/cvc/transcription/analysis/v1/analysis.pbgrpc.dart';
import '../../generated/cvc/transcription/analysis/v1/types.pb.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../session.dart';
import '../trees/trees.dart';

/// The requests for answering the questions of a tree from a transcription. They need at
/// least the STAFF privileges, the server checks that. Everyone from staff can see all of
/// them.
///
/// The server gets the answers, so it goes on when the app is closed. All of them throw a
/// [RequestException] if they don't work, except [watch].
class Analyses {
  Analyses(this._session, this.trees);

  final Session _session;

  /// To pick one from
  final Trees trees;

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
