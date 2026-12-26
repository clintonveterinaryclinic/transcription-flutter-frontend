import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import '../../../generated/cvc/transcription/room/v1/types.pb.dart';
import '../microphones/microphone_admin.dart' show MicrophoneId;

/// Null if it doesn't have one
MicrophoneId? microphoneOf(Room room) => room.hasMicrophone()
    ? (
        server: room.microphone.microphoneServerUuid,
        microphone: room.microphone.microphoneUuid,
      )
    : null;

/// What to call every microphone that is plugged in, like `Yeti (Reception)`.
/// Has the port too if there is another one that would be called the same.
Map<MicrophoneId, String> nameMicrophones(List<MicrophoneServer> servers) {
  final names = <MicrophoneId, String>{};
  for (final server in servers) {
    for (final microphone in server.microphones) {
      final isUnique =
          server.microphones
              .where((other) => other.name == microphone.name)
              .length ==
          1;
      names[(server: server.uuid, microphone: microphone.uuid)] = isUnique
          ? '${microphone.name} (${server.name})'
          : '${microphone.name} (${server.name}, ${microphone.port})';
    }
  }
  return names;
}
