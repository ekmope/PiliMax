import 'package:PiliMax/common/widgets/sliver/video_header.dart';
import 'package:PiliMax/pages/video/widgets/video_layout_constraints.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as material;
import 'package:piliplus_share/video_box_constraints.dart';

void main() {
  testWidgets(
    'Android landscape fills the first frame with stale portrait insets',
    (
      tester,
    ) async {
      const player = ValueKey('fullscreen-video');
      const portrait = Size(360, 792);
      const landscape = Size(792, 360);
      const statusBar = EdgeInsets.only(top: 40);
      const cutout = EdgeInsets.only(left: 40);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      Future<VideoPageViewport> layout(
        Size size,
        EdgeInsets insets, {
        required bool fullscreen,
        bool enteringFullscreen = false,
      }) async {
        await tester.binding.setSurfaceSize(size);
        final viewport = VideoPageViewport(
          height: size.height,
          padding: insets,
          removeSafeArea: false,
          android: true,
          landscape: size.width > size.height,
          fullscreen: fullscreen,
          enteringFullscreen: enteringFullscreen,
        );
        await tester.pumpWidget(
          material.MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                padding: insets,
                viewPadding: insets,
              ),
              child: material.Scaffold(
                appBar: viewport.hideAppBar
                    ? null
                    : material.AppBar(toolbarHeight: 0),
                body: CustomScrollView(
                  slivers: [
                    VideoHeader(
                      ratio: 16 / 9,
                      isVertical: false,
                      isFullScreen: viewport.fullscreen,
                      padding: EdgeInsets.only(top: viewport.top),
                      callback: (_, _, _) {},
                      onScrollRatioChanged: (_) {},
                      child: const SizedBox.expand(key: player),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        return viewport;
      }

      await layout(portrait, statusBar, fullscreen: false);
      expect(tester.getTopLeft(find.byKey(player)).dy, 40);
      final entering = await layout(
        landscape,
        statusBar,
        fullscreen: false,
        enteringFullscreen: true,
      );
      expect(entering.fullscreen, isTrue);
      expect(tester.getRect(find.byKey(player)), Offset.zero & landscape);
      for (final insets in [statusBar, cutout, EdgeInsets.zero, statusBar]) {
        final viewport = await layout(landscape, insets, fullscreen: true);
        expect(tester.getRect(find.byKey(player)), Offset.zero & landscape);
        expect(viewport.bodyHeight, landscape.height);
        expect(viewport.splitHeight, landscape.height);
        expect(
          MediaQuery.viewPaddingOf(tester.element(find.byKey(player))).left,
          insets.left,
        );
      }
      await layout(portrait, statusBar, fullscreen: false);
      expect(tester.getTopLeft(find.byKey(player)).dy, 40);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'non-immersive, portrait and non-Android layouts retain their insets',
    () {
      VideoPageViewport viewport({
        bool android = true,
        bool fullscreen = true,
        bool landscape = true,
        bool removeSafeArea = false,
      }) => VideoPageViewport(
        height: 360,
        padding: const EdgeInsets.only(top: 40, bottom: 12),
        removeSafeArea: removeSafeArea,
        android: android,
        landscape: landscape,
        fullscreen: fullscreen,
      );
      for (final layout in [
        viewport(android: false),
        viewport(landscape: false),
        viewport(fullscreen: false),
      ]) {
        expect(layout.hideAppBar, isFalse);
        expect(layout.bodyHeight, 320);
        expect(layout.splitHeight, 308);
      }
      final immersive = viewport(landscape: false, removeSafeArea: true);
      expect(immersive.hideAppBar, isTrue);
      expect(immersive.bodyHeight, 360);
      expect(immersive.splitHeight, 360);
    },
  );

  testWidgets(
    'header publishes render constraints through resize and fullscreen',
    (tester) async {
      VideoBoxConstraints? received;
      var actual = 0.0;
      var minimum = 0.0;
      var maximum = 0.0;
      Widget page(bool vertical, bool fullscreen, double ratio) =>
          Directionality(
            textDirection: TextDirection.ltr,
            child: CustomScrollView(
              slivers: [
                VideoHeader(
                  ratio: ratio,
                  isVertical: vertical,
                  isFullScreen: fullscreen,
                  padding: EdgeInsets.zero,
                  callback: (height, min, max) {
                    actual = height;
                    minimum = min;
                    maximum = max;
                  },
                  onScrollRatioChanged: (ratio) =>
                      expect(ratio.isFinite, isTrue),
                  child: LayoutBuilder(
                    builder: (_, constraints) {
                      received = constraints as VideoBoxConstraints;
                      return const SizedBox.expand();
                    },
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 1000)),
              ],
            ),
          );
      await tester.pumpWidget(page(false, false, 16 / 9));
      expect(received!.videoHeight, minimum);
      expect(actual, minimum);
      await tester.pumpWidget(page(true, false, 9 / 16));
      expect(received!.videoHeight, maximum);
      expect(actual, maximum);
      expect(maximum, greaterThanOrEqualTo(minimum));
      await tester.pumpWidget(page(false, true, 16 / 9));
      expect(received!.videoHeight, 600);
      await tester.pumpWidget(page(false, false, double.nan));
      expect(received!.videoHeight.isFinite, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
