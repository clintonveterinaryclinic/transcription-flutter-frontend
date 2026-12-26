import 'package:flutter/widgets.dart';

/// Scrolls a list that is added to, so what is new stays visible
class EndFollower extends ScrollController {
  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  /// Call it before the list changes. Goes to the new end, unless they scrolled up to
  /// read something. [isFirst] is what happens if there is no list yet.
  void follow({required bool isFirst}) {
    if (hasClients ? position.extentAfter < 80 : isFirst) _toEnd();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_isDisposed || !hasClients) return;
    if (position.extentAfter == 0) return;
    position.jumpTo(position.maxScrollExtent);
    // The end is a guess until it was built, so check again
    _toEnd();
  });
}
