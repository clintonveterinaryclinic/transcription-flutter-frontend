import 'dart:typed_data';

/// Every AudioChunk has this many samples per second. They are mono, and 16-bit
/// signed little endian.
const sampleRate = 16000;

/// How long it takes to play this many samples
Duration lengthOf(int samples) => Duration(
  microseconds: samples * Duration.microsecondsPerSecond ~/ sampleRate,
);

/// The samples of an AudioChunk, from -1 to 1
Float32List decodeSamples(List<int> bytes) {
  final data = ByteData.sublistView(
    bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
  );
  final samples = Float32List(data.lengthInBytes ~/ 2);
  for (var i = 0; i < samples.length; i++) {
    samples[i] = data.getInt16(i * 2, Endian.little) / 32768;
  }
  return samples;
}
