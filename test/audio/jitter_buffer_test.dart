import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/audio/jitter_buffer.dart';

void main() {
  const chunk = Duration(milliseconds: 40);
  late Duration now;
  late JitterBuffer buffer;
  setUp(() {
    now = const Duration(hours: 1);
    buffer = JitterBuffer(now: () => now);
  });

  int waiting() => buffer.waiting.inMilliseconds;

  test('waits for a small delay before it starts playing', () {
    expect(buffer.add(chunk), isTrue);
    now += chunk;
    expect(buffer.add(chunk), isTrue);
    now += chunk;
    // Nothing was played yet
    expect(waiting(), 80);
    expect(buffer.add(chunk), isTrue);
    expect(waiting(), 120);
    now += chunk;
    expect(waiting(), 80);
  });

  test('keeps the same delay when audio arrives on time', () {
    for (var i = 0; i < 3; i++) {
      buffer.add(chunk);
    }
    for (var i = 0; i < 1000; i++) {
      now += chunk;
      expect(buffer.add(chunk), isTrue);
      expect(waiting(), 120);
    }
  });

  test('waits again after it ran out', () {
    for (var i = 0; i < 3; i++) {
      buffer.add(chunk);
    }
    now += const Duration(seconds: 5);
    expect(waiting(), 0);
    buffer.add(chunk);
    now += chunk;
    expect(waiting(), 40);
  });

  test('drops a burst, and goes back to the normal delay', () {
    // 2 seconds at once
    final played = [for (var i = 0; i < 50; i++) buffer.add(chunk)];
    expect(played.where((played) => played), hasLength(6));
    expect(waiting(), 240);

    // On time from now on
    var dropped = 0;
    for (var i = 0; i < 25; i++) {
      now += chunk;
      if (!buffer.add(chunk)) dropped++;
      expect(waiting(), lessThanOrEqualTo(250));
    }
    expect(dropped, 2);
    expect(waiting(), lessThanOrEqualTo(160));
  });

  test('never has more waiting than allowed when audio comes in too fast', () {
    for (var i = 0; i < 5000; i++) {
      now += const Duration(milliseconds: 37);
      buffer.add(chunk);
      expect(buffer.waiting, lessThanOrEqualTo(buffer.maxDelay));
    }
  });

  test('goes back to the normal delay when the speaker is full', () {
    buffer.onSpeakerFull();
    expect(buffer.add(chunk), isFalse);
    now += const Duration(milliseconds: 130);
    expect(buffer.add(chunk), isTrue);
    expect(waiting(), 160);
  });
}
