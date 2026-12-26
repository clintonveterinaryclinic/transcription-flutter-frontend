import 'package:grpc/grpc.dart';

import '../../../generated/cvc/transcription/microphone/v1/microphone.pbgrpc.dart';
import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import '../../../session.dart';

/// Which microphone it is. Its own UUID is only unique within its server.
typedef MicrophoneId = ({String server, String microphone});

/// The requests for microphones and their servers. Only admins can make them, the
/// server checks that they are one.
class MicrophoneAdmin {
  MicrophoneAdmin(this._session);

  final Session _session;

  MicrophoneAdminClient _client(
    ClientChannel channel, {
    CallOptions? options,
  }) => MicrophoneAdminClient(
    channel,
    options: options,
    interceptors: _session.interceptors,
  );

  /// Every microphone server, and then all of them again every time something
  /// changes. Ends like [Session.watch].
  Stream<List<MicrophoneServer>> watchServers() => _session
      .watch(
        (channel) =>
            _client(channel)
                .watchMicrophoneServers(WatchMicrophoneServersRequest()),
      )
      .map((response) => response.microphoneServers);

  /// What the microphone hears, until it's canceled. Ends with a
  /// [RequestException] if it doesn't work, or stops working.
  Stream<AudioChunk> streamAudio(MicrophoneId id) => _session
      .watch(
        (channel) => _client(channel).streamAudio(
          StreamAudioRequest(
            microphoneServerUuid: id.server,
            microphoneUuid: id.microphone,
          ),
        ),
      )
      .map((response) => response.chunk)
      .handleError(
        (Object e) => throw RequestException.fromGrpc(
          e as GrpcError,
          host: _session.host!,
          failure: 'Unable to listen',
        ),
        test: (e) => e is GrpcError,
      );

  /// Leaves the ones that are null as they are, and 0 turns a filter off.
  /// Returns all of them. Throws a [RequestException] if it doesn't work.
  Future<MicrophoneSettings> updateSettings(
    MicrophoneId id, {
    double? gainDb,
    int? highPassHz,
    int? lowPassHz,
  }) async {
    const failure = 'Unable to change the settings';
    final response = await _session.request(
      (channel, options) =>
          _client(channel, options: options).updateMicrophoneSettings(
            UpdateMicrophoneSettingsRequest(
              microphoneServerUuid: id.server,
              microphoneUuid: id.microphone,
              gainDb: gainDb,
              highPassHz: highPassHz,
              lowPassHz: lowPassHz,
            ),
          ),
      failure: failure,
    );
    if (!response.hasMicrophone()) {
      throw RequestException.fromProblems(
        response.problems.problems,
        fallback: failure,
      );
    }
    return response.microphone.settings;
  }
}
