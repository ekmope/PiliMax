import 'dart:io';

import 'package:PiliMax/common/widgets/image/network_img_layer.dart';
import 'package:PiliMax/models/common/image_type.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const cover = 'https://i0.hdslb.com/bfs/archive/cover.jpg';
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('pilimax-image-size-');
    Hive.init('${directory.path}/settings');
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.localCache = await Hive.openBox<dynamic>('localcache');
    GStorage.video = await Hive.openBox<dynamic>('video');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  setUp(() => GlobalData().imgQuality = 10);

  Future<CachedNetworkImage> mount(
    WidgetTester tester, {
    bool useThumbnailSize = true,
    double width = 180,
    double height = 101.25,
    double dpr = 3,
    int quality = 1,
    ImageType type = ImageType.def,
    String src = cover,
  }) async {
    late CachedNetworkImage image;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(devicePixelRatio: dpr),
          child: Builder(
            builder: (context) {
              // Inspect the real layer's configured provider before mounting
              // the provider: transport, disk caching and decoding are unrelated
              // to whether this layout sends a correctly sized CDN request.
              image = NetworkImgLayer(
                src: src,
                width: width,
                height: height,
                quality: quality,
                type: type,
                clip: false,
                useThumbnailSize: useThumbnailSize,
              ).build(context) as CachedNetworkImage;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
    return image;
  }

  testWidgets(
    'landscape cover requests DPR-sized network image, not just decode cache',
    (
      tester,
    ) async {
      final image = await mount(tester);
      expect(image.imageUrl, '$cover@320h_10q.webp');
      expect(image.isCacheWidth, isFalse);
      expect(image.width, 180);
      expect(image.height, 101.25);
    },
  );

  testWidgets(
    'portrait cover sizes by width and preserves configured quality',
    (
      tester,
    ) async {
      final image = await mount(tester, width: 160, height: 240, quality: 80);
      expect(image.imageUrl, '$cover@512w_80q.webp');
      expect(image.isCacheWidth, isTrue);
    },
  );

  testWidgets(
    'existing callers remain opt-in and full-size requests remain original',
    (
      tester,
    ) async {
      final normal = await mount(tester, useThumbnailSize: false);
      expect(normal.imageUrl, '$cover@10q.webp');
      final original = await mount(tester, quality: 100);
      expect(original.imageUrl, cover);
    },
  );

  for (final type in [ImageType.avatar, ImageType.emote]) {
    testWidgets('$type keeps its existing URL even when opted in', (
      tester,
    ) async {
      final image = await mount(tester, type: type);
      expect(image.imageUrl, '$cover@10q.webp');
    });
  }

  testWidgets('preserves pre-sized cover URLs', (tester) async {
    final image = await mount(tester, src: '$cover@672w_378h_1c.webp');
    expect(image.imageUrl, '$cover@672w_378h_1c_10q.webp');
  });

  testWidgets('preserves query parameters and fragments at all qualities', (
    tester,
  ) async {
    for (final suffix in ['?x=1&name=a%2Bb', '#frame', '@300w.webp?x=1']) {
      final url = '$cover$suffix';
      for (final quality in [10, 100]) {
        final image = await mount(tester, src: url, quality: quality);
        expect(image.imageUrl, url);
      }
    }
  });

  testWidgets('maximum picture quality keeps the original cover URL', (
    tester,
  ) async {
    GlobalData().imgQuality = 100;
    final image = await mount(tester);
    expect(image.imageUrl, cover);
  });
}
