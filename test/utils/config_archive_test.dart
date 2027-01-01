import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliMax/common/constants.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/utils/storage/reply_cache_store.dart';
import 'package:PiliMax/utils/config_archive.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:PiliMax/utils/set_int_adapter.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('pilimax-archive-test-');
    Hive
      ..init(directory.path)
      ..registerAdapter(SetIntAdapter());
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.video = await Hive.openBox<dynamic>('video');
    GStorage.localCache = await Hive.openBox<dynamic>('localcache');
    GStorage.historyWord = await Hive.openBox<dynamic>('history');
    GStorage.replyCacheStore = ReplyCacheStore(
      null,
      orderStore: GStorage.localCache,
    );
    Accounts.account = await Hive.openBox<LoginAccount>('empty-account');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.localCache.put(LocalCacheKey.blackMids, <int>{17});
    GlobalData().blackMids = <int>{17};
    await GStorage.historyWord.put('cacheList', ['本机']);
  });

  Uint8List build(Map<String, Object> entries, {int version = 65536}) {
    final archive = Archive();
    for (final entry in {
      'meta.json': {
        'type': 'data_archive',
        'formatVersion': version,
        'appName': Constants.appName,
      },
      ...entries,
    }.entries) {
      archive.add(ArchiveFile.string(entry.key, jsonEncode(entry.value)));
    }
    return ZipEncoder().encodeBytes(archive);
  }

  Future<String?> restore(Uint8List bytes) =>
      ConfigArchive.import(bytes, onWarning: (_) async => false);

  test('默认不导出登录信息，文件清单与实际分区一致，黑名单只导出一次', () async {
    for (final include in [false, true]) {
      final stream = OutputMemoryStream();
      if (include) {
        ConfigArchive.export(stream, includeAccount: true);
      } else {
        ConfigArchive.export(stream);
      }
      final bytes = stream.getBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      try {
        dynamic load(String name) =>
            jsonDecode(utf8.decode(archive.find(name)!.content));
        final files = (load('meta.json')['files'] as List).cast<String>();
        expect(
          files,
          unorderedEquals(
            archive.map((e) => e.name).where((e) => e != 'meta.json'),
          ),
        );
        expect(files.contains('account.json'), include);
        expect(files.contains('reply.json'), isFalse);
        expect(
          load('setting.json')['localCache'],
          isNot(contains(LocalCacheKey.blackMids)),
        );
        expect(load('blacklist.json'), [17]);
        if (!include) {
          await GStorage.localCache.put(LocalCacheKey.blackMids, <int>{7});
          GlobalData().blackMids = <int>{7};
          expect(await restore(bytes), isEmpty);
          expect(GlobalData().blackMids, {17});
        }
      } finally {
        archive.clearSync();
        stream.closeSync();
      }
    }
  });

  test('损坏的黑名单不能通过旧缓存副本覆盖本机数据，其他分区独立导入', () async {
    await GStorage.setting.put(SettingBoxKey.appFont, 'local');
    final result = await restore(
      build({
        'setting.json': {
          'setting': {
            SettingBoxKey.appFont: 'other/font',
            SettingBoxKey.saveReply: false,
          },
          'local_cache': {
            LocalCacheKey.blackMids: [42],
          },
        },
        'blacklist.json': [3, 'bad'],
        'search.json': ['新记录'],
      }),
    );
    expect(result, contains('blacklist.json'));
    expect(GStorage.setting.get(SettingBoxKey.appFont), 'local');
    expect(GStorage.setting.get(SettingBoxKey.saveReply), isFalse);
    expect(GStorage.localCache.get(LocalCacheKey.blackMids), {17});
    expect(GlobalData().blackMids, {17});
    expect(GStorage.historyWord.get('cacheList'), ['新记录']);
  });

  test('格式过新或取消导入时不应用任何分区', () async {
    final content = {
      'blacklist.json': [23],
    };
    await expectLater(
      restore(build(content, version: 131072)),
      throwsUnsupportedError,
    );
    expect(await restore(build(content, version: 65537)), isNull);
    expect(GlobalData().blackMids, {17});
    expect(GStorage.localCache.get(LocalCacheKey.blackMids), {17});
  });
}
