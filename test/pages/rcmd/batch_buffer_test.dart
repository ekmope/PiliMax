import 'dart:async';

import 'package:PiliMax/pages/rcmd/batch_buffer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('batch limits, context replacement and stale completions', () async {
    final now = DateTime.utc(2026, 12, 11);
    final buffer = RecommendationBatchBuffer<int, String>(
      sameContext: (a, b) => a == b,
    )..updateContext('account-a/filter-a');
    final first = buffer.epoch;
    _check(buffer.accept(first, [1, 2, 3, 4], now), 'accept current request');
    final batch = buffer.take(2);
    _check(batch.join(',') == '1,2', 'respect per-delivery limit');
    batch.add(100);
    _check(
      buffer.take(1).single == 3,
      'batch is independent of queued remainder',
    );
    _check(buffer.take(0).single == 4, 'zero limit drains pending results');
    _check(!buffer.hasPending, 'empty remainder after drain');

    buffer.accept(first, [5, 6], now);
    _check(
      !buffer.updateContext('account-a/filter-a'),
      'unchanged context preserves queue',
    );
    _check(buffer.take(1).single == 5, 'unchanged context retains next item');
    buffer.updateContext('account-b/filter-a');
    _check(!buffer.hasPending, 'account switch drops queued recommendations');
    _check(
      !buffer.accept(first, [99], now),
      'old request cannot repopulate queue',
    );

    final current = buffer.epoch;
    final delayed = Completer<List<int>>();
    final lateFetch = delayed.future.then(
      (items) => buffer.accept(current, items, now),
    );
    buffer.updateContext('account-b/stricter-filter');
    buffer.accept(buffer.epoch, [8], now);
    delayed.complete([7]);
    _check(
      !await lateFetch,
      'filter change rejects an asynchronous stale completion',
    );
    _check(
      buffer.take(0).single == 8,
      'stale completion cannot override fresh content',
    );

    buffer.accept(buffer.epoch, [9, 10], now);
    buffer.discardExpired(now.add(const Duration(minutes: 29)));
    _check(buffer.take(1).single == 9, 'unexpired data remains available');
    buffer.discardExpired(now.add(const Duration(minutes: 30)));
    _check(
      !buffer.hasPending,
      'taking a batch does not extend stale-page lifetime',
    );
    final closed = buffer.epoch;
    buffer.invalidate();
    _check(
      !buffer.accept(closed, [11], now),
      'disposal invalidates outstanding fetches',
    );
  });
}

void _check(bool condition, String reason) {
  if (!condition) throw StateError(reason);
}
