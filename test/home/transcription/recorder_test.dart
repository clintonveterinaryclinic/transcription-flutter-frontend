import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/transcription.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/transcription/recorder.dart';
import 'package:frontend/session.dart';

class FakeNoAuth extends NoAuthServiceBase {
  @override
  Future<LoginResponse> login(ServiceCall call, LoginRequest request) async =>
      LoginResponse(sessionToken: 'abc');
}

/// Every answer has the name of the request and the UUID that was sent
class FakeTranscriptions extends TranscriptionServiceBase {
  ProblemList? problems;

  Transcription? _answer(String request, String uuid) =>
      problems == null ? Transcription(uuid: '$request $uuid') : null;

  @override
  Future<StartRecordingResponse> startRecording(
    ServiceCall call,
    StartRecordingRequest request,
  ) async => StartRecordingResponse(
    transcription: _answer('start', request.roomUuid),
    problems: problems,
  );

  @override
  Future<PauseRecordingResponse> pauseRecording(
    ServiceCall call,
    PauseRecordingRequest request,
  ) async => PauseRecordingResponse(
    transcription: _answer('pause', request.transcriptionUuid),
    problems: problems,
  );

  @override
  Future<ResumeRecordingResponse> resumeRecording(
    ServiceCall call,
    ResumeRecordingRequest request,
  ) async => ResumeRecordingResponse(
    transcription: _answer('resume', request.transcriptionUuid),
    problems: problems,
  );

  @override
  Future<StopRecordingResponse> stopRecording(
    ServiceCall call,
    StopRecordingRequest request,
  ) async => StopRecordingResponse(
    transcription: _answer('stop', request.transcriptionUuid),
    problems: problems,
  );

  @override
  Future<GetTranscriptionsResponse> getTranscriptions(
    ServiceCall call,
    GetTranscriptionsRequest request,
  ) async => GetTranscriptionsResponse(
    transcriptions: problems == null
        ? TranscriptionList(
            transcriptions: [
              _answer(
                'list',
                request.hasBeforeUuid() ? request.beforeUuid : '',
              )!,
            ],
          )
        : null,
    problems: problems,
  );

  @override
  Stream<WatchTranscriptionResponse> watchTranscription(
    ServiceCall call,
    WatchTranscriptionRequest request,
  ) => Stream.value(
    WatchTranscriptionResponse(
      transcription: _answer('watch', request.transcriptionUuid),
    ),
  );
}

void main() {
  test('sends the right requests, and throws the problems', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final fake = FakeTranscriptions();
    final server = Server.create(services: [FakeNoAuth(), fake]);
    await server.serve(address: '127.0.0.1', port: 0);
    addTearDown(server.shutdown);
    final session = Session();
    await session.login(
      host: '127.0.0.1:${server.port}',
      username: 'alex',
      password: 'right',
    );
    final recorder = Recorder(session);

    expect((await recorder.watch('a').first).transcription.uuid, 'watch a');
    final requests = {
      'start a': () => recorder.start('a'),
      'pause a': () => recorder.pause('a'),
      'resume a': () => recorder.resume('a'),
      'stop a': () => recorder.stop('a'),
      'list ': () async => (await recorder.list()).transcriptions.single,
      'list a': () async =>
          (await recorder.list(before: 'a')).transcriptions.single,
    };
    for (final MapEntry(key: want, value: request) in requests.entries) {
      expect((await request()).uuid, want);
    }
    fake.problems = ProblemList(problems: [Problem(message: 'No microphone')]);
    for (final request in requests.values) {
      await expectLater(
        request(),
        throwsA(
          isA<RequestException>().having(
            (e) => e.message,
            'message',
            'No microphone',
          ),
        ),
      );
    }
  });
}
