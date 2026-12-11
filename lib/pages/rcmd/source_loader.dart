import 'dart:async';

import 'package:PiliMax/http/loading_state.dart';

enum RecommendationSource { app, web }

class RecommendationSourceBatch<T> {
  const RecommendationSourceBatch(this.round, this.responses, {this.fetchedAt});

  final int round;
  final Map<RecommendationSource, LoadingState<List<T>>> responses;
  final DateTime? fetchedAt;
}

/// Starts both sources together but does not hold a usable list behind the
/// slower source. Each source is consumed once per round; the late result stays
/// available for the next batch instead of replacing already visible content.
class RecommendationSourceLoader<T> {
  RecommendationSourceLoader({
    DateTime Function()? clock,
    this.maxAge = const Duration(minutes: 30),
  }) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Duration maxAge;
  final _ready = <RecommendationSource, (LoadingState<List<T>>, DateTime)>{};
  final _remaining = <RecommendationSource>{};
  Completer<void> _changed = Completer<void>();
  int _generation = 0;
  int _round = 0;

  Future<RecommendationSourceBatch<T>> load(
    Future<LoadingState<List<T>>> Function(RecommendationSource source) fetch,
  ) async {
    if (_ready.values.any((entry) => _clock().difference(entry.$2) >= maxAge)) {
      invalidate();
    }
    final generation = _generation;
    if (_remaining.isEmpty) {
      _round++;
      _remaining.addAll(RecommendationSource.values);
      for (final source in RecommendationSource.values) {
        unawaited(_fetch(source, generation, fetch));
      }
    }
    while (generation == _generation &&
        !_ready.values.any(
          (entry) => entry.$1 is Success<List<T>> && entry.$1.data.isNotEmpty,
        ) &&
        _ready.length < _remaining.length) {
      await _changed.future;
    }
    if (generation != _generation) {
      return RecommendationSourceBatch(_round, const {});
    }
    final responses = <RecommendationSource, LoadingState<List<T>>>{};
    DateTime? fetchedAt;
    for (final source in RecommendationSource.values) {
      final response = _ready.remove(source);
      if (response != null) {
        responses[source] = response.$1;
        if (fetchedAt == null || response.$2.isBefore(fetchedAt)) {
          fetchedAt = response.$2;
        }
      }
    }
    _remaining.removeAll(responses.keys);
    return RecommendationSourceBatch(_round, responses, fetchedAt: fetchedAt);
  }

  Future<void> _fetch(
    RecommendationSource source,
    int generation,
    Future<LoadingState<List<T>>> Function(RecommendationSource source) fetch,
  ) async {
    LoadingState<List<T>> response;
    try {
      response = await fetch(source);
    } catch (error) {
      response = Error(error.toString());
    }
    if (generation != _generation) return;
    _ready[source] = (response, _clock());
    _notify();
  }

  void _notify() {
    final previous = _changed;
    _changed = Completer<void>();
    previous.complete();
  }

  void invalidate() {
    _generation++;
    _ready.clear();
    _remaining.clear();
    _notify();
  }
}
