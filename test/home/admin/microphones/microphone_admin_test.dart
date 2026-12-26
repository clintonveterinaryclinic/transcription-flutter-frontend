import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/microphone/v1/microphone.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/microphone/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/admin/microphones/microphone_admin.dart';
import 'package:frontend/session.dart';

class FakeNoAuth extends NoAuthServiceBase {
  @override
  Future<LoginResponse> login(ServiceCall call, LoginRequest request) async =>
      LoginResponse(sessionToken: 'abc');
}

class FakeMicrophones extends MicrophoneAdminServiceBase {
  final servers = StreamController<WatchMicrophoneServersResponse>();

  StreamAudioRequest? streamed;
  String? token;
  late final audio = StreamController<StreamAudioResponse>(
    onCancel: canceled.complete,
  );
  final canceled = Completer<void>();

  UpdateMicrophoneSettingsRequest? update;
  late UpdateMicrophoneSettingsResponse updateResponse;

  AddMicrophoneServerRequest? added;
  EditMicrophoneServerRequest? edited;
  DeleteMicrophoneServerRequest? deleted;

  /// What the requests for servers answer
  Problem? problem;
  ProblemList? get _problems =>
      problem == null ? null : ProblemList(problems: [problem!]);

  @override
  Future<AddMicrophoneServerResponse> addMicrophoneServer(
    ServiceCall call,
    AddMicrophoneServerRequest request,
  ) async {
    added = request;
    return problem == null
        ? AddMicrophoneServerResponse(
            microphoneServer: MicrophoneServer(name: request.name),
          )
        : AddMicrophoneServerResponse(problems: _problems);
  }

  @override
  Future<EditMicrophoneServerResponse> editMicrophoneServer(
    ServiceCall call,
    EditMicrophoneServerRequest request,
  ) async {
    edited = request;
    return problem == null
        ? EditMicrophoneServerResponse(microphoneServer: MicrophoneServer())
        : EditMicrophoneServerResponse(problems: _problems);
  }

  @override
  Future<DeleteMicrophoneServerResponse> deleteMicrophoneServer(
    ServiceCall call,
    DeleteMicrophoneServerRequest request,
  ) async {
    deleted = request;
    return DeleteMicrophoneServerResponse(problem: problem);
  }

  @override
  Stream<WatchMicrophoneServersResponse> watchMicrophoneServers(
    ServiceCall call,
    WatchMicrophoneServersRequest request,
  ) => servers.stream;

  @override
  Stream<StreamAudioResponse> streamAudio(
    ServiceCall call,
    StreamAudioRequest request,
  ) {
    streamed = request;
    token = call.clientMetadata!['x-session-token'];
    return audio.stream;
  }

