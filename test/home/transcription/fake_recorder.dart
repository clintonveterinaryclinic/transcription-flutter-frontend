import 'dart:async';

import 'package:fixnum/fixnum.dart';

import 'package:frontend/generated/cvc/transcription/transcription/v1/transcription.pb.dart';
import 'package:frontend/generated/cvc/transcription/transcription/v1/types.pb.dart';
import 'package:frontend/home/transcription/recorder.dart';
import 'package:frontend/session.dart';

/// Answers what the test wants
class FakeRecorder extends Recorder {
  FakeRecorder() : super(Session());

  /// Every request, with the UUID that was sent
  final requests = <(String, String?)>[];
  RequestException? error;

  /// Every page that [list] sends, in order
  final pages = <TranscriptionList>[];

  final watches = <StreamController<WatchTranscriptionResponse>>[];

  Future<Transcription> _answer(String request, String uuid) async {
    requests.add((request, uuid));
    if (error case final error?) throw error;
    return Transcription(uuid: uuid);
  }

  @override
  Future<Transcription> start(String roomUuid) => _answer('start', roomUuid);

  @override
  Future<Transcription> pause(String uuid) => _answer('pause', uuid);

  @override
  Future<Transcription> resume(String uuid) => _answer('resume', uuid);

  @override
  Future<Transcription> stop(String uuid) => _answer('stop', uuid);

  @override
  Future<TranscriptionList> list({String? before}) async {
    requests.add(('list', before));
    if (error case final error?) throw error;
    return pages.removeAt(0);
  }

  @override
  Stream<WatchTranscriptionResponse> watch(String uuid) {
    requests.add(('watch', uuid));
    watches.add(StreamController());
    return watches.last.stream;
  }
}

/// One of 1:05 that is recording, paused or stopped
Transcription makeTranscription(
  RecordingState state, {
  String uuid = 'a',
  String room = 'Exam 1',
  String? problem,
}) => Transcription(
  uuid: uuid,
  roomName: room,
  state: state,
  startedBy: 'Thomas Anderson',
  startedByUsername: 'neo',
  started: Int64(1766700000),
  lengthMs: Int64(65000),
  resumedMs: state == RecordingState.RECORDING
      ? Int64(DateTime.now().millisecondsSinceEpoch)
      : null,
  problem: problem,
);
