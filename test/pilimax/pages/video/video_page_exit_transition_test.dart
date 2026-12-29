import 'package:flutter/rendering.dart' show ShaderMaskLayer;
import 'package:PiliMax/pilimax/common/widgets/video_card/video_transition_registry.dart';
import 'package:PiliMax/pilimax/pages/video/video_page_transitions_builder.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('mid-drag keeps details opaque until the clip passes them', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: VideoPageExitTransition(
          progress: .5,
          handoff: 0,
          returnTarget: VideoReturnTarget(
            rect: Rect.fromLTWH(0, 30, 160, 160),
            visibleRect: Rect.fromLTWH(0, 30, 160, 160),
            mediaRect: Rect.fromLTWH(0, 30, 160, 90),
            mediaVisibleRect: Rect.fromLTWH(0, 30, 160, 90),
            borderRadius: BorderRadius.all(Radius.circular(8)),
            layout: VideoTransitionSourceLayout.verticalCard,
          ),
          playerRect: Rect.fromLTWH(0, 0, 800, 450),
          child: ColoredBox(color: Colors.black),
        ),
      ),
    );
    final exit = find.byType(VideoPageExitTransition);
    Finder inside(Type type) =>
        find.descendant(of: exit, matching: find.byType(type));
    final matrix = tester.widget<Transform>(inside(Transform)).transform;
    final bottom = matrix.storage[13] + 450 * matrix.storage[5];
    final clip = tester
        .widget<ClipRRect>(inside(ClipRRect))
        .clipper!
        .getClip(const Size(800, 600));
    expect(clip.bottom, greaterThan(bottom));
    expect(clip.bottom, lessThan(bottom + 150 * matrix.storage[5]));
    expect(tester.widget<Opacity>(inside(Opacity)).opacity, 1);
    expect(inside(ClipRect), findsNothing);
    expect(tester.layers.whereType<ShaderMaskLayer>(), isEmpty);
  });

  testWidgets(
    'return reveals the original card without painting duplicate metadata',
    (tester) async {
      for (final layout in [
        VideoTransitionSourceLayout.verticalCard,
        VideoTransitionSourceLayout.horizontalRow,
      ]) {
        final row = layout == VideoTransitionSourceLayout.horizontalRow;
        final target = VideoReturnTarget(
          rect: Rect.fromLTWH(0, 30, row ? 360 : 160, row ? 90 : 160),
          visibleRect: const Rect.fromLTWH(0, 30, 360, 160),
          mediaRect: const Rect.fromLTWH(0, 30, 160, 90),
          mediaVisibleRect: const Rect.fromLTWH(0, 30, 160, 90),
          borderRadius: BorderRadius.zero,
          layout: layout,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Stack(
              fit: StackFit.expand,
              children: [
                const Text('original'),
                VideoPageExitTransition(
                  handoff: 0,
                  progress: .96,
                  returnTarget: target,
                  playerRect: const Rect.fromLTWH(0, 0, 800, 450),
                  child: const ColoredBox(color: Colors.black),
                ),
              ],
            ),
          ),
        );
        final exit = find.byType(VideoPageExitTransition);
        Finder inside(Type type) =>
            find.descendant(of: exit, matching: find.byType(type));
        expect(inside(ClipRect), findsNothing);
        final rounded = tester.widget<ClipRRect>(inside(ClipRRect));
        final clip = rounded.clipper!.getClip(const Size(800, 600)).outerRect;
        // Beyond 69%, the clip hugs the moving player, without cutting it.
        final matrix = tester.widget<Transform>(inside(Transform)).transform;
        expect(
          clip.bottom,
          closeTo(matrix.storage[13] + 450 * matrix.storage[5], .001),
        );
        expect(tester.widget<Opacity>(inside(Opacity)).opacity, 1);
        expect(find.text('original'), findsOneWidget);
        expect(find.byType(Transform), findsWidgets);
      }
    },
  );
  testWidgets(
    'keeps a responsive-reflow exit live in one unscaled transform',
    (tester) async {
      const target = VideoReturnTarget(
        rect: Rect.fromLTWH(16, 96, 368, 160),
        visibleRect: Rect.fromLTWH(16, 96, 368, 160),
        borderRadius: BorderRadius.all(Radius.circular(8)),
        layout: VideoTransitionSourceLayout.horizontalRow,
        isResponsiveReflow: true,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox.expand(
              child: VideoPageExitTransition(
                handoff: 0,
                progress: 0.5,
                returnTarget: target,
                child: ColoredBox(color: Colors.black),
              ),
            ),
          ),
        ),
      );

      final transformFinder = find.descendant(
        of: find.byType(VideoPageExitTransition),
        matching: find.byType(Transform),
      );
      expect(transformFinder, findsOneWidget);
      final matrix = tester.widget<Transform>(transformFinder).transform;
      expect(matrix.storage[0], 1);
      expect(matrix.storage[5], 1);
      expect(matrix.storage[12], 0);
      expect(matrix.storage[13], 0);
    },
  );
}
