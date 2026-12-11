/// Keeps one fetched recommendation page while exposing smaller batches.
/// A context change invalidates both queued items and outstanding fetch tokens.
class RecommendationBatchBuffer<T, C> {
  RecommendationBatchBuffer({
    required this.sameContext,
    this.maxAge = const Duration(minutes: 30),
  });

  final bool Function(C previous, C next) sameContext;
  final Duration maxAge;
  final List<T> _pending = [];
  C? _context;
  DateTime? _fetchedAt;
  int _epoch = 0;

  bool get hasContext => _context != null;
  bool get hasPending => _pending.isNotEmpty;
  int get epoch => _epoch;
  bool isCurrent(int token) => token == _epoch;

  bool updateContext(C context) {
    final previous = _context;
    if (previous != null && sameContext(previous, context)) return false;
    _context = context;
    invalidate();
    return true;
  }

  void invalidate() {
    _epoch++;
    _pending.clear();
    _fetchedAt = null;
  }

  void discardExpired(DateTime now) {
    final fetchedAt = _fetchedAt;
    if (fetchedAt != null && now.difference(fetchedAt) >= maxAge) {
      _pending.clear();
      _fetchedAt = null;
    }
  }

  bool accept(int token, Iterable<T> items, DateTime fetchedAt) {
    if (!isCurrent(token)) return false;
    _pending.addAll(items);
    _fetchedAt = _pending.isEmpty ? null : fetchedAt;
    return true;
  }

  List<T> take(int limit) {
    final count = limit > 0 && limit < _pending.length
        ? limit
        : _pending.length;
    final result = _pending.sublist(0, count);
    _pending.removeRange(0, count);
    if (_pending.isEmpty) _fetchedAt = null;
    return result;
  }
}
