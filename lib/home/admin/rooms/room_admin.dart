import '../../../generated/cvc/transcription/room/v1/room.pbgrpc.dart';
import '../../../generated/cvc/transcription/room/v1/types.pb.dart';
import '../../../generated/cvc/transcription/util/problem.pb.dart';
import '../../../session.dart';
import '../microphones/microphone_admin.dart' show MicrophoneId;

/// The requests for rooms. Only admins can change them, the server checks that
/// they are one.
///
/// All of them throw a [RequestException] if they don't work, except [watch].
class RoomAdmin {
  RoomAdmin(this._session);

  final Session _session;

  Future<T> _request<T>(
    String failure,
    Future<T> Function(RoomServiceClient client) call,
  ) => _session.request(
    (channel, options) => call(
      RoomServiceClient(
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

  static RoomMicrophone _microphone(MicrophoneId id) => RoomMicrophone(
    microphoneServerUuid: id.server,
    microphoneUuid: id.microphone,
  );

  /// Every room sorted by name, and then all of them again every time one
  /// changes. Ends like [Session.watch].
  Stream<List<Room>> watch() => _session
      .watch(
        (channel) => RoomServiceClient(
          channel,
          interceptors: _session.interceptors,
        ).watchRooms(WatchRoomsRequest()),
      )
      .map((response) => response.rooms);

  Future<Room> add({required String name, MicrophoneId? microphone}) async {
    const failure = 'Unable to add the room';
    final response = await _request(
      failure,
      (client) => client.addRoom(
        AddRoomRequest(
          name: name,
          microphone: microphone == null ? null : _microphone(microphone),
        ),
      ),
    );
    _check(response.hasRoom(), response.problems.problems, failure);
    return response.room;
  }

  /// Leaves the ones that are null as they are. With [removeMicrophone], the room
  /// doesn't have one anymore.
  Future<Room> edit(
    String uuid, {
    String? name,
    MicrophoneId? microphone,
    bool removeMicrophone = false,
  }) async {
    const failure = 'Unable to save';
    final response = await _request(
      failure,
      (client) => client.editRoom(
        EditRoomRequest(
          roomUuid: uuid,
          name: name,
          microphone: switch (microphone) {
            final id? => _microphone(id),
            // An empty one removes it
            null when removeMicrophone => RoomMicrophone(),
            null => null,
          },
        ),
      ),
    );
    _check(response.hasRoom(), response.problems.problems, failure);
    return response.room;
  }

  /// Can't be undone
  Future<void> delete(String uuid) async {
    const failure = 'Unable to delete the room';
    final response = await _request(
      failure,
      (client) => client.deleteRoom(DeleteRoomRequest(roomUuid: uuid)),
    );
    _check(!response.hasProblem(), [response.problem], failure);
  }
}
