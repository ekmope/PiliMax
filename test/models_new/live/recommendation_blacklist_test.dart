import 'dart:io';

import 'package:PiliMax/models_new/live/live_feed_index/data.dart';
import 'package:PiliMax/models_new/live/live_second_list/data.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory directory;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp(
      'pilimax-live-recommendation-blacklist-',
    );
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.localCache = await Hive.openBox<dynamic>('localCache');
    GStorage.video = await Hive.openBox<dynamic>('video');
  });

  setUp(() => GlobalData().blackMids = {20});

  tearDownAll(() async {
    GlobalData().blackMids = {};
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('live home recommendations omit blocked users and keep pagination', () {
    final result = LiveIndexData.fromJson({
      'has_more': 1,
      'card_list': [
        {
          'card_type': 'small_card_v1',
          'card_data': {
            'small_card_v1': {'uid': 20, 'roomid': 200},
          },
        },
        {
          'card_type': 'small_card_v1',
          'card_data': {
            'small_card_v1': {'uid': 21, 'roomid': 210},
          },
        },
      ],
    });

    expect(result.cardList?.map((card) => card.cardData?.smallCardV1?.uid), [
      21,
    ]);
    expect(result.hasMore, 1);
  });

  test('live area recommendations omit blocked users and preserve count', () {
    final result = LiveSecondData.fromJson({
      'count': 2,
      'list': [
        {'uid': 20, 'roomid': 200},
        {'uid': 21, 'roomid': 210},
      ],
    });

    expect(result.cardList?.map((card) => card.uid), [21]);
    expect(result.count, 2);
  });

  test('live recommendations keep entries without a uid', () {
    final home = LiveIndexData.fromJson({
      'card_list': [
        {
          'card_type': 'small_card_v1',
          'card_data': {
            'small_card_v1': {'roomid': 210},
          },
        },
      ],
    });
    final area = LiveSecondData.fromJson({
      'list': [
        {'roomid': 210},
      ],
    });

    expect(home.cardList, hasLength(1));
    expect(area.cardList, hasLength(1));
  });
}
