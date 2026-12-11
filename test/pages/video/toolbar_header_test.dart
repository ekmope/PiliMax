import 'dart:io';

import 'package:PiliMax/models_new/video/video_detail/data.dart';
import 'package:PiliMax/pages/common/common_intro_controller.dart';
import 'package:PiliMax/pages/video/controller.dart';
import 'package:PiliMax/pages/video/widgets/header_control.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_layout.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Player implements PlPlayerController {
  @override
  final isFullScreen = false.obs;
  @override
  final fullscreenLayout = FullscreenLayout.defaults(isMobile: true).obs;
  @override
  final toolbarPreferences = ToolbarPreferences.defaults().obs;
  @override
  final showControls = false.obs;
  @override
  final controlsLock = false.obs;
  @override
  final enableShowDanmaku = true.obs;
  @override
  final isAlwaysOnTop = false.obs;
  @override
  bool get isDesktopPip => false;
  @override
  bool get isPipMode => false;
  @override
  bool get usesFullscreenLayout => isFullScreen.value;
  @override
  bool get showFSActionItem => true;
  @override
  bool get enableSponsorBlock => true;
  @override
  bool get tempPlayerConf => false;
  @override
  ToolbarScene get toolbarScene => isFullScreen.value
      ? ToolbarScene.videoFullscreen
      : ToolbarScene.videoNormal;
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

class _Video implements VideoDetailController {
  _Video({this.isFileSource = false});
  @override
  final bool isFileSource;
  @override
  bool get horizontalScreen => true;
  @override
  bool get isUgc => !isFileSource;
  @override
  bool get isClosed => false;
  @override
  bool get supportsLocalAdDetection => !isFileSource;
  final _sponsorLoading = false.obs;
  @override
  bool get sponsorBlockIsLoading => _sponsorLoading.value;
  @override
  bool get sponsorBlockCanRetry => false;
  @override
  List<Never> get segmentList => const [];
  @override
  final dmCount = Rx<int?>(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Intro implements CommonIntroController {
  @override
  final videoDetail = VideoDetailData(title: '播放器标题', videos: 1).obs;
  @override
  final hasLike = false.obs;
  @override
  final hasFav = false.obs;
  final _coin = false.obs;
  @override
  bool get hasCoin => _coin.value;
  @override
  Animation<double> get tripleAnimation => const AlwaysStoppedAnimation(0);
  @override
  bool get isClosed => false;
  @override
  bool get isShowOnlineTotal => false;
  @override
  bool get isShowDmCount => false;
  @override
  void setFullscreenOnlineTotal(bool show, {Object? owner}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ToolbarPreferences _all(ToolbarScene scene, bool visible) {
  var preferences = ToolbarPreferences.defaults();
  for (final item in scene.items) {
    preferences = preferences.set(scene, item, visible);
  }
  return preferences;
}

void main() {
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pilimax-toolbar-header-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> mount(
    WidgetTester tester,
    _Player player, {
    bool file = false,
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: HeaderControl(
            isPortrait: true,
            controller: player,
            videoDetailCtr: _Video(isFileSource: file),
            introController: _Intro(),
            heroTag: 'fixture',
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final fullscreen in [false, true]) {
    testWidgets(
      'all hidden preserves navigation and title rules fullscreen=$fullscreen',
      (tester) async {
        final player = _Player();
        player.isFullScreen.value = fullscreen;
        final scene = player.toolbarScene;
        player.toolbarPreferences.value = _all(scene, false);
        await mount(tester, player);
        expect(find.byTooltip('返回'), findsOneWidget);
        expect(
          find.byTooltip('返回主页'),
          fullscreen ? findsNothing : findsOneWidget,
        );
        expect(find.text('播放器标题'), fullscreen ? findsOneWidget : findsNothing);
        for (final label in ['投屏', '听音频', '发弹幕', '弹幕设置', '更多设置', '本地广告片段']) {
          expect(find.byTooltip(label), findsNothing);
        }
        expect(find.bySemanticsLabel('点赞'), findsNothing);
        expect(player.enableShowDanmaku.value, isTrue);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'all enabled fits narrow large text and keeps button size fullscreen=$fullscreen',
      (tester) async {
        final player = _Player();
        player.isFullScreen.value = fullscreen;
        player.toolbarPreferences.value = _all(player.toolbarScene, true);
        await mount(tester, player, scale: 1.8);
        final more = find.byTooltip('更多设置');
        await Scrollable.ensureVisible(tester.element(more));
        await tester.pump();
        expect(more.hitTestable(), findsOneWidget);
        expect(tester.getRect(find.byTooltip('返回')).width, closeTo(40, 0.1));
        expect(tester.getRect(more).width, closeTo(40, 0.1));
        expect(find.byTooltip('返回').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'fullscreen switching and preference changes use separate groups immediately',
    (tester) async {
      final player = _Player();
      player.toolbarPreferences.value = ToolbarPreferences.defaults()
          .set(ToolbarScene.videoNormal, ToolbarItem.more, false)
          .set(ToolbarScene.videoFullscreen, ToolbarItem.more, true);
      await mount(tester, player);
      expect(find.byTooltip('更多设置'), findsNothing);
      player.isFullScreen.value = true;
      await tester.pump();
      expect(find.byTooltip('更多设置'), findsOneWidget);
      player.toolbarPreferences.value = player.toolbarPreferences.value.set(
        ToolbarScene.videoFullscreen,
        ToolbarItem.more,
        false,
      );
      await tester.pump();
      expect(find.byTooltip('更多设置'), findsNothing);
      player.isFullScreen.value = false;
      await tester.pump();
      expect(find.byTooltip('更多设置'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'file source does not expose network actions when explicitly selected',
    (tester) async {
      final player = _Player();
      player.isFullScreen.value = true;
      player.toolbarPreferences.value = _all(
        ToolbarScene.videoFullscreen,
        true,
      );
      await mount(tester, player, file: true);
      for (final label in ['投屏', '听音频', '本地广告片段', '提交片段']) {
        expect(find.byTooltip(label), findsNothing);
      }
      expect(find.bySemanticsLabel('点赞'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
