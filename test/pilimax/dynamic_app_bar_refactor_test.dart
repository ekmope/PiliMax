import 'package:PiliMax/common/widgets/dynamic_sliver_app_bar/dynamic_sliver_app_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('dynamic app bar remeasures content after a size change', (
    tester,
  ) async {
    var measured = 0.0;
    Widget page(double height) => MaterialApp(
      home: Scaffold(
        body: CustomScrollView(
          slivers: [
            DynamicSliverAppBar.medium(
              title: const Text('profile'),
              layoutCallback: (height, _) => measured = height,
              flexibleSpace: SizedBox(height: height),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 1000)),
          ],
        ),
      ),
    );
    await tester.pumpWidget(page(240));
    await tester.pumpAndSettle();
    final initial = measured;
    expect(initial.isFinite, isTrue);
    expect(initial, greaterThan(0));
    await tester.pumpWidget(page(360));
    await tester.pumpAndSettle();
    expect(measured, greaterThan(initial));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
