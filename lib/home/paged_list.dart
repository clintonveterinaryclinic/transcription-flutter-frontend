import 'package:material_ui/material_ui.dart';

import '../session.dart';

/// A list that the server sends in pages, like the transcriptions. Gets the first page
/// again every time it's opened.
class PagedList<T> extends StatefulWidget {
  const PagedList({
    super.key,
    required this.load,
    required this.isOpen,
    required this.empty,
    required this.tile,
  });

  /// Gets the page after [T], or the first one if it's null. Throws a
  /// [RequestException] if it doesn't work.
  final Future<({List<T> items, bool hasMore})> Function(T? after) load;

  /// If it's the one they see
  final bool isOpen;

  /// Shown if there aren't any
  final String empty;

  /// [open] shows a page about it, and gets the list again after they go back
  final Widget Function(
    BuildContext context,
    T item,
    void Function(Future<void> Function() page) open,
  )
  tile;

  @override
  State<PagedList<T>> createState() => _PagedListState<T>();
}

class _PagedListState<T> extends State<PagedList<T>> {
  /// Null until the server sends them
  List<T>? _all;
  bool _hasMore = false;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.isOpen) _load();
  }

  @override
  void didUpdateWidget(PagedList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) _load();
  }

  /// Gets the newest ones, or the ones that come after the last one we have
  Future<void> _load({bool more = false}) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final page = await widget.load(more ? _all!.last : null);
      if (!mounted) return;
      setState(() {
        _all = [if (more) ..._all!, ...page.items];
        _hasMore = page.hasMore;
      });
    } on RequestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _open(Future<void> Function() page) async {
    await page();
    // It may have changed in the meantime
    if (mounted && widget.isOpen) await _load();
  }

  /// What is below the last one
  Widget _end() {
    if (_error case final error?) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Text(error, textAlign: TextAlign.center),
            TextButton(
              onPressed: () => _load(more: _hasMore),
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    }
    if (!_hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: TextButton(
          onPressed: _isLoading ? null : () => _load(more: true),
          child: const Text('Show older ones'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) {
      return Center(
        child: _isLoading ? const CircularProgressIndicator() : _end(),
      );
    }
    if (all.isEmpty && _error == null) {
      return Center(child: Text(widget.empty));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: all.length + 1,
        itemBuilder: (context, index) => index < all.length
            ? widget.tile(context, all[index], _open)
            : _end(),
      ),
    );
  }
}
