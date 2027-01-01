import 'dart:async';
import 'dart:io';

import 'package:PiliMax/common/widgets/route_aware_mixin.dart';
import 'package:PiliMax/models/common/video/video_type.dart';
import 'package:PiliMax/models_new/video/video_detail/data.dart';
import 'package:PiliMax/models_new/download/bili_download_entry_info.dart';
import 'package:PiliMax/models_new/video/video_detail/page.dart';
import 'package:PiliMax/pages/download/view.dart';
import 'package:PiliMax/pages/video/controller.dart';
import 'package:PiliMax/pages/video/introduction/ugc/controller.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/services/download/download_collection_service.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/play_status.dart';
import 'package:PiliMax/services/download/download_service.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class OfflineDB extends GetxService implements DownloadService {
  @override
  Future<void> waitForInitialization = Future.value();
  @override
  final downloadList = <BiliDownloadEntryInfo>[];
  @override
  final waitDownloadQueue = RxList<BiliDownloadEntryInfo>();
  @override
  final flagNotifier = SetNotifier();
  @override
  final completedEntryNotifier = <ValueChanged<BiliDownloadEntryInfo>>{};
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class StaticIntro extends GetxController implements UgcIntroController {
  @override
  final videoDetail = VideoDetailData(
    title: 'original',
    aid: 123,
    bvid: 'BVtest',
    cid: 444,
    pages: [Part(page: 1, part: 'part1', cid: 444, duration: 200)],
  ).obs;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class Original extends VideoDetailController {
  int starts = 0;
  bool ownsSource = false;
  bool? autoplayRequested;
  bool Function()? stillCurrent;
  @override
  bool get isCurrentPlayerSource => ownsSource;
  @override
  Future<void> playerInit({
    bool? autoplay,
    void Function(int?)? onSourceReady,
    void Function(bool Function() stillCurrent)? onSourceRejected,
    bool autoFullScreenFlag = false,
    bool Function()? isCurrentQuery,
  }) async {
    starts++;
    autoplayRequested = autoplay;
    stillCurrent = isCurrentQuery;
  }
}

const ownerA = (tag: 'owner-a', type: VideoDetailController);
const ownerB = (tag: 'owner-b', type: VideoDetailController);

class Monitor with RouteAware {
  int popped = 0, pushed = 0;
  @override
  void didPopNext() {
    popped++;
    PlPlayerController.setPlayCallBack(() async {}, playOwner: ownerA);
  }

  @override
  void didPushNext() {
    pushed++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pilimax-route-audit-');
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
    '3836 bottom sheet over active video followed by download and cache player routes',
    (tester) async {
      Get.testMode = true;
      final monitor = Monitor();
      addTearDown(() {
        routeObserver.unsubscribe(monitor);
        PlPlayerController.setPlayCallBack(null);
        Get.reset();
      });
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: Get.key,
          navigatorObservers: [GetObserver(null, Get.routing), routeObserver],
          home: const Scaffold(body: Text('start')),
        ),
      );
      final nav = Get.key.currentState!;
      final pageA = GetPageRoute<void>(
        page: () => const Scaffold(body: Text('A')),
      );
      unawaited(nav.push(pageA));
      await tester.pumpAndSettle();
      routeObserver.subscribe(monitor, pageA);
      Get
        ..put<DownloadService>(OfflineDB())
        ..put<DownloadCollectionService>(DownloadCollectionService())
        ..put<UgcIntroController>(StaticIntro(), tag: ownerA.tag);
      final a = Original()
        ..heroTag = ownerA.tag
        ..isFileSource = false
        ..bvid = 'BVtest'
        ..aid = 123
        ..cid = 444.obs
        ..videoType = VideoType.ugc
        ..autoPlay = true;
      PlPlayerController.setPlayCallBack(() async {}, playOwner: ownerA);
      unawaited(
        nav.push(
          GetPageRoute<void>(
            page: () => const Scaffold(body: Text('direct-B')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      PlPlayerController.setPlayCallBack(() async {}, playOwner: ownerB);
      PlPlayerController.clearPlayCallbackFor(ownerB);
      nav.pop();
      await tester.pumpAndSettle();
      expect(monitor.popped, 1);
      expect(PlPlayerController.playOwner, ownerA);
      monitor
        ..popped = 0
        ..pushed = 0;
      final normal = a.onDownload(tester.element(find.text('A')));
      await tester.pumpAndSettle();
      expect(find.text('查看缓存'), findsOneWidget);
      nav.pop();
      await tester.pumpAndSettle();
      await normal;
      expect(a.starts, 1);
      a
        ..starts = 0
        ..playedTime = const Duration(seconds: 42);
      final launch = a.onDownload(tester.element(find.text('A')));
      await tester.pumpAndSettle();
      expect(find.text('查看缓存'), findsOneWidget);
      await tester.tap(find.text('查看缓存'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(DownloadPage), findsOneWidget);
      unawaited(
        nav.push(
          GetPageRoute<void>(
            page: () => const Scaffold(body: Text('cached B')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      PlPlayerController.setPlayCallBack(() async {}, playOwner: ownerB);
      expect(find.text('cached B'), findsOneWidget);
      PlPlayerController.clearPlayCallbackFor(ownerB);
      nav.pop();
      await tester.pumpAndSettle();
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('查看缓存'), findsOneWidget);
      nav.pop();
      await tester.pumpAndSettle();
      await launch;
      expect(pageA.isCurrent, isTrue);
      expect(tester.takeException(), isNull);
      expect(PlPlayerController.playOwner, ownerA);
      expect(PlPlayerController.playCallbackFor(ownerA), isNotNull);
      expect(a.starts, 1);
      expect(a.cid.value, 444);
      expect(a.playedTime, const Duration(seconds: 42));
      expect(a.stillCurrent!(), true);
      PlPlayerController.setPlayCallBack(() async {}, playOwner: ownerB);
      expect(a.stillCurrent!(), false);

      Future<void> roundTrip(void Function() beforeClose) async {
        PlPlayerController.setPlayCallBack(() async {}, playOwner: ownerA);
        a.starts = 0;
        final sheet = a.onDownload(tester.element(find.text('A')));
        await tester.pumpAndSettle();
        beforeClose();
        nav.pop();
        await tester.pumpAndSettle();
        await sheet;
      }

      await roundTrip(
        () =>
            PlPlayerController.setPlayCallBack(() async {}, playOwner: ownerB),
      );
      expect(PlPlayerController.playOwner, ownerB);
      expect(a.starts, 0);
      await roundTrip(() {
        PlPlayerController.clearPlayCallbackFor(ownerA);
        a.plPlayerController.isNativePip.value = true;
      });
      expect(PlPlayerController.playOwner, isNull);
      expect(a.starts, 0);
      a.plPlayerController.isNativePip.value = false;
      await roundTrip(() {
        PlPlayerController.clearPlayCallbackFor(ownerA);
        a.autoPlay = false;
      });
      expect(PlPlayerController.playOwner, isNull);
      expect(a.starts, 0);
      a.autoPlay = true;
      await roundTrip(() {
        PlPlayerController.clearPlayCallbackFor(ownerA);
        a.cid.value = 555;
      });
      expect(PlPlayerController.playOwner, isNull);
      expect(a.starts, 0);
      a.cid.value = 444;
      a.ownsSource = true;
      await roundTrip(() {});
      expect(a.starts, 0);
      for (final playing in [true, false]) {
        a
          ..starts = 0
          ..ownsSource = true;
        a.plPlayerController.playerStatus.value = playing
            ? PlayerStatus.playing
            : PlayerStatus.paused;
        final sheet = a.onDownload(tester.element(find.text('A')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('查看缓存'));
        await tester.pumpAndSettle();
        a.ownsSource = false;
        a.plPlayerController.playerStatus.value = PlayerStatus.paused;
        PlPlayerController.clearPlayCallbackFor(ownerA);
        nav.pop();
        await tester.pumpAndSettle();
        nav.pop();
        await tester.pumpAndSettle();
        await sheet;
        expect(a.autoplayRequested, playing);
        expect(a.starts, 1);
        expect(PlPlayerController.playOwner, ownerA);
      }
    },
  );
}
