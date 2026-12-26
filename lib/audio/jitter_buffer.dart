/// Decides which audio is played, so it doesn't stutter when it arrives
/// irregularly, and never falls behind what is happening right now.
///
/// It only keeps track of how much is waiting. The audio itself is in the buffer
/// of the speaker, which has to wait for [delay] before it starts playing, and
/// again every time it runs out.
class JitterBuffer {
  JitterBuffer({
    required this._now,
    this.delay = const Duration(milliseconds: 120),
    this.maxDelay = const Duration(milliseconds: 250),
  });

  /// Time since some moment, from a clock that is never changed
  final Duration Function() _now;

  /// How much has to be waiting before it's played
  final Duration delay;

  /// With more than this waiting, new audio is dropped until it's [delay] again
  final Duration maxDelay;

  Duration _waiting = Duration.zero;
  Duration _updated = Duration.zero;
  bool _isPlaying = false;
  bool _isDropping = false;

  /// How much still has to be played
  Duration get waiting {
    _update();
    return _waiting;
  }

  /// If this much new audio should be played. It counts as waiting if it is.
  bool add(Duration length) {
    _update();
    if (_isDropping && _waiting > delay) return false;
    _isDropping = _waiting + length > maxDelay;
    if (_isDropping) return false;

    _waiting += length;
    if (_waiting >= delay) _isPlaying = true;
    return true;
  }

  /// For when the speaker has more waiting than this knows, because its clock is
  /// a bit slower
  void onSpeakerFull() {
    _update();
    _waiting = maxDelay;
    _isPlaying = true;
    _isDropping = true;
  }

  void _update() {
    final now = _now();
    if (_isPlaying) _waiting -= now - _updated;
    _updated = now;
    if (_waiting <= Duration.zero) {
      _waiting = Duration.zero;
      _isPlaying = false;
    }
  }
}
