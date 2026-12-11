import 'package:PiliMax/pages/common/common_controller.dart';
import 'package:PiliMax/utils/extension/scroll_controller_ext.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _RefreshPage with ScrollOrRefreshMixin {
  _RefreshPage(this.scrollController);

  @override
  final ScrollController scrollController;
  int refreshes = 0;

  @override
  Future<void> onRefresh() async => refreshes++;
}

Widget _scrollView(ScrollController controller) => Directionality(
  textDirection: TextDirection.ltr,
  child: CustomScrollView(
    controller: controller,
    slivers: const [SliverToBoxAdapter(child: SizedBox(height: 20000))],
  ),
);

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    EasyThrottle.cancelAll();
  });

  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.windows,
    TargetPlatform.macOS,
    TargetPlatform.linux,
  ]) {
    testWidgets('$platform attach before layout does not block refresh', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      late ScrollController controller;
      late _RefreshPage page;
      final readiness = <(bool, bool, bool)>[];
      controller = ScrollController(
        onAttach: (position) {
          readiness.add((
            position.hasPixels,
            position.hasViewportDimension,
            position.hasContentDimensions,
          ));
          controller
            ..animTo(50)
            ..animToTop()
            ..jumpToTop();
          page.toTopOrRefresh();
        },
      );
      page = _RefreshPage(controller);
      await tester.pumpWidget(_scrollView(controller));
      expect(readiness.single, (true, false, false));
      expect(page.refreshes, 1);
      expect(tester.takeException(), isNull);
      expect(controller.position.pixels, 0);
      EasyThrottle.cancelAll();
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('ready controller animates nearby and jumps far away', (
    tester,
  ) async {
    final controller = ScrollController();
    await tester.pumpWidget(_scrollView(controller));
    controller
      ..jumpTo(500)
      ..animToTop();
    expect(controller.offset, 500);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(controller.offset, 0);

    controller.animTo(10000);
    expect(controller.offset, 10000);
    controller.jumpToTop();
    expect(controller.offset, 0);
    controller.animTo(100, duration: Duration.zero);
    expect(controller.offset, 100);
    controller.animTo(double.nan);
    expect(controller.offset, 100);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    // No deferred scroll work survives detachment or disposal.
    controller
      ..animToTop()
      ..jumpToTop()
      ..dispose();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('multiple attached positions are left untouched', (tester) async {
    final controller = ScrollController();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            Expanded(child: _scrollView(controller)),
            Expanded(child: _scrollView(controller)),
          ],
        ),
      ),
    );
    expect(controller.positions, hasLength(2));
    for (final position in controller.positions) {
      position.jumpTo(100);
    }
    controller
      ..animToTop()
      ..jumpToTop();
    expect(controller.positions.map((position) => position.pixels), [100, 100]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('zero viewport is not scroll-ready', (tester) async {
    final controller = ScrollController();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 100,
            height: 0,
            child: _scrollView(controller),
          ),
        ),
      ),
    );
    controller
      ..animTo(100)
      ..jumpToTop();
    expect(controller.position.viewportDimension, 0);
    expect(controller.offset, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
