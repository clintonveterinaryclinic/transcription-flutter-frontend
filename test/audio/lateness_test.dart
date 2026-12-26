import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/audio/audio_format.dart';
import 'package:frontend/audio/lateness.dart';

void main() {
  late Duration now;
  late Lateness lateness;
  setUp(() {
    now = const Duration(hours: 1);
    lateness = Lateness(() => now);
  });

  const chunk = Duration(milliseconds: 40);
  const samples = 640;

  test('audio on time is not late, also if the first chunk was', () {
    expect(lateness.measure(0), Duration.zero);
    // This one was faster
    now += const Duration(milliseconds: 10);
    expect(lateness.measure(samples), Duration.zero);
    now += const Duration(milliseconds: 70);
    expect(lateness.measure(samples * 2).inMilliseconds, 29);
  });

  test('a burst of old audio is late until it caught up', () {
    lateness.measure(0);
    now += const Duration(seconds: 2);
    expect(lateness.measure(samples).inMilliseconds, 1958);
    expect(lateness.measure(sampleRate).inMilliseconds, 998);
    expect(lateness.measure(sampleRate * 2), Duration.zero);
  });

  test('a clock that is a bit off never makes it late', () {
    // 0.02% slower, for 10 hours
    for (var i = 0; i < 900000; i++) {
      expect(lateness.measure(i * samples), lessThan(chunk));
      now += chunk * 1.0002;
    }
  });
}
