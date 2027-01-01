import 'package:PiliMax/common/widgets/sliver/video_header.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piliplus_share/video_box_constraints.dart';

void main() {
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
