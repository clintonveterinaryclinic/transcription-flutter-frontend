import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';

import 'package:frontend/generated/cvc/transcription/noauth/v1/noauth.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/room/v1/room.pbgrpc.dart';
import 'package:frontend/generated/cvc/transcription/room/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/admin/rooms/room_admin.dart';
import 'package:frontend/session.dart';

class FakeNoAuth extends NoAuthServiceBase {
  @override
  Future<LoginResponse> login(ServiceCall call, LoginRequest request) async =>
      LoginResponse(sessionToken: 'abc');
}

class FakeRooms extends RoomServiceBase {
  final rooms = StreamController<WatchRoomsResponse>();

  AddRoomRequest? added;
  EditRoomRequest? edited;
  DeleteRoomRequest? deleted;

  /// What every request answers
  Problem? problem;
  ProblemList? get _problems =>
      problem == null ? null : ProblemList(problems: [problem!]);

  @override
  Stream<WatchRoomsResponse> watchRooms(
    ServiceCall call,
    WatchRoomsRequest request,
  ) => rooms.stream;

  @override
  Future<AddRoomResponse> addRoom(
    ServiceCall call,
    AddRoomRequest request,
  ) async {
    added = request;
    return problem == null
        ? AddRoomResponse(room: Room(name: request.name))
        : AddRoomResponse(problems: _problems);
  }

  @override
  Future<EditRoomResponse> editRoom(
    ServiceCall call,
    EditRoomRequest request,
  ) async {
    edited = request;
    return problem == null
        ? EditRoomResponse(room: Room(uuid: request.roomUuid))
        : EditRoomResponse(problems: _problems);
  }

  @override
  Future<DeleteRoomResponse> deleteRoom(
    ServiceCall call,
    DeleteRoomRequest request,
  ) async {
    deleted = request;
    return DeleteRoomResponse(problem: problem);
  }
}

void main() {
  const microphone = (server: 'server', microphone: 'microphone');
  late FakeRooms rooms;
  late RoomAdmin admin;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    rooms = FakeRooms();
    final server = Server.create(services: [FakeNoAuth(), rooms]);
    await server.serve(address: '127.0.0.1', port: 0);
    addTearDown(server.shutdown);
    final session = Session();
    await session.login(
      host: '127.0.0.1:${server.port}',
      username: 'alex',
      password: 'right',
    );
    admin = RoomAdmin(session);
  });

  test('gets every room on every change', () async {
    rooms.rooms
      ..add(WatchRoomsResponse())
      ..add(WatchRoomsResponse(rooms: [Room(name: 'Exam 1')]));
    await expectLater(
      admin.watch().map((rooms) => [for (final room in rooms) room.name]),
      emitsInOrder([
        isEmpty,
        ['Exam 1'],
      ]),
    );
  });

  test('adds a room with or without a microphone', () async {
    expect((await admin.add(name: 'Exam 1')).name, 'Exam 1');
    expect(rooms.added!.hasMicrophone(), isFalse);

    await admin.add(name: 'Exam 2', microphone: microphone);
    expect(rooms.added!.microphone.microphoneServerUuid, 'server');
    expect(rooms.added!.microphone.microphoneUuid, 'microphone');
  });

  test('only sends what is edited', () async {
    await admin.edit('room', name: 'Exam 1');
    expect(rooms.edited!.roomUuid, 'room');
    expect(rooms.edited!.name, 'Exam 1');
    // An empty one would remove it
    expect(rooms.edited!.hasMicrophone(), isFalse);

    await admin.edit('room', microphone: microphone);
    expect(rooms.edited!.hasName(), isFalse);
    expect(rooms.edited!.microphone.microphoneUuid, 'microphone');

    await admin.edit('room', removeMicrophone: true);
    expect(rooms.edited!.hasMicrophone(), isTrue);
    expect(rooms.edited!.microphone, RoomMicrophone());
  });

  test('deletes a room', () async {
    await admin.delete('room');
    expect(rooms.deleted!.roomUuid, 'room');
  });

  test('throws the problems', () async {
    rooms.problem = Problem(field_3: Field.NAME, message: 'Taken');
    for (final request in [
      () => admin.add(name: 'Exam 1'),
      () => admin.edit('room', name: 'Exam 1'),
      () => admin.delete('room'),
    ]) {
      await expectLater(
        request(),
        throwsA(
          isA<RequestException>()
              .having((e) => e.message, 'message', 'Taken')
              .having((e) => e.problems.single.field_3, 'field', Field.NAME),
        ),
      );
    }
  });
}
