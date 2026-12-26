import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show AppExitResponse;

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:frontend/generated/cvc/transcription/microphone/v1/types.pb.dart';
import 'package:frontend/generated/cvc/transcription/util/problem.pb.dart';
import 'package:frontend/home/admin/microphones/microphone_admin.dart';
import 'package:frontend/home/admin/microphones/microphone_listener.dart';
import 'package:frontend/home/admin/microphones/section.dart';
import 'package:frontend/session.dart';

import 'fake_player.dart';

/// Its servers and audio are sent by the test
class FakeMicrophoneAdmin extends MicrophoneAdmin {
  FakeMicrophoneAdmin() : super(Session());

  final watches = <StreamController<List<MicrophoneServer>>>[];
  final streams = <(MicrophoneId, StreamController<AudioChunk>)>[];
  final updates = <(MicrophoneId, double?, int?, int?)>[];
  RequestException? updateError;

  StreamController<AudioChunk> get audio => streams.last.$2;

  @override
  Stream<List<MicrophoneServer>> watchServers() {
    watches.add(StreamController());
    return watches.last.stream;
  }

  @override
  Stream<AudioChunk> streamAudio(MicrophoneId id) {
    streams.add((id, StreamController()));
    return audio.stream;
  }

  /// Every change to a server that was asked for
  final serverRequests = <Object>[];
  RequestException? serverError;

  Future<MicrophoneServer> _answer(Object request, String? name) async {
    serverRequests.add(request);
    if (serverError case final error?) throw error;
    return MicrophoneServer(name: name);
  }

  @override
  Future<MicrophoneServer> addServer({
    required String name,
    required String url,
  }) => _answer(('add', name, url), name);

  @override
  Future<MicrophoneServer> editServer(
    String uuid, {
    String? name,
    String? url,
  }) => _answer((uuid, name, url), name);

  @override
  Future<void> deleteServer(String uuid) => _answer(('delete', uuid), null);

  @override
  Future<MicrophoneSettings> updateSettings(
    MicrophoneId id, {
    double? gainDb,
    int? highPassHz,
    int? lowPassHz,
  }) async {
    updates.add((id, gainDb, highPassHz, lowPassHz));
    if (updateError case final error?) throw error;
    return MicrophoneSettings(
      gainDb: gainDb,
      highPassHz: highPassHz,
      lowPassHz: lowPassHz,
    );
  }
}

/// 40 ms that is as loud as [sample]
AudioChunk chunk(int index, {int sample = 1000}) => AudioChunk(
  samples: Int16List.fromList(List.filled(640, sample)).buffer.asUint8List(),
  firstSample: Int64(index * 640),
);

