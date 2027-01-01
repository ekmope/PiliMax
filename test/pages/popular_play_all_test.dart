import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:PiliMax/pages/common/common_list_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models/common/video/source_type.dart';
import 'package:PiliMax/models/model_hot_video_item.dart';
import 'package:PiliMax/models_new/popular/popular_precious/data.dart';
import 'package:PiliMax/models_new/popular/popular_series_one/config.dart';
import 'package:PiliMax/models_new/popular/popular_series_one/data.dart';
import 'package:PiliMax/models_new/popular/popular_series_list/list.dart';
import 'package:PiliMax/pages/popular_series/controller.dart';
import 'package:PiliMax/pages/popular_series/view.dart';
import 'package:PiliMax/pages/popular_precious/controller.dart';
import 'package:PiliMax/pages/popular_precious/view.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/forks/common/widgets/video_card/video_card_h.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/theme_utils.dart';

List<HotVideoItemModel> items(int id) => [
  for (final i in [1, 2, 3])
    HotVideoItemModel.fromJson({
      'aid': id + i,
      'cid': id + i,
      'bvid': 'BV$id$i',
      'pic': '',
      'title': 'item$i',
      'owner': {'name': 'tester', 'mid': 123},
      'stat': {'view': 123, 'danmaku': 23},
      'duration': 100,
      'pubdate': 120,
    }),
];

class _Precious extends PopularPreciousController {
  @override
  Future<LoadingState<PopularPreciousData>> customGetData() async =>
      Success(PopularPreciousData(mediaId: 11, list: items(100)));
}

class _Weekly extends PopularSeriesController {
  @override
  Future<LoadingState<List<PopularSeriesListItem>?>> fetchSeriesList() async =>
      Success([
        for (final n in [2, 3]) PopularSeriesListItem(number: n, name: 'set$n'),
      ]);
  @override
  Future<LoadingState<PopularSeriesOneData>> customGetData() async => Success(
    PopularSeriesOneData(
      config: PopularSeriesConfig(
        mediaId: 10 + number,
        label: 'week$number',
        name: 'set$number',
      ),
      list: items(100 * number),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    ThemeUtils.themeMode = ThemeMode.light;
    ThemeUtils.lightTheme = ThemeData.light();
  });
  setUp(() async {
    Get.testMode = true;
    await GStorage.setting.put(SettingBoxKey.enablePlayAll, true);
  });
  tearDown(Get.reset);
  tearDownAll(() async {
    await Hive.close();
  });
  for (final weekly in [false, true]) {
    testWidgets('playlist and single item navigation, weekly=$weekly', (
      tester,
    ) async {
      final CommonListController<dynamic, HotVideoItemModel> c = weekly
          ? Get.put<PopularSeriesController>(_Weekly())
          : Get.put<PopularPreciousController>(_Precious());
      final routes = <Map>[];
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: Get.key,
          navigatorObservers: [GetObserver(null, Get.routing)],
          home: weekly
              ? const PopularSeriesPage()
              : const PopularPreciousPage(),
          onGenerateRoute: (settings) {
            expect(settings.name, '/videoV');
            routes.add(settings.arguments as Map);
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('player')),
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final fab = find.byType(FloatingActionButton);
      expect(fab, findsOneWidget);
      Future<Map> click(Finder target) async {
        final last = routes.length;
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(routes, hasLength(last + 1));
        Get.key.currentState!.pop();
        await tester.pumpAndSettle();
        return routes.last;
      }

      final first = await click(fab);
      final id = weekly ? 200 : 100;
      expect(first['cid'], id + 1);
      expect(first['isContinuePlaying'], false);
      expect(first['mediaId'], weekly ? 12 : 11);
      final middle = find.byType(VideoCardH).at(1);
      final selected = await click(middle);
      expect(selected['heroTag'], contains('popular-'));
      expect(selected['sourceType'], SourceType.playlist);
      expect(selected['cid'], id + 2);
      expect(selected['isContinuePlaying'], true);
      await tester.drag(fab, const Offset(85, 0));
      await tester.pumpAndSettle();
      expect(Pref.enablePlayAll, false);
      final single = await click(middle);
      expect(single.containsKey('mediaId'), false);
      expect(single['sourceType'], isNot(SourceType.playlist));
      expect(single['cid'], id + 2);
      await tester.tapAt(tester.getTopLeft(fab) + const Offset(18, 25));
      await tester.pumpAndSettle();
      expect(Pref.enablePlayAll, true);
      expect(routes, hasLength(3));
      if (c is PopularSeriesController) {
        await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
        await tester.pumpAndSettle();
        await tester.tap(find.text('set3'));
        await tester.pumpAndSettle();
        expect(c.number, 3);
        final next = await click(fab);
        expect(next['mediaId'], 13);
        expect(next['cid'], 301);
        expect(next['favTitle'], contains('week3'));
      }
      c.loadingState.value = const Success([]);
      await tester.pumpAndSettle();
      expect(fab, findsNothing);
      await c.onReload();
      await tester.pumpAndSettle();
      expect(fab, findsOneWidget);
    });
  }
}
