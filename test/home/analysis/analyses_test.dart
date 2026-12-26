import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/analysis/v1/analysis.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/analysis/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/analysis/analyses.dart';
import 'package:frontend/session.dart';

import '../trees/fake_trees.dart';

class FakeNoAuth extends NoAuthServiceBase {
  @override
  Future<LoginResponse> login(ServiceCall call, LoginRequest request) async =>
      LoginResponse(sessionToken: 'abc');
}

/// The tree name of every answer is the name of the request and what was sent
class FakeAnalysisServer extends AnalysisServiceBase {
  ProblemList? problems;

  Analysis? _answer(String name) =>
      problems == null ? Analysis(treeName: name) : null;

  @override
  Future<StartAnalysisResponse> startAnalysis(
    ServiceCall call,
    StartAnalysisRequest request,
  ) async => StartAnalysisResponse(
    analysis: _answer('start ${request.transcriptionUuid} ${request.treeUuid}'),
    problems: problems,
  );

  @override
  Future<RetryAnalysisResponse> retryAnalysis(
    ServiceCall call,
    RetryAnalysisRequest request,
  ) async => RetryAnalysisResponse(
    analysis: _answer('retry ${request.analysisUuid}'),
    problems: problems,
  );

  @override
  Future<CorrectAnswerResponse> correctAnswer(
    ServiceCall call,
    CorrectAnswerRequest request,
  ) async => CorrectAnswerResponse(
    analysis: _answer(
      'correct ${request.analysisUuid} ${request.question} '
      '${request.whichResult().name} ${request.option} ${request.text}',
    ),
    problems: problems,
  );

  @override
  Future<AnalyzeAgainResponse> analyzeAgain(
    ServiceCall call,
    AnalyzeAgainRequest request,
  ) async => AnalyzeAgainResponse(
    analysis: _answer('again ${request.analysisUuid}'),
    problems: problems,
  );

  @override
  Future<GetAnalysesResponse> getAnalyses(
    ServiceCall call,
    GetAnalysesRequest request,
  ) async {
    final analysis = _answer('list ${request.transcriptionUuid}');
    return GetAnalysesResponse(
      analyses: analysis == null ? null : AnalysisList(analyses: [analysis]),
      problems: problems,
    );
  }

  @override
  Stream<WatchAnalysisResponse> watchAnalysis(
    ServiceCall call,
    WatchAnalysisRequest request,
  ) => Stream.value(
    WatchAnalysisResponse(analysis: _answer('watch ${request.analysisUuid}')),
  );
}

void main() {
  test('sends the right requests, and throws the problems', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final fake = FakeAnalysisServer();
    final server = Server.create(services: [FakeNoAuth(), fake]);
    await server.serve(address: '127.0.0.1', port: 0);
    addTearDown(server.shutdown);
    final session = Session();
    await session.login(
      host: '127.0.0.1:${server.port}',
      username: 'alex',
      password: 'right',
    );
    final analyses = Analyses(session, FakeTrees());

    expect((await analyses.watch('a').first).treeName, 'watch a');
    final requests = {
      'start t q': () => analyses.start('t', 'q'),
      'retry a': () => analyses.retry('a'),
      // Zero has to be sent too
      'correct a 0 option 0 ': () => analyses.correct('a', 0, option: 0),
      'correct a 3 text 0 120': () => analyses.correct('a', 3, text: '120'),
      'correct a 3 notMentioned 0 ': () => analyses.correct('a', 3),
      'again a': () => analyses.again('a'),
      'list t': () async => (await analyses.list('t')).single,
    };
    for (final MapEntry(key: want, value: request) in requests.entries) {
      expect((await request()).treeName, want);
    }
    fake.problems = ProblemList(problems: [Problem(message: 'Still going')]);
    for (final request in requests.values) {
      await expectLater(
        request(),
        throwsA(
          isA<RequestException>().having(
            (e) => e.message,
            'message',
            'Still going',
          ),
        ),
      );
    }
  });
}
