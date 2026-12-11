import 'dart:async';

import 'package:PiliMax/pages/rcmd/batch_buffer.dart';
import 'package:PiliMax/pages/rcmd/batch_load_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'short clamped list loads another bounded batch without scrolling',
    (tester) async {
      final batches = RecommendationBatchBuffer<int, String>(
        sameContext: (a, b) => a == b,
      )..updateContext('account');
      batches.accept(batches.epoch, [1, 2, 3], DateTime.now());
      final visible = batches.take(1);
      final scroll = ScrollController();
      final delivery = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: StatefulBuilder(
            builder: (context, setState) => CustomScrollView(
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverList.list(
                  children: [
                    for (final item in visible)
                      SizedBox(height: 60, child: Text('item $item')),
                  ],
                ),
                SliverToBoxAdapter(
                  child: RecommendationBatchLoadButton(
                    onLoadMore: () async {
                      calls++;
                      await delivery.future;
                      setState(() => visible.addAll(batches.take(1)));
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(scroll.position.maxScrollExtent, 0);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, 0);
      expect(calls, 0);
      await tester.tap(find.text('加载下一批'));
      await tester.pump();
      expect(find.text('加载中…'), findsOneWidget);
      await tester.tap(find.text('加载中…'));
      expect(calls, 1);
      delivery.complete();
      await tester.pumpAndSettle();
      expect(find.text('item 2'), findsOneWidget);
      expect(find.text('item 3'), findsNothing);
      expect(visible, [1, 2]);
      expect(scroll.position.maxScrollExtent, 0);
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
    },
  );

  testWidgets(
    'failed request re-enables action and a completed request can unmount',
    (tester) async {
      var calls = 0;
      final pending = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(
          home: RecommendationBatchLoadButton(
            onLoadMore: () {
              calls++;
              return calls == 1
                  ? Future.error(StateError('request failed'))
                  : pending.future;
            },
          ),
        ),
      );
      await tester.tap(find.text('加载下一批'));
      await tester.pumpAndSettle();
      expect(find.text('加载失败，点击重试'), findsOneWidget);
      await tester.tap(find.text('加载失败，点击重试'));
      await tester.pump();
      expect(calls, 2);
      await tester.pumpWidget(const SizedBox());
      pending.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
