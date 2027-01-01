import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:PiliMax/pages/video/controller.dart';
import 'package:PiliMax/pages/video/introduction/ugc/controller.dart';
import 'package:PiliMax/pages/video/introduction/ugc/widgets/page.dart';
import 'package:PiliMax/models_new/video/video_detail/page.dart';
import 'package:PiliMax/models_new/video/video_detail/episode.dart';

class FakeVideo extends GetxController implements VideoDetailController {
  @override
  final String heroTag = 'test-tag';
  @override
  int aid = 777;
  @override
  String bvid = 'this-video';
  @override
  final RxInt cid = 22.obs;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeIntro implements UgcIntroController {
  @override
  final RxInt cid = 1.obs;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  setUp(() {
    Get.testMode = true;
  });
  tearDown(Get.reset);
  final parts = List.generate(
    30,
    (i) => Part(page: i + 1, cid: i + 1, part: 'part$i'),
  );
  test('prefer the parent containing the current CID when the season pointer is missing or stale', () {
    final episodes = [EpisodeItem(cid: 90), EpisodeItem(cid: 1, pages: parts)];
    expect(resolveDownloadPanelIndex(episodes, 22, 22), 1);
    expect(resolveDownloadPanelIndex(episodes, 90, 22), 1);
    expect(resolveDownloadPanelIndex(episodes, 90, 90), 0);
    expect(resolveDownloadPanelIndex(episodes, 111, 111), -1);
  });
  testWidgets(
    'only the current parent highlights and scrolls to the actual part on open or CID change',
    (tester) async {
      final video = FakeVideo();
      Get.put<VideoDetailController>(video, tag: video.heroTag);
      final cached = {22};
      int? selected;
      Future<void> show(bool current) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PagesPanel(
                list: parts,
                heroTag: video.heroTag,
                bvid: video.bvid,
                ugcIntroController: FakeIntro(),
                cidSet: cached,
                currentParent: current,
                onDownload: (part) {
                  selected = part.cid;
                  return false;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(true);
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      final dynamic pages = tester.state(find.byType(PagesPanel));
      Finder indicator() => find.byWidgetPredicate(
        (w) => w is Image && w.semanticLabel == '正在播放：',
      );
      void expectVisible(int index) {
        expect(pages.pageIndex, index);
        expect(indicator(), findsOneWidget);
        final rect = tester.getRect(indicator());
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(scroll.viewportDimension));
      }

      expectVisible(21);
      expect(scroll.pixels, greaterThan(0));
      await tester.tap(indicator());
      expect(selected, 22);
      expect(cached, {22});
      for (final cid in [1, 30]) {
        video.cid.value = cid;
        await tester.pumpAndSettle();
        expectVisible(cid - 1);
      }
      video.cid.value = 404;
      await tester.pumpAndSettle();
      expect(pages.pageIndex, -1);
      expect(indicator(), findsNothing);
      await show(false);
      video.cid.value = 22;
      await tester.pumpAndSettle();
      expect(pages.pageIndex, -1);
      expect(indicator(), findsNothing);
      await show(true);
      expectVisible(21);
      expect(tester.takeException(), isNull);
    },
  );
}
