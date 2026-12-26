import '../../generated/cvc/transcription/transcription/v1/transcription.pbgrpc.dart';
import '../../generated/cvc/transcription/transcription/v1/types.pb.dart';
import '../../generated/cvc/transcription/util/problem.pb.dart';
import '../../session.dart';

/// The requests for recording what is said in a room, and for reading it. They need
/// at least the STAFF privileges, the server checks that.
///
/// The server does the recording, so it goes on when the app is closed. All of them
/// throw a [RequestException] if they don't work, except [watch].
class Recorder {
  Recorder(this._session);

  final Session _session;

  Future<T> _request<T>(
    String failure,
    Future<T> Function(TranscriptionServiceClient client) call,
  ) => _session.request(
    (channel, options) => call(
      TranscriptionServiceClient(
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

  Future<Transcription> start(String roomUuid) async {
    const failure = 'Unable to start recording';
    final response = await _request(
      failure,
      (client) =>
          client.startRecording(StartRecordingRequest(roomUuid: roomUuid)),
    );
    _check(response.hasTranscription(), response.problems.problems, failure);
    return response.transcription;
  }

  Future<Transcription> pause(String uuid) async {
    const failure = 'Unable to pause';
    final response = await _request(
      failure,
      (client) =>
          client.pauseRecording(PauseRecordingRequest(transcriptionUuid: uuid)),
    );
    _check(response.hasTranscription(), response.problems.problems, failure);
    return response.transcription;
  }

  Future<Transcription> resume(String uuid) async {
    const failure = 'Unable to resume';
    final response = await _request(
      failure,
      (client) => client.resumeRecording(
        ResumeRecordingRequest(transcriptionUuid: uuid),
      ),
    );
    _check(response.hasTranscription(), response.problems.problems, failure);
    return response.transcription;
  }

  /// Can't be undone
  Future<Transcription> stop(String uuid) async {
    const failure = 'Unable to stop recording';
    final response = await _request(
      failure,
      (client) =>
          client.stopRecording(StopRecordingRequest(transcriptionUuid: uuid)),
    );
    _check(response.hasTranscription(), response.problems.problems, failure);
    return response.transcription;
  }

  /// The ones that were started last, newest first and without their text. Get the
  /// next page with the last one of this page as [before].
  Future<TranscriptionList> list({String? before}) async {
    const failure = 'Unable to get the transcriptions';
    final response = await _request(
      failure,
      (client) => client.getTranscriptions(
        GetTranscriptionsRequest(beforeUuid: before),
      ),
    );
    _check(response.hasTranscriptions(), response.problems.problems, failure);
    return response.transcriptions;
  }

  /// All of the text, and then what is new. Ends like [Session.watch].
  Stream<WatchTranscriptionResponse> watch(String uuid) => _session.watch(
    (channel) => TranscriptionServiceClient(
      channel,
      interceptors: _session.interceptors,
    ).watchTranscription(WatchTranscriptionRequest(transcriptionUuid: uuid)),
  );
}
