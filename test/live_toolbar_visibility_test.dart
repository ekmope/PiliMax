import 'dart:io';

import 'package:PiliMax/pages/live_room/controller.dart';
import 'package:PiliMax/pages/live_room/widgets/header_control.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_layout.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

// Render the real header without opening a native player or a network source.
class _HeaderNativePlayer implements Player {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _HeaderPlayer implements PlPlayerController {
  @override
  final fullscreenLayout = FullscreenLayout.defaults(isMobile: false).obs;
  @override
  final toolbarPreferences = ToolbarPreferences.defaults().obs;
  @override
  final isFullScreen = false.obs;
  @override
  final showControls = false.obs;
  @override
  final controlsLock = false.obs;
  @override
  final isAlwaysOnTop = false.obs;
  @override
  final onlyPlayAudio = false.obs;
  @override
  final continuePlayInBackground = true.obs;
  @override
  bool get usesFullscreenLayout => false;
  @override
  bool get isDesktopPip => false;
  @override
  bool get isPipMode => false;
  @override
  Player? get videoPlayerController => _nativePlayer;
  final Player _nativePlayer = _HeaderNativePlayer();
  @override
  ToolbarScene get toolbarScene => isFullScreen.value
      ? ToolbarScene.liveFullscreen
      : ToolbarScene.liveNormal;
  @override
  bool showToolbarItem(ToolbarItem item, {bool defaultVisible = true}) =>
      toolbarPreferences.value.shows(
        toolbarScene,
        item,
        defaultVisible: defaultVisible,
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('pilimax-live-toolbar');
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.localCache = await Hive.openBox<dynamic>('localcache');
    GStorage.video = await Hive.openBox<dynamic>('video');
    await GStorage.setting.put(SettingBoxKey.showBatteryLevel, false);
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  Future<void> mount(
    WidgetTester tester,
    _HeaderPlayer player, {
    double width = 900,
    double textScale = 1,
    String? upName,
  }) async {
    tester.view.physicalSize = Size(width, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final live = LiveRoomController('toolbar-test')..title.value = '保留直播标题';
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SizedBox(
            height: 100,
            child: LiveHeaderControl(
              title: '保留直播标题',
              upName: upName,
              plPlayerController: player,
              onSendDanmaku: () {},
              onPlayAudio: () {},
              isPortrait: true,
              liveController: live,
              onlineWidget: const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final fullscreen in [false, true]) {
    testWidgets(
      'hide all live tools keeps navigation and title ($fullscreen)',
      (
        tester,
      ) async {
        final player = _HeaderPlayer()..isFullScreen.value = fullscreen;
        var prefs = player.toolbarPreferences.value;
        for (final item in player.toolbarScene.items) {
          prefs = prefs.set(player.toolbarScene, item, false);
        }
        player.toolbarPreferences.value = prefs;
        await mount(tester, player);
        expect(find.text('保留直播标题'), findsOneWidget);
        expect(
          find.byTooltip('返回'),
          fullscreen ? findsOneWidget : findsNothing,
        );
        for (final tooltip in ['投屏', '仅播放音频', '发弹幕', '定时关闭']) {
          expect(find.byTooltip(tooltip), findsNothing);
        }
        expect(player.onlyPlayAudio.value, isFalse);
        expect(player.continuePlayInBackground.value, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('scene switch and preference update rebuild actual live tools', (
    tester,
  ) async {
    final player = _HeaderPlayer();
    player.toolbarPreferences.value = player.toolbarPreferences.value
        .set(ToolbarScene.liveNormal, ToolbarItem.cast, false)
        .set(ToolbarScene.liveFullscreen, ToolbarItem.cast, true)
        .set(ToolbarScene.videoNormal, ToolbarItem.audio, false);
    await mount(tester, player);
    expect(find.byTooltip('投屏'), findsNothing);
    expect(find.byTooltip('仅播放音频'), findsOneWidget);
    player.isFullScreen.value = true;
    await tester.pump();
    expect(find.byTooltip('投屏'), findsOneWidget);
    expect(find.byTooltip('返回'), findsOneWidget);
    player.toolbarPreferences.value = player.toolbarPreferences.value.set(
      ToolbarScene.liveFullscreen,
      ToolbarItem.audio,
      false,
    );
    await tester.pump();
    expect(find.byTooltip('仅播放音频'), findsNothing);
    player.isFullScreen.value = false;
    await tester.pump();
    expect(find.byTooltip('仅播放音频'), findsOneWidget);
    expect(find.byTooltip('返回'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'more menu keeps cast and audio access when top entries are hidden',
    (
      tester,
    ) async {
      final player = _HeaderPlayer()..isFullScreen.value = true;
      player.toolbarPreferences.value = player.toolbarPreferences.value
          .set(ToolbarScene.liveFullscreen, ToolbarItem.cast, false)
          .set(ToolbarScene.liveFullscreen, ToolbarItem.audio, false)
          .set(ToolbarScene.liveFullscreen, ToolbarItem.sleep, false);
      await mount(tester, player);
      expect(find.byTooltip('投屏'), findsNothing);
      expect(find.byTooltip('仅播放音频'), findsNothing);
      await tester.ensureVisible(find.byTooltip('更多'));
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      expect(find.text('投屏'), findsOneWidget);
      expect(find.text('切换仅播放音频'), findsOneWidget);
      expect(find.text('定时关闭'), findsOneWidget);
      expect(find.text('顶部工具栏项目'), findsOneWidget);
      expect(player.onlyPlayAudio.value, isFalse);
      expect(player.continuePlayInBackground.value, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  for (final fullscreen in [false, true]) {
    testWidgets(
      'narrow live toolbar scrolls without shrinking buttons ($fullscreen)',
      (
        tester,
      ) async {
        final player = _HeaderPlayer()..isFullScreen.value = fullscreen;
        var prefs = player.toolbarPreferences.value;
        for (final item in player.toolbarScene.items) {
          prefs = prefs.set(player.toolbarScene, item, true);
        }
        player.toolbarPreferences.value = prefs;
        await mount(
          tester,
          player,
          width: 320,
          textScale: 2,
          upName: '保留原有主播信息的一段很长的主播名称',
        );
        expect(find.text('保留直播标题'), findsOneWidget);
        expect(tester.getSize(find.byTooltip('投屏')).width, 34);
        expect(find.byType(SingleChildScrollView), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
