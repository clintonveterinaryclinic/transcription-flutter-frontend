import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../generated/cvc/transcription/microphone/v1/types.pb.dart';
import '../../../generated/cvc/transcription/util/problem.pb.dart';
import '../../../session.dart';
import '../../../util/problems.dart';

/// Sends the new values, and returns all of them after the change. Throws a
/// [RequestException] if it doesn't work.
typedef SaveSettings = Future<MicrophoneSettings> Function(
  Map<Field, double> changed,
);

/// Changes the settings of a microphone while they are being dragged, without a
/// request for every pixel.
///
/// The server sends every change back a bit later. Until then, this keeps showing
/// what was picked, so it doesn't jump back.
class SettingsEditor extends ChangeNotifier {
  SettingsEditor(MicrophoneSettings settings, this._save) {
    follow(settings);
  }

  static const fields = {Field.GAIN_DB, Field.HIGH_PASS_HZ, Field.LOW_PASS_HZ};

  /// Time between requests while dragging
  static const _sendDelay = Duration(milliseconds: 250);

  // The server says that changes come back within about a second
  static const _keepDelay = Duration(seconds: 2);

  final SaveSettings _save;

  Map<Field, double> _saved = const {};

  // What was picked. Shown instead of what is saved.
  final _picked = <Field, double>{};
  final _unsent = <Field>{};
  Set<Field> _sending = const {};
  Field? _dragging;

  Timer? _send;
  final _keep = <Field, Timer>{};
  bool _isDisposed = false;

  // To turn a filter on again with the value it had
  final _lastOn = {Field.HIGH_PASS_HZ: 80.0, Field.LOW_PASS_HZ: 7000.0};

  /// What the server didn't accept, until it's changed again
  Map<Field, String> get fieldErrors => _fieldErrors;
  Map<Field, String> _fieldErrors = const {};

  /// Why it didn't work, if it isn't about one of the [fields]
  String? get error => _error;
  String? _error;

  double value(Field field) => _picked[field] ?? _saved[field]!;

  @override
  void dispose() {
    _isDisposed = true;
    _send?.cancel();
    for (final timer in _keep.values) {
      timer.cancel();
    }
    super.dispose();
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  /// Uses what the server sent, except where something else was just picked.
  /// Doesn't notify the listeners, because it's called while building.
  void follow(MicrophoneSettings settings) {
    _saved = {
      Field.GAIN_DB: settings.gainDb,
      Field.HIGH_PASS_HZ: settings.highPassHz.toDouble(),
      Field.LOW_PASS_HZ: settings.lowPassHz.toDouble(),
    };
  }

  /// Keeps showing the same value until [stopDragging], unless it's changed
  void startDragging(Field field) {
    _dragging = field;
    _picked[field] = value(field);
  }

  void stopDragging() {
    final field = _dragging;
    _dragging = null;
    if (field != null) _showSaved(field);
    _sendNow();
    _notify();
  }

  void change(Field field, double value) {
    if (_lastOn.containsKey(field)) {
      // When it's turned off, that's the value it has now
      final on = value > 0 ? value : this.value(field);
      if (on > 0) _lastOn[field] = on;
    }
    _picked[field] = value;
    _unsent.add(field);
    _keep.remove(field)?.cancel();
    _fieldErrors = {..._fieldErrors}..remove(field);
    _error = null;
    _sendLater();
    _notify();
  }

  /// Turns a filter on or off
  void turn(Field field, {required bool on}) {
    change(field, on ? _lastOn[field]! : 0);
    _sendNow();
  }

  void _sendLater() => _send ??= Timer(_sendDelay, _sendNow);

  /// One request at a time, so they can't overtake each other
  Future<void> _sendNow() async {
    _send?.cancel();
    _send = null;
    if (_sending.isNotEmpty || _unsent.isEmpty) return;

    final changed = {for (final field in _unsent) field: _picked[field]!};
    _sending = {..._unsent};
    _unsent.clear();
    try {
      follow(await _save(changed));
      if (!_isDisposed) changed.keys.forEach(_keepForNow);
    } on RequestException catch (e) {
      final split = splitProblems(e.problems, fields);
      // Something newer is on its way for the ones that are unsent
      _fieldErrors = {
        ..._fieldErrors,
        for (final MapEntry(:key, :value) in split.fieldErrors.entries)
          if (!_unsent.contains(key)) key: value,
      };
      _error = e.problems.isEmpty ? e.message : split.general;
    } finally {
      _sending = const {};
    }
    changed.keys.forEach(_showSaved);
    _notify();

    if (_unsent.isEmpty) return;
    // Also after this is disposed, or the last change would be lost
    _dragging == null || _isDisposed ? await _sendNow() : _sendLater();
  }

  /// The server may still send an older value
  void _keepForNow(Field field) {
    if (_unsent.contains(field)) return;
    _keep[field]?.cancel();
    _keep[field] = Timer(_keepDelay, () {
      _keep.remove(field);
      _showSaved(field);
      _notify();
    });
  }

  void _showSaved(Field field) {
    if (_dragging == field || _keep.containsKey(field)) return;
    if (_unsent.contains(field) || _sending.contains(field)) return;
    _picked.remove(field);
  }
}
