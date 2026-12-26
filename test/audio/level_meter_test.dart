import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/audio/audio_format.dart';
import 'package:frontend/audio/level_meter.dart';

void main() {
  /// [seconds] of samples that are all as loud as [peak]
  Float32List audio(double peak, {double seconds = 0.04}) =>
      Float32List((seconds * sampleRate).round())
        ..fillRange(0, (seconds * sampleRate).round(), peak);

  test('decodes 16-bit little endian samples', () {
    final bytes = [0, 0, 0, 0x40, 0xff, 0x7f, 0, 0x80];
    final expected = [0, 0.5, closeTo(1, 0.0001), -1];
    expect(decodeSamples(bytes), expected);
    // They can start anywhere in the message
    expect(
      decodeSamples(
        Uint8List.sublistView(Uint8List.fromList([9, ...bytes]), 1),
      ),
      expected,
    );
    expect(lengthOf(640), const Duration(milliseconds: 40));
  });

  test('measures the peak in decibels', () {
    expect(LevelMeter().add(audio(0)).decibels, LevelMeter.minDecibels);
    expect(LevelMeter().add(audio(0.5)).decibels, closeTo(-6.02, 0.01));
    expect(LevelMeter().add(audio(-0.1)).decibels, closeTo(-20, 0.01));
    expect(LevelMeter().add(audio(-1)).decibels, 0);
    expect(LevelMeter().add(audio(0.00001)).decibels, LevelMeter.minDecibels);
  });

  test('falls slowly, and rises right away', () {
    final meter = LevelMeter()..add(audio(1));
    expect(meter.add(audio(0, seconds: 0.5)).decibels, closeTo(-20, 0.01));
    expect(meter.add(audio(0.5)).decibels, closeTo(-6.02, 0.01));
  });

  test('is too loud for a second after one loud sample', () {
    final meter = LevelMeter();
    expect(meter.add(audio(0.5)).isTooLoud, isFalse);
    expect(meter.add(audio(0.5)..[3] = -1).isTooLoud, isTrue);
    expect(meter.add(audio(0.5, seconds: 0.9)).isTooLoud, isTrue);
    expect(meter.add(audio(0.5, seconds: 0.2)).isTooLoud, isFalse);
  });

  test('is silent after two seconds without sound', () {
    final meter = LevelMeter();
    expect(meter.add(audio(0, seconds: 1.9)).isSilent, isFalse);
    expect(meter.add(audio(0.0001, seconds: 0.2)).isSilent, isTrue);
    expect(meter.add(audio(0.1)).isSilent, isFalse);
    expect(meter.add(audio(0, seconds: 1)).isSilent, isFalse);
  });
}
