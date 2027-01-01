import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:PiliMax/pages/video/introduction/ugc/controller.dart';
import 'package:PiliMax/pages/video/introduction/pgc/controller.dart';
import 'package:PiliMax/pages/video/controller.dart';
import 'package:PiliMax/utils/theme_utils.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:hive_ce/hive.dart';

class UG extends UgcIntroController {
  @override
  bool get isLogin => false;
}

class PG extends PgcIntroController {
  @override
  bool get isLogin => false;
}

class Playback extends GetxController implements VideoDetailController {
  @override
  String playedTimePos = '';
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pilimax-extended-audit-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    await GStorage.setting.put(SettingBoxKey.buvid, 'tester');
    ThemeUtils.themeMode = ThemeMode.light;
    ThemeUtils.lightTheme = ThemeData.light();
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  testWidgets(
    '3862: ordinary and timed copies use the selected episode and never change the normal URL',
    (tester) async {
      Get.testMode = true;
      addTearDown(Get.reset);
      final playback = Playback();
      Get.put<VideoDetailController>(playback, tag: 'test');
      final ug = UG()
        ..heroTag = 'test'
        ..bvid = 'BVtest';
      final pg = PG()
        ..heroTag = 'test'
        ..epId = 456;
      final copies = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copies.add(call.arguments['text'] as String);
          }
          return null;
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: Get.key,
          navigatorObservers: [
            GetObserver(null, Get.routing),
            FlutterSmartDialog.observer,
          ],
          builder: FlutterSmartDialog.init(),
          home: const Scaffold(body: Text('start')),
        ),
      );
      final context = tester.element(find.text('start'));
      for (final controller in [ug, pg]) {
        final base = controller == ug
            ? 'https://www.bilibili.com/video/BVtest'
            : 'https://www.bilibili.com/bangumi/play/ep456';
        for (final suffix in ['', '?t=120.0']) {
          playback.playedTimePos = suffix;
          for (final timed in [false, if (suffix.isNotEmpty) true]) {
            controller.actionShareVideo(context);
            await tester.pumpAndSettle();
            expect(find.text('复制链接'), findsOneWidget);
            expect(
              find.byTooltip('精确分享'),
              suffix.isEmpty ? findsNothing : findsOneWidget,
            );
            await tester.tap(
              timed ? find.byTooltip('精确分享') : find.text('复制链接'),
            );
            await tester.pumpAndSettle();
            expect(copies.last, timed ? '$base$suffix' : base);
            await tester.pump(const Duration(seconds: 3));
            await tester.pumpAndSettle();
          }
        }
      }
      expect(copies, hasLength(6));
    },
  );
}
