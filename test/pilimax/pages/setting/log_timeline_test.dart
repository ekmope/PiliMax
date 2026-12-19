import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:PiliMax/pages/setting/pages/logs.dart';

void main() {
  testWidgets(
    'timeline expansion survives list recreation independently of scroll offset and tab',
    (tester) async {
      final bucket = PageStorageBucket();
      Widget page(int tab, int refresh) => MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: Scaffold(
          body: PageStorage(
            bucket: bucket,
            child: ListView(
              key: PageStorageKey<String>('logs-list-$tab'),
              children: [
                const SizedBox(height: 200),
                for (final id in ['a', 'b'])
                  LogTimeline(
                    key: ValueKey('$refresh-$id'),
                    tab: tab,
                    reportId: id,
                    title: Text(id),
                    children: [Text('detail-$id')],
                  ),
                const SizedBox(height: 1200),
              ],
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(0, 0));
      tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .jumpTo(100);
      await tester.pumpAndSettle();
      await tester.pumpWidget(page(0, 1));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('a'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('detail-a'), findsOneWidget);
      await tester.pumpWidget(page(1, 2));
      await tester.pumpAndSettle();
      expect(find.text('detail-a'), findsNothing);
      await tester.pumpWidget(page(0, 3));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('detail-a'), findsOneWidget);
      expect(find.text('detail-b'), findsNothing);
      expect(
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
        greaterThan(0),
      );
    },
  );
}
