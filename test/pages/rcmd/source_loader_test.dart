import 'dart:async';

import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/pages/rcmd/source_loader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'late ready data expires under the same 30 minute batch lifetime',
    () async {
      var now = DateTime.utc(2026, 12, 11);
      final loader = RecommendationSourceLoader<int>(clock: () => now);
      final web = Completer<LoadingState<List<int>>>();
      final first = await loader.load(
        (source) => source == RecommendationSource.app
            ? Future.value(const Success([1]))
            : web.future,
      );
      web.complete(const Success([2]));
      await Future<void>.delayed(Duration.zero);
      now = now.add(const Duration(minutes: 30));
      final requests = <RecommendationSource>[];
      final next = await loader.load((source) async {
        requests.add(source);
        return const Success([3]);
      });
      expect(requests, RecommendationSource.values);
      expect(next.round, greaterThan(first.round));
      expect(
        next.responses.values.every((state) => state.data.single == 3),
        isTrue,
      );
    },
  );

  test('first usable source displays before slower source completes', () async {
    final loader = RecommendationSourceLoader<int>();
    final app = Completer<LoadingState<List<int>>>();
    final web = Completer<LoadingState<List<int>>>();
    final calls = <RecommendationSource>[];
    Future<LoadingState<List<int>>> fetch(RecommendationSource source) {
      calls.add(source);
      return source == RecommendationSource.app ? app.future : web.future;
    }

    final first = loader.load(fetch);
    expect(calls, RecommendationSource.values);
    app.complete(const Success([1, 2]));
    final batch = await first;
    expect(batch.responses.keys, [RecommendationSource.app]);
    expect(web.isCompleted, isFalse);

    final second = loader.load(fetch);
    expect(
      calls,
      RecommendationSource.values,
      reason: 'do not request another page before consuming the late source',
    );
    web.complete(const Success([3, 4]));
    final late = await second;
    expect(late.round, batch.round);
    expect(late.responses[RecommendationSource.web]!.data, [3, 4]);
    expect(late.responses.containsKey(RecommendationSource.app), isFalse);
  });

  test('web source can win and fast completed lists share a round', () async {
    final loader = RecommendationSourceLoader<int>();
    final app = Completer<LoadingState<List<int>>>();
    final first = loader.load(
      (source) => source == RecommendationSource.app
          ? app.future
          : Future.value(const Success([2])),
    );
    final web = await first;
    expect(web.responses.keys, [RecommendationSource.web]);
    app.complete(const Success([1]));
    final appBatch = await loader.load(
      (_) => throw StateError('duplicate fetch'),
    );
    expect(appBatch.round, web.round);
    expect(appBatch.responses.keys, [RecommendationSource.app]);

    final next = await loader.load(
      (source) async => Success([source == RecommendationSource.app ? 3 : 4]),
    );
    expect(next.round, greaterThan(web.round));
    expect(next.responses.keys, RecommendationSource.values);
  });

  for (final firstResult in <LoadingState<List<int>>>[
    const Success(<int>[]),
    const Error('App offline'),
  ]) {
    test(
      'empty or failed first source waits for usable result: $firstResult',
      () async {
        final loader = RecommendationSourceLoader<int>();
        final web = Completer<LoadingState<List<int>>>();
        var returned = false;
        final result = loader
            .load(
              (source) => source == RecommendationSource.app
                  ? Future.value(firstResult)
                  : web.future,
            )
            .then((batch) {
              returned = true;
              return batch;
            });
        await Future<void>.delayed(Duration.zero);
        expect(returned, isFalse);
        web.complete(const Success([5]));
        expect((await result).responses.keys, RecommendationSource.values);
      },
    );
  }

  test(
    'both failed or empty sources complete without waiting forever',
    () async {
      final loader = RecommendationSourceLoader<int>();
      final result = await loader.load(
        (source) async => source == RecommendationSource.app
            ? const Success([])
            : const Error('offline'),
      );
      expect(result.responses.length, 2);
      final next = await loader.load((_) async => const Success([7]));
      expect(next.round, greaterThan(result.round));
    },
  );

  test(
    'thrown transport failure becomes a result while other source succeeds',
    () async {
      final loader = RecommendationSourceLoader<int>();
      final result = await loader.load((source) async {
        if (source == RecommendationSource.app) throw StateError('offline');
        return const Success([8]);
      });
      expect(result.responses[RecommendationSource.app], isA<Error>());
      expect(result.responses[RecommendationSource.web]!.data, [8]);
    },
  );

  test(
    'context invalidation drops late responses and releases waiting callers',
    () async {
      final loader = RecommendationSourceLoader<int>();
      final stale = <Completer<LoadingState<List<int>>>>[
        Completer(),
        Completer(),
      ];
      final old = loader.load((source) => stale[source.index].future);
      loader.invalidate();
      expect((await old).responses, isEmpty);
      final current = await loader.load((_) async => const Success([9]));
      expect(
        current.responses.values.every((state) => state.data.single == 9),
        isTrue,
      );
      stale[0].complete(const Success([100]));
      stale[1].complete(const Success([101]));
      await Future<void>.delayed(Duration.zero);
      final next = await loader.load((_) async => const Success([10]));
      expect(
        next.responses.values.every((state) => state.data.single == 10),
        isTrue,
      );
    },
  );
}
