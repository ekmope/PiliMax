import 'dart:io';

import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models/model_rec_video_item.dart';
import 'package:PiliMax/pages/rcmd/controller.dart';
import 'package:PiliMax/pages/rcmd/view.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

// Freeze transport only: exercise the real page, slivers, reactive state and
// batch button without sending requests or replacing Flutter's ErrorWidget.
class _FrozenRcmdController extends RcmdController {
  int loadMoreCalls = 0;
  int refreshCalls = 0;

  // Skip RcmdController.onInit deliberately: it starts live HTTP transport.
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> queryData([bool isRefresh = true]) async {}

  @override
  Future<void> onLoadMore() async => loadMoreCalls++;

  @override
  Future<void> onRefresh() async => refreshCalls++;
}

BaseRcmdVideoItemModel _fixture() => RcmdVideoItemModel.fromJson({
  'id': 1,
  'bvid': 'BV1xx411c7mD',
  'cid': 1,
  'goto': 'picture',
  'pic': '',
  'title': 'Recommendation fixture',
  'duration': 120,
  'owner': {'mid': 1, 'name': 'Fixture owner'},
  'stat': {'view': 100, 'danmaku': 1, 'like': 1},
});

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('pilimax-rcmd-page-');
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.localCache = await Hive.openBox<dynamic>('localcache');
    GStorage.video = await Hive.openBox<dynamic>('video');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  setUp(() => Get.testMode = true);
  tearDown(() {
    Get.reset();
    debugDefaultTargetPlatformOverride = null;
  });

  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.windows,
    TargetPlatform.macOS,
    TargetPlatform.linux,
  ]) {
    for (final limit in [0, 1, 10]) {
      for (final state in ['loading', 'error', 'null', 'empty', 'item']) {
        testWidgets('$platform limit=$limit initial=$state', (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          await tester.runAsync(
            () => GStorage.setting.put(SettingBoxKey.rcmdLoadLimit, limit),
          );
          final controller = Get.put<RcmdController>(_FrozenRcmdController());
          controller.loadingState.value = switch (state) {
            'error' => const Error('Offline fixture'),
            'null' => const Success(null),
            'empty' => const Success(<BaseRcmdVideoItemModel>[]),
            'item' => Success(<BaseRcmdVideoItemModel>[_fixture()]),
            _ => LoadingState<List<BaseRcmdVideoItemModel>?>.loading(),
          };

          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(platform: platform),
              home: const Scaffold(body: RcmdPage()),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(
            find.text('加载下一批'),
            state == 'item' && limit > 0 ? findsOneWidget : findsNothing,
          );
          await tester.pumpWidget(const SizedBox.shrink());
          debugDefaultTargetPlatformOverride = null;
        });
      }

      testWidgets('$platform limit=$limit state transitions and recovery', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        await tester.runAsync(
          () => GStorage.setting.put(SettingBoxKey.rcmdLoadLimit, limit),
        );
        final controller = Get.put<RcmdController>(_FrozenRcmdController());
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            home: const Scaffold(body: RcmdPage()),
          ),
        );
        for (final state in <LoadingState<List<BaseRcmdVideoItemModel>?>>[
          const Error('Offline fixture'),
          const Success([]),
          Success([_fixture()]),
          LoadingState.loading(),
          const Error('Retry fixture'),
          Success([_fixture()]),
        ]) {
          controller.loadingState.value = state;
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(
            find.text('加载下一批'),
            limit > 0 && state.dataOrNull?.isNotEmpty == true
                ? findsOneWidget
                : findsNothing,
          );
        }
        // A single card does not fill the viewport: the explicit load action
        // must remain reachable without a downward scroll.
        if (limit > 0) {
          final button = find.text('加载下一批');
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pump();
          expect(
            (controller as _FrozenRcmdController).loadMoreCalls,
            1,
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
