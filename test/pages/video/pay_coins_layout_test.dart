import 'dart:typed_data';

import 'package:PiliMax/common/assets.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/pages/video/pay_coins/view.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  testWidgets(
    'lightning follows the coin selector across heights and fits short landscape',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      Finder asset(String path) => find.byWidgetPredicate(
        (w) {
          if (w is! Image) return false;
          final provider = w.image;
          final asset = provider is ResizeImage
              ? provider.imageProvider
              : provider;
          return asset is AssetImage && asset.assetName == path;
        },
      );
      Rect bounds(Finder widget) {
        final box = tester.renderObject<RenderBox>(widget);
        return Rect.fromPoints(
          box.localToGlobal(Offset.zero),
          box.localToGlobal(box.size.bottomRight(Offset.zero)),
        );
      }

      final offsets = <Offset>[];
      for (final size in [
        const Size(412, 720),
        const Size(412, 960),
        const Size(960, 412),
        const Size(720, 280),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PayCoinsPage(
                onPayCoin: (_, _) => fail('must not pay'),
                hasCoin: false,
                hasCopyright: true,
                loadTodayExp: () async => const Success(0),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(asset(Assets.thunder1), findsNothing);
        await tester.tap(asset(Assets.right));
        await tester.pumpAndSettle();
        await tester.tap(asset(Assets.gunSister));
        await tester.pump();
        for (
          var tick = 0;
          tick < 160 && asset(Assets.thunder1).evaluate().isEmpty;
          tick++
        ) {
          await tester.pump(const Duration(milliseconds: 1));
        }
        final selector = bounds(find.byType(PageView));
        for (final path in [
          Assets.thunder1,
          Assets.thunder2,
          Assets.thunder3,
        ]) {
          final flash = asset(path);
          expect(flash, findsOneWidget, reason: '$path at $size');
          final rect = bounds(flash);
          expect(rect.center.dx, closeTo(selector.center.dx, 0.01));
          expect(rect.width, greaterThan(100));
          expect(rect.height, greaterThan(0));
          expect(rect.top, greaterThanOrEqualTo(-0.01));
          expect(rect.left, greaterThanOrEqualTo(-0.01));
          expect(rect.right, lessThanOrEqualTo(size.width + 0.01));
          expect(rect.bottom, lessThanOrEqualTo(size.height + 0.01));
          if (size.width == 412) {
            offsets.add(rect.topCenter - selector.topCenter);
          }
          await tester.pump(const Duration(milliseconds: 16));
          await tester.pump();
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
      for (int i = 0; i < 3; i++) {
        expect(offsets[i].dy, lessThan(0));
        expect((offsets[i] - offsets[i + 3]).distance, lessThan(0.01));
      }
    },
  );
}