  @override
  Future<UpdateMicrophoneSettingsResponse> updateMicrophoneSettings(
    ServiceCall call,
    UpdateMicrophoneSettingsRequest request,
  ) async {
    update = request;
    return updateResponse;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  const id = (server: 'server', microphone: 'microphone');
  late FakeMicrophones microphones;
  late Server server;
  late Session session;
  late MicrophoneAdmin admin;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    microphones = FakeMicrophones();
    server = Server.create(services: [FakeNoAuth(), microphones]);
    await server.serve(address: '127.0.0.1', port: 0);
    session = Session();
    await session.login(
      host: '127.0.0.1:${server.port}',
      username: 'alex',
      password: 'right',
    );
    admin = MicrophoneAdmin(session);
  });
  tearDown(() => server.shutdown());

  Matcher fails(String message) => throwsA(
    isA<RequestException>().having((e) => e.message, 'message', message),
  );

  test('gets every server on every change', () async {
    for (final names in [
      <String>[],
      ['Reception'],
    ]) {
      microphones.servers.add(
        WatchMicrophoneServersResponse(
          microphoneServers: [
            for (final name in names) MicrophoneServer(name: name),
          ],
        ),
      );
    }
    await expectLater(
      admin.watchServers().map(
        (servers) => [for (final server in servers) server.name],
      ),
      emitsInOrder([
        isEmpty,
        ['Reception'],
      ]),
    );
  });

  test('adds, edits and deletes a server', () async {
    final added = await admin.addServer(name: 'Front', url: 'http://a:1');
    expect(added.name, 'Front');
    expect(microphones.added!.url, 'http://a:1');

    await admin.editServer('server', url: 'http://b:1');
    expect(microphones.edited!.microphoneServerUuid, 'server');
    expect(microphones.edited!.hasName(), isFalse);
    expect(microphones.edited!.url, 'http://b:1');

    await admin.deleteServer('server');
    expect(microphones.deleted!.microphoneServerUuid, 'server');
  });

  test('servers throw the problems', () async {
    microphones.problem = Problem(field_3: Field.URL, message: 'Taken');
    for (final request in [
      () => admin.addServer(name: '', url: ''),
      () => admin.editServer('server', url: ''),
      () => admin.deleteServer('server'),
    ]) {
      await expectLater(request(), fails('Taken'));
    }
  });

  test('streams audio until canceled', () async {
    final chunks = StreamController<AudioChunk>();
    final subscription = admin.streamAudio(id).listen(chunks.add);
    for (final firstSample in [0, 2]) {
      microphones.audio.add(
        StreamAudioResponse(
          chunk: AudioChunk(
            samples: [1, 2, 3, 4],
            firstSample: Int64(firstSample),
          ),
        ),
      );
    }
    await expectLater(
      chunks.stream.map((chunk) => (chunk.samples, chunk.firstSample.toInt())),
      emitsInOrder(
        [
          ([1, 2, 3, 4], 0),
          ([1, 2, 3, 4], 2),
        ].map((expected) => predicate((actual) => '$actual' == '$expected')),
      ),
    );
    expect(microphones.streamed!.microphoneServerUuid, 'server');
    expect(microphones.streamed!.microphoneUuid, 'microphone');
    expect(microphones.token, 'abc');

    // Otherwise the microphone stays open
    await subscription.cancel();
    await microphones.canceled.future.timeout(const Duration(seconds: 5));
  });

  test('says why the server ended the audio', () async {
    microphones.audio.addError(
      const GrpcError.unavailable('The microphone was unplugged'),
    );
    await expectLater(
      admin.streamAudio(id).drain<void>(),
      fails('Unable to listen: The microphone was unplugged'),
    );
    expect(session.isLoggedIn, isTrue);
  });

  test('audio of an ended session logs out', () async {
    microphones.audio.addError(const GrpcError.unauthenticated());
    await expectLater(
      admin.streamAudio(id).drain<void>(),
      throwsA(isA<RequestException>()),
    );
    await pumpEventQueue();
    expect(session.isLoggedIn, isFalse);
  });

  test('unreachable server fails the audio', () async {
    final host = session.host;
    await server.shutdown();
    await expectLater(
      admin.streamAudio(id).drain<void>(),
      fails('Unable to reach the server at $host'),
    );
  });

  test('only sends the settings that changed', () async {
    microphones.updateResponse = UpdateMicrophoneSettingsResponse(
      microphone: Microphone(
        settings: MicrophoneSettings(gainDb: 3, highPassHz: 0),
      ),
    );
    final settings = await admin.updateSettings(id, highPassHz: 0);
    expect(settings.gainDb, 3);
    final update = microphones.update!;
    expect(update.microphoneServerUuid, 'server');
    expect(update.microphoneUuid, 'microphone');
    expect(update.hasGainDb(), isFalse);
    // 0 turns it off, so it has to be sent
    expect(update.hasHighPassHz(), isTrue);
    expect(update.hasLowPassHz(), isFalse);
  });

  test('settings throw the problems', () async {
    microphones.updateResponse = UpdateMicrophoneSettingsResponse(
      problems: ProblemList(
        problems: [Problem(field_3: Field.GAIN_DB, message: 'Too much')],
      ),
    );
    await expectLater(admin.updateSettings(id, gainDb: 99), fails('Too much'));
  });
}
