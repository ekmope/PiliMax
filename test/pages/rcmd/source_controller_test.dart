import 'dart:async';
import 'dart:io';

import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/pages/rcmd/view.dart';
import 'package:PiliMax/pages/home/home_preview_scope.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:PiliMax/models/model_rec_video_item.dart';
import 'package:PiliMax/models/common/account_type.dart';
import 'package:PiliMax/pages/rcmd/controller.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/models/common/rcmd_mode.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _Item extends BaseRcmdVideoItemModel {
  _Item(int id) {
    aid = id;
  }
}

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('pilimax-rcmd-sources');
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.video = await Hive.openBox<dynamic>('video');
    GStorage.localCache = await Hive.openBox<dynamic>('localcache');
  });
  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.setting.putAll({
      SettingBoxKey.rcmdMode: RcmdMode.merged.index,
      SettingBoxKey.enableSaveLastData: false,
      SettingBoxKey.rcmdLoadLimit: 1,
    });
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  List<int?> ids(RcmdController controller) =>
      controller.loadingState.value.data!.map((item) => item.aid).toList();

  for (final mode in [RcmdMode.app, RcmdMode.web]) {
    test(
      'single-source $mode does not request or wait for the other source',
      () async {
        await GStorage.setting.put(SettingBoxKey.rcmdMode, mode.index);
        final calls = <bool>[];
        final controller = RcmdController(
          request: (app, _) async {
            calls.add(app);
            return Success([_Item(1)]);
          },
        );
        addTearDown(controller.onClose);
        await controller.queryData();
        expect(ids(controller), [1]);
        expect(calls, [mode == RcmdMode.app]);
      },
    );
  }

  for (final contextChange in ['account', 'filter']) {
    test('$contextChange change rejects late merged data', () async {
      await GStorage.setting.put(SettingBoxKey.rcmdLoadLimit, 0);
      final account = Accounts.get(AccountType.recommend);
      addTearDown(
        () => Accounts.accountMode[AccountType.recommend.index] = account,
      );
      final oldWeb = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
      var appCalls = 0;
      final controller = RcmdController(
        request: (app, _) async {
          if (app) return Success([_Item(++appCalls)]);
          return appCalls == 1 ? oldWeb.future : Success([_Item(20)]);
        },
      );
      addTearDown(controller.onClose);
      await controller.queryData();
      expect(ids(controller), [1]);
      if (contextChange == 'account') {
        Accounts.accountMode[AccountType.recommend.index] =
            LoginAccount.fromCookieMap({
              'SESSDATA': 'synthetic-test-session',
              'DedeUserID': '1',
              'bili_jct': 'synthetic-test-csrf',
            });
      } else {
        await GStorage.setting.put(
          SettingBoxKey.banWordForRecommend,
          'filtered',
        );
      }
      await controller.queryData();
      expect(ids(controller), [2, 20]);
      oldWeb.complete(Success([_Item(100)]));
      await Future<void>.delayed(Duration.zero);
      expect(ids(controller), [2, 20]);
    });
  }

  test(
    'refresh interrupts waiting loadMore and old completion cannot clear retry',
    () async {
      await GStorage.setting.put(SettingBoxKey.rcmdLoadLimit, 0);
      final oldWeb = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
      final newApp = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
      final newWeb = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
      var appCalls = 0;
      final controller = RcmdController(
        request: (app, _) {
          if (app) {
            appCalls++;
            return appCalls == 1
                ? Future.value(Success([_Item(1)]))
                : newApp.future;
          }
          return appCalls == 1 ? oldWeb.future : newWeb.future;
        },
      );
      addTearDown(controller.onClose);
      await controller.queryData();
      final waiting = controller.onLoadMore();
      final retry = controller.onRefresh();
      await waiting;
      expect(controller.isLoading, isTrue);
      oldWeb.complete(Success([_Item(100)]));
      await Future<void>.delayed(Duration.zero);
      expect(controller.isLoading, isTrue);
      newApp.complete(Success([_Item(2)]));
      newWeb.complete(Success([_Item(3)]));
      await retry;
      expect(controller.isLoading, isFalse);
      expect(ids(controller), [2, 3]);
    },
  );

  test(
    'late error takes one new round and appends instead of replacing',
    () async {
      await GStorage.setting.put(SettingBoxKey.rcmdLoadLimit, 0);
      final web = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
      var appCalls = 0;
      var webCalls = 0;
      final controller = RcmdController(
        request: (app, _) async {
          if (app) return Success([_Item(++appCalls)]);
          return ++webCalls == 1 ? web.future : Success([_Item(20)]);
        },
      );
      addTearDown(controller.onClose);
      await controller.queryData();
      final more = controller.onLoadMore();
      web.complete(const Error('late source failed'));
      await more;
      expect(ids(controller), [1, 2, 20]);
      expect(appCalls, 2);
      expect(webCalls, 2);
    },
  );

  test('late source batch keeps its original age across both queues', () async {
    var now = DateTime(2026, 12, 11, 12);
    final web = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
    var appCalls = 0;
    var webCalls = 0;
    final controller = RcmdController(
      clock: () => now,
      request: (app, _) async {
        if (app) return Success([_Item(++appCalls)]);
        if (++webCalls == 1) return web.future;
        return Success([_Item(20)]);
      },
    );
    addTearDown(controller.onClose);
    await controller.queryData();
    expect(ids(controller), [1]);
    web.complete(Success([_Item(10), _Item(11)]));
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(minutes: 29));
    await controller.onLoadMore();
    expect(ids(controller), [1, 10]);
    now = now.add(const Duration(minutes: 2));
    await controller.onLoadMore();
    expect(ids(controller), [1, 10, 2]);
    expect(appCalls, 2);
    expect(webCalls, 2);
    expect(ids(controller), isNot(contains(11)));
  });

  test('real controller shows fast source, drains batches and deduplicates late source', () async {
    final app = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
    final web = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
    final calls = <(bool, int)>[];
    final controller = RcmdController(
      request: (isApp, page) {
        calls.add((isApp, page));
        return isApp ? app.future : web.future;
      },
    );
    addTearDown(controller.onClose);
    final first = controller.queryData();
    app.complete(Success([_Item(1), _Item(2)]));
    await first;
    expect(ids(controller), [1]);
    expect(web.isCompleted, isFalse);
    expect(controller.isLoading, isFalse);
    await controller.onLoadMore();
    expect(ids(controller), [1, 2]);
    expect(calls, [(true, 0), (false, 0)]);
    final late = controller.onLoadMore();
    web.complete(Success([_Item(2), _Item(3)]));
    await late;
    expect(ids(controller), [1, 2, 3]);
    expect(calls, [(true, 0), (false, 0)]);
  });

  test('source pages advance only after their result was consumed', () async {
    await GStorage.setting.put(SettingBoxKey.rcmdLoadLimit, 0);
    final calls = <(bool, int)>[];
    final controller = RcmdController(
      request: (app, page) async {
        calls.add((app, page));
        return Success([_Item((app ? 1 : 2) + page * 10)]);
      },
    );
    addTearDown(controller.onClose);
    await controller.queryData();
    expect(ids(controller), [1, 2]);
    await controller.onLoadMore();
    expect(ids(controller), [1, 2, 11, 12]);
    expect(calls, [(true, 0), (false, 0), (true, 1), (false, 1)]);
  });

  test('mode change discards late source instead of mixing contexts', () async {
    await GStorage.setting.put(SettingBoxKey.rcmdLoadLimit, 0);
    final oldWeb = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
    var appCalls = 0;
    final controller = RcmdController(
      request: (app, page) async {
        if (!app) return oldWeb.future;
        return Success([_Item(++appCalls)]);
      },
    );
    addTearDown(controller.onClose);
    await controller.queryData();
    expect(ids(controller), [1]);
    await GStorage.setting.put(SettingBoxKey.rcmdMode, RcmdMode.app.index);
    await controller.queryData();
    expect(ids(controller), [2]);
    oldWeb.complete(Success([_Item(100)]));
    await Future<void>.delayed(Duration.zero);
    await controller.onLoadMore();
    expect(ids(controller), [2, 3]);
  });

  test('refresh invalidates outstanding late source and restarts both page indices', () async {
    await GStorage.setting.put(SettingBoxKey.rcmdLoadLimit, 0);
    final oldWeb = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
    final calls = <(bool, int)>[];
    var round = 0;
    final controller = RcmdController(
      request: (app, page) async {
        calls.add((app, page));
        if (app) return Success([_Item(++round)]);
        return round == 1 ? oldWeb.future : Success([_Item(20)]);
      },
    );
    addTearDown(controller.onClose);
    await controller.queryData();
    expect(ids(controller), [1]);
    await controller.onRefresh();
    expect(ids(controller), [2, 20]);
    expect(calls, [(true, 0), (false, 0), (true, 0), (false, 0)]);
    oldWeb.complete(Success([_Item(100)]));
    await Future<void>.delayed(Duration.zero);
    expect(ids(controller), [2, 20]);
  });

  test(
    'old source indexes remain stable and PC uses a distinct request',
    () async {
      expect(RcmdMode.values.map((e) => e.name), [
        'app',
        'web',
        'merged',
        'desktop',
      ]);
      for (final mode in RcmdMode.values) {
        await GStorage.setting.put(SettingBoxKey.rcmdMode, mode.index);
        expect(Pref.rcmdMode, mode);
      }
      final web = VideoHttp.recommendationParameters(ps: 20, freshIdx: 2);
      final pc = VideoHttp.recommendationParameters(
        ps: 30,
        freshIdx: 0,
        desktop: true,
      );
      expect(web, {
        'version': 1,
        'feed_version': 'V8',
        'homepage_ver': 1,
        'ps': 20,
        'fresh_idx': 2,
        'brush': 2,
        'fresh_type': 4,
      });
      expect(pc, {
        'plat': 1,
        'feed_version': 'V1',
        'ps': 30,
        'fresh_idx': 0,
        'fresh_type': 0,
        'x_num': 3,
        'y_num': 4,
        'pc_wx_install': 0,
        'pc_wx_gm_install': 0,
      });
      expect(
        VideoHttp.recommendationParameters(
          ps: 30,
          freshIdx: 1,
          desktop: true,
        )['fresh_type'],
        4,
      );
      expect(RcmdMode.desktop.includesApp, false);
    },
  );
  test(
    'PC retries the same page after failure and deduplicates pages',
    () async {
      await GStorage.setting.putAll({
        SettingBoxKey.rcmdMode: RcmdMode.desktop.index,
        SettingBoxKey.rcmdLoadLimit: 0,
      });
      final calls = <(int, int)>[];
      final controller = RcmdController(
        request: (_, _) => fail('wrong source'),
        pcRequest: (index, size) async {
          calls.add((index, size));
          if (calls.length == 1) return const Error('retry');
          return Success([
            _Item(index + 1),
            _Item(index + 1),
            _Item(index + 2),
          ]);
        },
      );
      addTearDown(controller.onClose);
      await controller.queryData();
      expect(controller.loadingState.value, isA<Error>());
      await controller.onRefresh();
      expect(ids(controller), [1, 2]);
      await controller.onLoadMore();
      expect(ids(controller), [1, 2, 3]);
      expect(calls, [(0, 30), (0, 30), (1, 30)]);
    },
  );
  test('old PC results cannot land in Web after a mode switch', () async {
    final pc = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
    await GStorage.setting.put(SettingBoxKey.rcmdMode, RcmdMode.desktop.index);
    final c = RcmdController(
      pcRequest: (_, _) => pc.future,
      request: (app, index) async {
        expect(app, false);
        expect(index, 0);
        return Success([_Item(42)]);
      },
    );
    addTearDown(c.onClose);
    final old = c.queryData();
    await GStorage.setting.put(SettingBoxKey.rcmdMode, RcmdMode.web.index);
    await c.queryData();
    pc.complete(Success([_Item(77)]));
    await old;
    expect(ids(c), [42]);
  });
  testWidgets(
    'desktop refresh works on empty and error pages, coalesces taps, respects previews and live settings',
    (tester) async {
      if (!PlatformUtils.isDesktop) return;
      Get.testMode = true;
      addTearDown(Get.reset);
      await tester.runAsync(
        () => GStorage.setting.put(SettingBoxKey.rcmdMode, RcmdMode.app.index),
      );
      var count = 0;
      final next = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
      final c = Get.put(
        RcmdController(
          request: (_, _) async {
            count++;
            if (count == 1) return const Error('failed');
            if (count == 2) return next.future;
            return const Success([]);
          },
        ),
      );
      Future<void> show(bool preview) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomePreviewScope(enabled: preview, child: const RcmdPage()),
          ),
        ),
      );
      await show(false);
      await tester.pumpAndSettle();
      final fab = find.byTooltip('刷新');
      expect(fab, findsOneWidget);
      expect(count, 1);
      await tester.tap(fab);
      await tester.tap(fab);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(count, 2);
      next.complete(const Success([]));
      await tester.pumpAndSettle();
      expect(c.loadingState.value.data, isEmpty);
      await tester.tap(fab);
      await tester.pumpAndSettle();
      expect(count, 3);
      for (final visible in [false, true]) {
        await tester.runAsync(
          () => GStorage.setting.put(SettingBoxKey.showRefreshFAB, visible),
        );
        await tester.pumpAndSettle();
        expect(fab, visible ? findsOneWidget : findsNothing);
      }
      await show(true);
      await tester.pumpAndSettle();
      expect(fab, findsNothing);
    },
  );

  testWidgets(
    'a desktop refresh jumps to the top and joins duplicate taps before the request completes',
    (tester) async {
      await tester.runAsync(
        () => GStorage.setting.put(SettingBoxKey.rcmdMode, RcmdMode.app.index),
      );
      var count = 0;
      final next = Completer<LoadingState<List<BaseRcmdVideoItemModel>>>();
      final c = RcmdController(
        request: (_, _) {
          count++;
          return next.future;
        },
      );
      addTearDown(c.onClose);
      await tester.pumpWidget(
        MaterialApp(
          home: ListView(
            controller: c.scrollController,
            children: const [SizedBox(height: 2500)],
          ),
        ),
      );
      c.scrollController.jumpTo(600);
      final started = c.toTopAndRefresh();
      await c.toTopAndRefresh();
      expect(c.scrollController.offset, 0);
      expect(count, 1);
      next.complete(const Success([]));
      await started;
    },
  );
}
