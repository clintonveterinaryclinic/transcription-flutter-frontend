import 'dart:async';

import 'package:fixnum/fixnum.dart';

import 'package:frontend/generated/cvc/transcription/apikey/v1/apikey.pb.dart';
import 'package:frontend/generated/cvc/transcription/apikey/v1/types.pb.dart';
import 'package:frontend/home/api_keys/api_keys.dart';
import 'package:frontend/session.dart';

/// The key of every new one
const secret =
    '7e5c1c2e-0f6e-4d3a-9a55-0c4b7d1f2a63.k3Jd8sLq0ZxVb5Nm2WcR7tYu1HgFa4Pe';

/// The API keys are sent by the test
class FakeApiKeys extends ApiKeys {
  FakeApiKeys.mine() : super.mine(Session());
  FakeApiKeys.everyone() : super.everyone(Session());

  final watches = <StreamController<List<ApiKey>>>[];

  /// Every change that was asked for
  final requests = <Object>[];
  RequestException? error;

  /// The requests wait for it, if there is one
  Completer<void>? wait;

  @override
  Stream<List<ApiKey>> watch() {
    watches.add(StreamController());
    return watches.last.stream;
  }

  Future<void> _answer(Object request) async {
    requests.add(request);
    await wait?.future;
    if (error case final error?) throw error;
  }

  @override
  Future<CreatedApiKey> create({
    required String name,
    String? description,
    Int64? expiration,
    bool never = false,
  }) async {
    await _answer(('create', name, description, expiration?.toInt(), never));
    return CreatedApiKey(
      details: ApiKey(name: name),
      key: secret,
    );
  }

  @override
  Future<void> pause(String uuid) => _answer(('pause', uuid));

  @override
  Future<void> resume(String uuid) => _answer(('resume', uuid));

  @override
  Future<void> delete(String uuid) => _answer(('delete', uuid));

  @override
  Future<void> pauseAll() => _answer('pause all');

  @override
  Future<void> deleteAll() => _answer('delete all');
}

ApiKey apiKey(
  String uuid, {
  String? name,
  String? description,
  ApiKeyState state = ApiKeyState.ACTIVE,
  DateTime? expires,
  String owner = 'neo',
}) => ApiKey(
  uuid: uuid,
  name: name ?? 'Key $uuid',
  description: description,
  state: state,
  created: seconds(DateTime(2026, 12, 25, 15, 30)),
  expiration: expires == null ? null : seconds(expires),
  ownerUsername: owner,
);

/// As a Unix timestamp
Int64 seconds(DateTime time) => Int64(time.millisecondsSinceEpoch ~/ 1000);