void main() {
  const yeti = (server: 'reception', microphone: 'yeti');
  late FakeMicrophoneAdmin admin;
  late FakePlayer player;
  setUp(() {
    admin = FakeMicrophoneAdmin();
    player = FakePlayer();
  });

  MicrophoneServer reception({
    bool online = true,
    List<String> names = const ['Yeti', 'Snowball'],
    MicrophoneSettings? settings,
  }) => MicrophoneServer(
    uuid: 'reception',
    name: 'Reception',
    url: 'http://10.0.0.5:50051',
    online: online,
    microphones: [
      for (final name in names)
        Microphone(
          uuid: name.toLowerCase(),
          name: name,
          port: 'port of $name',
          settings: settings ?? MicrophoneSettings(),
        ),
    ],
  );

  Future<void> open(
    WidgetTester tester, [
    List<MicrophoneServer>? servers,
  ]) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MicrophonesSection(admin: admin, makePlayer: () => player),
        ),
      ),
    );
    if (servers == null) return;
    admin.watches.last.add(servers);
    await tester.pumpAndSettle();
  }

  Finder tile(String name) => find.widgetWithText(ListTile, name);
  Finder button(String name, String label) =>
      find.descendant(of: tile(name), matching: find.text(label));

  Future<void> listen(WidgetTester tester, [String name = 'Yeti']) async {
    await tester.tap(button(name, 'Listen'));
    await tester.pumpAndSettle();
  }

  Future<void> hear(WidgetTester tester, AudioChunk chunk) async {
    admin.audio.add(chunk);
    await tester.pump();
    await tester.pump();
  }

  void expectStopped() {
    expect(player.isOpen, isFalse);
    expect(admin.audio.hasListener, isFalse);
    expect(find.textContaining('Listening to'), findsNothing);
  }

  group('list', () {
    testWidgets('a long name has enough space on a phone', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const name = 'Blue Microphones Yeti Stereo Microphone';
      await open(tester, [
        reception(names: [name]),
      ]);
      final text = tester.getRect(find.text(name));
      final listen = find.text('Listen');
      expect(tester.getRect(listen).top, greaterThan(text.bottom));

      await tester.tap(listen);
      await tester.pumpAndSettle();
      expect(admin.streams, hasLength(1));
      expect(find.text('Gain'), findsOneWidget);
    });

    testWidgets('loads, and then follows the changes', (tester) async {
      await open(tester);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      admin.watches.single.add([]);
      await tester.pumpAndSettle();
      final empty = find.text('There are no microphone servers yet');
      expect(
        tester.getCenter(empty),
        tester.getCenter(find.byType(MicrophonesSection)),
      );

      admin.watches.single.add([
        reception(),
        MicrophoneServer(name: 'Surgery', uuid: 'surgery', online: true),
        MicrophoneServer(name: 'Kennel', uuid: 'kennel'),
      ]);
      await tester.pumpAndSettle();
      expect(empty, findsNothing);
      expect(button('Reception', 'Online'), findsOneWidget);
      expect(button('Yeti', 'port of Yeti'), findsOneWidget);
      expect(tile('Snowball'), findsOneWidget);
      expect(find.text('No microphones are plugged in'), findsOneWidget);
      expect(button('Kennel', 'Offline'), findsOneWidget);
      expect(
        find.text('Its microphones are shown once it\'s online'),
        findsOneWidget,
      );
    });

    testWidgets('cannot listen or change settings while offline', (
      tester,
    ) async {
      await open(tester, [reception(online: false)]);
      expect(
        find.textContaining('the last time it was online'),
        findsOneWidget,
      );
      await tester.tap(button('Yeti', 'Listen'));
      await tester.pumpAndSettle();
      expect(admin.streams, isEmpty);

      await tester.tap(find.byTooltip('Show settings').first);
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
    });

    testWidgets('tries again when the connection is lost', (tester) async {
      const disconnected = 'Unable to reach the server. Trying again…';
      await open(tester, [reception()]);
      admin.watches.single.addError(const GrpcError.unavailable());
      await tester.pumpAndSettle();
      expect(find.text(disconnected), findsOneWidget);
      // Still shows what it had
      expect(tile('Yeti'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      expect(admin.watches, hasLength(2));
      admin.watches.last.add([]);
      await tester.pumpAndSettle();
      expect(find.text(disconnected), findsNothing);
    });

    testWidgets('fits on a small phone', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, [
        reception(
          names: ['A microphone with a very long name'],
          settings: MicrophoneSettings(highPassHz: 80, lowPassHz: 7000),
        ),
      ]);
      // Below the name
      await tester.tap(find.text('Listen'));
      await tester.pumpAndSettle();
      await hear(tester, chunk(0, sample: 32767));
      expect(find.text('Too loud, lower the gain'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('servers', () {
    final dialog = find.byType(AlertDialog);
    final delete = find.byTooltip('Delete Reception');
    Finder input(String label) => find.widgetWithText(TextFormField, label);
    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('can be added', (tester) async {
      await open(tester, []);
      await tap(tester, find.text('Add microphone server').first);
      await tester.enterText(input('Name'), 'Reception');
      await tester.enterText(input('URL'), ' http://10.0.0.5:50051 ');
      await tap(tester, find.text('Add'));
      expect(admin.serverRequests, [
        ('add', 'Reception', 'http://10.0.0.5:50051'),
      ]);
      expect(dialog, findsNothing);
      expect(find.text('Reception was added'), findsOneWidget);
    });

    testWidgets('show what is wrong on the input', (tester) async {
      await open(tester, []);
      await tap(tester, find.text('Add microphone server').first);
      admin.serverError = RequestException(
        'Required',
        problems: [Problem(field_3: Field.URL, message: 'Required')],
      );
      await tap(tester, find.text('Add'));
      expect(admin.serverRequests, [('add', '', '')]);
      expect(
        find.descendant(of: input('URL'), matching: find.text('Required')),
        findsOneWidget,
      );
    });

    testWidgets('only send what was edited', (tester) async {
      await open(tester, [reception()]);
      expect(find.text('http://10.0.0.5:50051'), findsOneWidget);
      await tap(tester, find.text('Reception'));
      await tester.enterText(input('URL'), 'http://10.0.0.6:50051');
      await tap(tester, find.text('Save'));
      expect(admin.serverRequests, [
        ('reception', null, 'http://10.0.0.6:50051'),
      ]);
    });

    testWidgets('ask before they are deleted', (tester) async {
      await open(tester, [reception()]);
      await tap(tester, delete);
      await tap(tester, find.text('Cancel'));
      expect(admin.serverRequests, isEmpty);

      await tap(tester, delete);
      await tap(tester, find.text('Delete'));
      expect(admin.serverRequests, [('delete', 'reception')]);
      expect(find.text('Reception was deleted'), findsOneWidget);
    });

    testWidgets('show why they were not deleted', (tester) async {
      await open(tester, [reception()]);
      admin.serverError = const RequestException('Not found');
      await tap(tester, delete);
      await tap(tester, find.text('Delete'));
      expect(find.text('Not found'), findsOneWidget);
    });
  });

  group('listening', () {
    testWidgets('plays the audio until it is stopped', (tester) async {
      await open(tester, [reception()]);
      expect(find.textContaining('Listening to'), findsNothing);
      await listen(tester);
      expect(admin.streams.single.$1, yeti);
      expect(player.isOpen, isTrue);
      expect(find.text('Listening to Yeti'), findsOneWidget);
      expect(find.text('Waiting for audio…'), findsOneWidget);

      await hear(tester, chunk(0));
      expect(player.played.single, hasLength(640));
      expect(find.text('Good'), findsOneWidget);

      await tester.tap(button('Listening to Yeti', 'Stop'));
      await tester.pumpAndSettle();
      expectStopped();
      expect(find.textContaining('Not listening'), findsNothing);
      expect(button('Yeti', 'Listen'), findsOneWidget);
    });

    testWidgets('shows how loud it is', (tester) async {
      double level() => tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value!;
      await open(tester, [reception()]);
      await listen(tester);
      expect(level(), 0);

      await hear(tester, chunk(0, sample: 16384));
      expect(level(), closeTo(0.9, 0.001));
      await hear(tester, chunk(1, sample: -32768));
      expect(level(), 1);
      expect(find.text('Too loud, lower the gain'), findsOneWidget);
      for (var i = 2; i < 60; i++) {
        await hear(tester, chunk(i, sample: 0));
      }
      expect(level(), 0);
      expect(find.text('Silent, is the microphone muted?'), findsOneWidget);
    });

    testWidgets('shows when audio is lost or stops coming in', (tester) async {
      const lost = 'Some audio was lost';
      await open(tester, [reception()]);
      await listen(tester);
      await hear(tester, chunk(0));
      await hear(tester, chunk(1));
      expect(find.text(lost), findsNothing);
      await hear(tester, chunk(3));
      expect(find.text(lost), findsOneWidget);
      for (var i = 4; i < 90; i++) {
        await hear(tester, chunk(i));
      }
      expect(find.text(lost), findsNothing);

      player.isFull = true;
      await hear(tester, chunk(90));
      expect(find.text(lost), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Waiting for audio…'), findsOneWidget);
      expect(player.isOpen, isTrue);
    });

    testWidgets('only listens to one at a time', (tester) async {
      await open(tester, [reception()]);
      await listen(tester);
      await listen(tester, 'Snowball');
      expect(admin.streams, hasLength(2));
      expect(admin.streams.first.$2.hasListener, isFalse);
      expect(admin.audio.hasListener, isTrue);
      expect(find.text('Listening to Snowball'), findsOneWidget);
      expect(button('Yeti', 'Listen'), findsOneWidget);
      expect(button('Snowball', 'Stop'), findsOneWidget);

      await tester.tap(button('Snowball', 'Stop'));
      await tester.pumpAndSettle();
      expectStopped();
    });

    testWidgets('shows why it ended, also without the microphone', (
      tester,
    ) async {
      await open(tester, [reception()]);
      await listen(tester);
      admin.audio.addError(const RequestException('It was unplugged'));
      admin.watches.single.add([
        reception(names: ['Snowball']),
      ]);
      await tester.pumpAndSettle();
      expectStopped();
      expect(tile('Snowball'), findsOneWidget);
      expect(find.text('Not listening to Yeti'), findsOneWidget);
      expect(find.text('It was unplugged'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('It was unplugged'), findsNothing);

      // The next one doesn't show it either
      await listen(tester, 'Snowball');
      await admin.audio.close();
      await tester.pumpAndSettle();
      expectStopped();
      expect(find.text('The server stopped sending audio'), findsOneWidget);
    });

    testWidgets('does not open the microphone without a speaker', (
      tester,
    ) async {
      player.isBroken = true;
      await open(tester, [reception()]);
      await listen(tester);
      expect(admin.streams, isEmpty);
      expect(find.text('Unable to play audio on this device'), findsOneWidget);
    });

    testWidgets('stops when the section is gone', (tester) async {
      await open(tester, [reception()]);
      await listen(tester);
      await hear(tester, chunk(0));
      await tester.pumpWidget(const SizedBox());
      expectStopped();
      expect(admin.watches.single.hasListener, isFalse);
    });

    testWidgets('stops when the app is hidden', (tester) async {
      await open(tester, [reception()]);
      await listen(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      // Another window is used, but this one is still visible
      expect(player.isOpen, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(player.isOpen, isFalse);
      expect(admin.audio.hasListener, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expectStopped();
      expect(find.text('Stopped because the app was hidden'), findsOneWidget);
    });

    testWidgets('stops when the app is closed', (tester) async {
      await open(tester, [reception()]);
      await listen(tester);
      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
      await tester.pumpAndSettle();
      expectStopped();
    });
  });

  testWidgets('skips old audio, and starts again if it stays late', (
    tester,
  ) async {
    var now = Duration.zero;
    final listener = MicrophoneListener(admin, player, now: () => now);
    addTearDown(listener.dispose);
    listener.start(yeti, 'Yeti');
    final first = admin.audio;
    await hear(tester, chunk(0));
    now += const Duration(seconds: 3);
    await hear(tester, chunk(1));
    expect(player.played, hasLength(1));
    expect(listener.heard.value!.isLosingAudio, isTrue);
    // Caught up
    await hear(tester, chunk(75));
    expect(player.played, hasLength(2));

    for (var second = 0; second < 6; second++) {
      now += const Duration(seconds: 3);
      if (first.hasListener) await hear(tester, chunk(76 + second));
    }
    expect(player.played, hasLength(2));
    expect(admin.streams, hasLength(2));
    expect(first.hasListener, isFalse);
    expect(player.isOpen, isTrue);
    expect(listener.current, yeti);
    await hear(tester, chunk(0));
    expect(player.played, hasLength(3));
  });

  group('settings', () {
    const gain = ValueKey(Field.GAIN_DB);
    const highPass = ValueKey((Field.HIGH_PASS_HZ, 'switch'));

    testWidgets('sends only what changed, while listening', (tester) async {
      await open(tester, [
        reception(settings: MicrophoneSettings(gainDb: 10, lowPassHz: 5000)),
      ]);
      await listen(tester);
      expect(find.text('+10.0 dB'), findsOneWidget);
      expect(find.text('5000 Hz'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);

      await tester.tap(find.byKey(highPass));
      await tester.pumpAndSettle();
      expect(admin.updates, [(yeti, null, 80, null)]);
      expect(find.text('80 Hz'), findsOneWidget);

      // All the way to the right
      await tester.drag(find.byKey(gain), const Offset(1000, 0));
      await tester.pumpAndSettle();
      expect(admin.updates.last, (yeti, 40.0, null, null));
      expect(find.text('+40.0 dB'), findsOneWidget);
      expect(player.isOpen, isTrue);

      // An older value, and then one from another admin
      admin.watches.single.add([
        reception(settings: MicrophoneSettings(gainDb: 12)),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('+40.0 dB'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      admin.watches.single.add([
        reception(settings: MicrophoneSettings(gainDb: -5)),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('-5.0 dB'), findsOneWidget);
    });

    testWidgets('problems show at their setting', (tester) async {
      await open(tester, [reception()]);
      await tester.tap(find.byTooltip('Show settings').first);
      await tester.pumpAndSettle();
      admin.updateError = RequestException(
        'all of them',
        problems: [
          Problem(field_3: Field.HIGH_PASS_HZ, message: 'Not a good one'),
          Problem(message: 'Server error'),
        ],
      );
      await tester.tap(find.byKey(highPass));
      await tester.pumpAndSettle();
      expect(find.text('Server error'), findsOneWidget);
      final error = tester.getCenter(find.text('Not a good one')).dy;
      expect(error, greaterThan(tester.getCenter(find.text('High pass')).dy));
      expect(error, lessThan(tester.getCenter(find.text('Low pass')).dy));
      // It's still off
      expect(tester.widget<Switch>(find.byKey(highPass)).value, isFalse);
    });

    testWidgets('says when there are none', (tester) async {
      await open(tester, [
        MicrophoneServer(
          uuid: 'reception',
          name: 'Reception',
          online: true,
          microphones: [Microphone(uuid: 'yeti', name: 'Yeti')],
        ),
      ]);
      await listen(tester);
      expect(
        find.text('This microphone server doesn\'t have settings'),
        findsOneWidget,
      );
    });
  });
}
