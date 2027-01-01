import 'dart:io';

import 'package:PiliMax/common/widgets/image_viewer/gallery_viewer.dart';
import 'package:PiliMax/common/widgets/image_viewer/image.dart' as img;
import 'package:PiliMax/common/widgets/image_viewer/loading_indicator.dart'
    as app;
import 'package:PiliMax/models/common/image_preview_type.dart';
import 'package:PiliMax/pages/setting/models/style_settings.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:PiliMax/utils/image_utils.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class FakeDownload extends ImageStreamCompleter {
  void progress(int count) {
    reportImageChunkEvent(
      ImageChunkEvent(cumulativeBytesLoaded: count, expectedTotalBytes: 100),
    );
  }
}

void main() {
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pilimax-tag-check-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.video = await Hive.openBox('video');
    await GStorage.setting.put(SettingBoxKey.buvid, 'test-buvid');
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  testWidgets(
    '3868 real settings switch and gallery with 50% download progress',
    (tester) async {
      expect(Pref.showImageViewProgress, true);
      GlobalData().imgQuality = 100;
      Future<void> check(String suffix, bool enabled) async {
        final url = 'https://i0.hdslb.com/bfs/archive/mock$suffix.jpg';
        final stream = FakeDownload();
        final cache = PaintingBinding.instance.imageCache;
        final key = CachedNetworkImageProvider(url);
        cache.putIfAbsent(key, () => stream);
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: Get.key,
            home: GalleryViewer(
              quality: 100,
              sources: [SourceModel(url: url, width: 320, height: 240)],
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 450));
        final photo = tester.widget<img.Image>(find.byType(img.Image));
        expect(
          (photo.image as CachedNetworkImageProvider).url,
          ImageUtils.thumbnailUrl(url),
        );
        expect(photo.loadingBuilder != null, enabled);
        stream.progress(50);
        await tester.pump();
        expect(
          find.byType(app.LoadingIndicator),
          enabled ? findsOneWidget : findsNothing,
        );
        if (enabled) {
          expect(
            tester
                .widget<app.LoadingIndicator>(find.byType(app.LoadingIndicator))
                .progress,
            0.5,
          );
        }
        stream.progress(100);
        await tester.pump();
        expect(find.byType(app.LoadingIndicator), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 310));
        cache.evict(key);
      }

      await check('on', true);
      final tile = styleSettings
          .firstWhere((s) => s.title == '查看大图时显示加载进度条')
          .widget;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: tile)));
      final toggle = tester.widget<Switch>(find.byType(Switch));
      expect(toggle.value, true);
      await tester.runAsync(() async {
        toggle.onChanged!(false);
        await GStorage.setting.flush();
      });
      await tester.pump();
      expect(Pref.showImageViewProgress, false);
      await tester.pumpWidget(const SizedBox.shrink());
      await check('off', false);
    },
  );
}
