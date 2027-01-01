import 'package:PiliMax/pages/danmaku/viewport.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('resize uses the painted area and preserves masks and gestures', (
    tester,
  ) async {
    late DanmakuController<int> controller;
    var controllers = 0;
    var taps = 0;
    Future<void> mount(Size size) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 2),
          child: Center(
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => taps++,
                  ),
                  DanmakuViewport<int>(
                    size: const Size(1920, 1080),
                    option: const DanmakuOption(
                      safeArea: true,
                      massiveMode: true,
                    ),
                    createdController: (value) {
                      controllers++;
                      controller = value;
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await mount(const Size(320, 180));
    final tracks = controller.trackCount;
    expect(tracks, greaterThan(0));
    expect(
      controller.addDanmaku(
        DanmakuContentItem('test', type: DanmakuItemType.top, extra: 7),
      ),
      isTrue,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    const point = Offset(160, 8);
    final screen = find.byType(DanmakuScreen<int>);
    expect(
      tester.widget<DanmakuScreen<int>>(screen).size,
      const Size(320, 180),
    );
    expect(controller.findSingleDanmaku(point)?.$2.content.extra, 7);
    controller.setMask(Path()..addRect(const Rect.fromLTWH(100, 0, 120, 40)));
    await tester.pump();
    expect(controller.findSingleDanmaku(point), isNull);
    await tester.tapAt(tester.getTopLeft(screen) + point);
    controller.setMask(null);
    await tester.pump();
    expect(controller.findSingleDanmaku(point)?.$2.content.extra, 7);
    await tester.tapAt(tester.getTopLeft(screen) + point);
    expect(taps, 2);
    await mount(const Size(640, 360));
    expect(controller.trackCount, greaterThan(tracks));
    await mount(const Size(160, 1));
    expect(controller.trackCount, 0);
    expect(
      controller.addDanmaku(DanmakuContentItem('tiny', selfSend: true)),
      isFalse,
    );
    expect(controller.addDanmaku(DanmakuContentItem('massive')), isFalse);
    await mount(const Size(320, 180));
    expect(controller.trackCount, tracks);
    expect(controllers, 1);
    expect(tester.takeException(), isNull);
  });
}
