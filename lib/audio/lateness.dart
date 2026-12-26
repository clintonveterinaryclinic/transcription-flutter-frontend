import 'audio_format.dart';

/// Measures how late audio arrives, because of what is still waiting on the way
/// here. After a problem with the network, that can be seconds of old audio.
class Lateness {
  Lateness(this._now);

  // Clocks of microphones aren't exact. This is much more than they differ, but
  // slow enough that audio which is late isn't soon seen as on time.
  static const _clockDifference = 0.001;

  /// Time since some moment, from a clock that is never changed
  final Duration Function() _now;

  // Between when it was recorded and when it arrives, if nothing is late
  Duration? _usual;
  Duration _updated = Duration.zero;

  /// How late audio is that arrives now. [firstSample] is how many samples came
  /// before it.
  Duration measure(int firstSample) {
    final now = _now();
    final difference = now - lengthOf(firstSample);
    var usual = _usual ?? difference;
    usual += (now - _updated) * _clockDifference;
    if (_usual == null || difference < usual) usual = difference;
    _usual = usual;
    _updated = now;
    return difference - usual;
  }
}
