import 'package:PiliMax/pages/video/widgets/video_bottom_sheet_layout.dart';
import 'package:PiliMax/plugin/pl_player/widgets/screenshot_layout.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('video sheet layout updates its width after a resize', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const childKey = ValueKey('video-sheet-child');

    Widget buildLayout({required double maxWidth}) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 1000,
            height: 600,
            child: VideoBottomSheetLayout(
              maxWidth: maxWidth,
              child: const SizedBox.expand(key: childKey),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(buildLayout(maxWidth: 400));
    expect(tester.getSize(find.byKey(childKey)), const Size(400, 600));

    await tester.pumpWidget(buildLayout(maxWidth: 600));
    expect(tester.getSize(find.byKey(childKey)), const Size(500, 600));
    expect(tester.getTopLeft(find.byKey(childKey)).dx, 500);
  });

  testWidgets('screenshot layout keeps the preview inside its hit bounds', (
    tester,
  ) async {
    var tapped = false;
    const childKey = ValueKey('screenshot-preview');
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 600,
          height: 400,
          child: GestureDetector(
            onTap: () => tapped = true,
            child: const ScreenshotLayout(
              color: Color(0xFF000000),
              child: SizedBox(
                key: childKey,
                width: 120,
                height: 80,
                child: ColoredBox(color: Color(0xFF112233)),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tapAt(tester.getCenter(find.byKey(childKey)));
    expect(tapped, isTrue);

    tapped = false;
    final topLeft = tester.getTopLeft(find.byKey(childKey));
    await tester.tapAt(topLeft + const Offset(-4, -4));
    expect(tapped, isTrue);

    tapped = false;
    await tester.tapAt(const Offset(5, 5));
    expect(tapped, isFalse);
  });
}
