import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models_new/download/bili_download_entry_info.dart';
import 'package:PiliMax/models_new/video/video_play_info/data.dart';
import 'package:PiliMax/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/models_new/download/playback_meta.dart';
import 'package:PiliMax/pilimax/pages/download/utils/cache_update.dart';
import 'package:PiliMax/pilimax/services/download/playback_files.dart';
import 'package:PiliMax/services/download/download_service.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/path_utils.dart';

import '../../support/temp_directory.dart';
import 'download_fixture.dart';

class _Downloads extends DownloadService {
  String title = 'offline';
  String? invalid;
  bool empty = false;
  bool chaptersOnly = false;
  bool captionsOnly = false;
  int requests = 0;
  Completer<void>? waiting;
  final started = Completer<void>();
  Future<void> start(BiliDownloadEntryInfo e) =>
      cacheTaskPlayInfo(e, current: () => true);
  @override
  Future<LoadingState<PlayInfoData>> fetchCachePlayInfo(
    BiliDownloadEntryInfo entry,
  ) async {
    requests++;
    if (!started.isCompleted) started.complete();
    await waiting?.future;
    if (empty) return Success(PlayInfoData());
    return Success(
      PlayInfoData.fromJson({
        if (!chaptersOnly)
          'subtitle': {
            'subtitles': [
              {'lan': 'zh-Hans', 'type': 0, 'lan_doc': '中文'},
              {'lan': 'ai-en', 'type': 1, 'lan_doc': '英文（AI）'},
            ],
          },
        if (!captionsOnly)
          'view_points': [
            {'type': 2, 'from': 1, 'to': 9, 'content': title},
          ],
      }),
    );
  }

  @override
  Future<List<Subtitle>?> fetchFallbackSubtitles(
    BiliDownloadEntryInfo entry,
  ) async => null;
  @override
  Future<String?> fetchVtt(Subtitle subtitle) async => invalid == subtitle.lan
      ? 'broken'
      : 'WEBVTT\n\n00:00:01.000 --> 00:00:03.200\n$title';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late BiliDownloadEntryInfo entry;
  late _Downloads service;
  late File meta;
  late Directory hive;
  setUpAll(() async {
    hive = await Directory.systemTemp.createTemp('pilimax-cache-setting-');
    Hive.init(hive.path);
    GStorage.setting = await Hive.openBox('setting');
  });
  tearDownAll(() async {
    await Hive.close();
    await deleteTestDirectory(hive);
  });
  setUp(() async {
    root = await Directory.systemTemp.createTemp('pilimax-playinfo-');
    entry = downloadFixture(root.path);
    await Directory(entry.entryDirPath).create(recursive: true);
    service = _Downloads()..downloadList.add(entry);
    meta = File(path.join(entry.entryDirPath, PathUtils.playbackMetaName));
    await meta.writeAsString(
      jsonEncode({
        'version': 1,
        'sponsor_block': {'fetched_at': 77, 'items': []},
        'clip_info': {'fetched_at': 78, 'items': []},
        'other': 42,
      }),
    );
  });
  tearDown(() async {
    await deleteTestDirectory(root);
  });
  Future<String> firstText() async {
    final files = await DownloadPlaybackFiles.readSubtitles(entry.entryDirPath);
    return File(files.first.file).readAsString();
  }

  test('default on, persisted per job, old tasks keep captions and explicit refresh ignores the switch', () async {
    expect(Pref.cachePlayInfo, true);
    final old = BiliDownloadEntryInfo.fromJson(
      entry.toJson()..remove('cache_play_info'),
    );
    expect(old.cachePlayInfo, true);
    await GStorage.setting.put(SettingBoxKey.cachePlayInfo, false);
    final off = downloadFixture(root.path, cachePlayInfo: Pref.cachePlayInfo);
    await GStorage.setting.put(SettingBoxKey.cachePlayInfo, true);
    expect(BiliDownloadEntryInfo.fromJson(off.toJson()).cachePlayInfo, false);
    await service.start(off);
    expect(service.requests, 0);
    service.downloadList
      ..clear()
      ..add(off);
    expect(
      await service.updatePlayInfo(off),
      DownloadMetadataUpdateResult.updated,
    );
    expect(service.requests, 1);
    expect(await firstText(), contains('offline'));
    await service.start(entry);
    expect(service.requests, 2);
  });
  test('ordinary and AI VTTs and chapters reopen offline with other metadata intact', () async {
    final before = entry.toJson();
    expect(
      await service.updatePlayInfo(entry),
      DownloadMetadataUpdateResult.updated,
    );
    final tracks = await DownloadPlaybackFiles.readSubtitles(
      entry.entryDirPath,
    );
    expect(tracks.map((t) => t.subtitle.lan), ['zh-Hans', 'ai-en']);
    expect(tracks.last.subtitle.lanDoc, '英文（AI）');
    expect(tracks.last.subtitle.isAi, true);
    expect(await File(tracks.last.file).readAsString(), contains('offline'));
    final json = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
    final data = DownloadPlaybackMeta.fromJson(json);
    expect(
      (data.chapters!.items.single.fromMs, data.chapters!.items.single.toMs),
      (1000, 9000),
    );
    expect(data.sponsorBlock!.fetchedAt, 77);
    expect(data.clipInfo!.fetchedAt, 78);
    expect(json['other'], 42);
    expect(entry.toJson(), before);
    service
      ..title = 'part-two'
      ..chaptersOnly = true;
    expect(
      await service.updatePlayInfo(entry),
      DownloadMetadataUpdateResult.updated,
    );
    expect(await firstText(), contains('offline'));
    expect(await meta.readAsString(), contains('part-two'));
    service
      ..title = 'part-three'
      ..chaptersOnly = false
      ..captionsOnly = true;
    expect(
      await service.updatePlayInfo(entry),
      DownloadMetadataUpdateResult.updated,
    );
    expect(await meta.readAsString(), contains('part-two'));
    expect(await firstText(), contains('part-three'));
  });
  test('bad VTT, missing upstream data or malformed snapshot cannot erase an old download', () async {
    await service.start(entry);
    final old = await meta.readAsString();
    service
      ..invalid = 'ai-en'
      ..title = 'replacement';
    expect(
      await service.updatePlayInfo(entry),
      DownloadMetadataUpdateResult.failed,
    );
    expect(await firstText(), contains('offline'));
    expect(await meta.readAsString(), old);
    service.empty = true;
    expect(
      await service.updatePlayInfo(entry),
      DownloadMetadataUpdateResult.unavailable,
    );
    expect(await meta.readAsString(), old);
    service
      ..empty = false
      ..invalid = null;
    await meta.writeAsString('{broken');
    expect(
      await service.updatePlayInfo(entry),
      DownloadMetadataUpdateResult.failed,
    );
    expect(await firstText(), contains('offline'));
    expect(await meta.readAsString(), '{broken');
  });
  test('filesystem failure after one rename restores the previous track and removes staging files', () async {
    final folder = await Directory(path.join(entry.entryDirPath, 'subtitles'))
        .create();
    final old = await File(path.join(folder.path, 'zh-Hans.vtt'))
        .writeAsString('original');
    await Directory(path.join(folder.path, 'ai-en.vtt')).create();
    expect(
      await service.updatePlayInfo(entry),
      DownloadMetadataUpdateResult.failed,
    );
    expect(await old.readAsString(), 'original');
    expect(File(path.join(folder.path, 'index.json')).existsSync(), false);
    expect(
      Directory(entry.entryDirPath)
          .listSync()
          .where((e) => e.path.contains('.play-info-')),
      isEmpty,
    );
  });
  test(
    'deletion or cancellation rejects a response before publication',
    () async {
      service.waiting = Completer<void>();
      final update = service.updatePlayInfo(entry);
      await service.started.future;
      await service.deleteDownload(
        entry: entry,
        removeList: true,
        refresh: false,
      );
      service.waiting!.complete();
      expect(await update, DownloadMetadataUpdateResult.removed);
      expect(Directory(entry.entryDirPath).existsSync(), false);
    },
  );
  test('unsafe language identifiers do not escape the cache', () async {
    await expectLater(
      DownloadPlaybackFiles.replace(
        root: entry.entryDirPath,
        current: () => true,
        tracks: {
          Subtitle(lan: '../entry'):
              'WEBVTT\n\n00:00:00.000 --> 00:00:01.000\nX',
        },
      ),
      throwsFormatException,
    );
  });
  testWidgets(
    'completed entries share one manual action and cancel stops before the next item',
    (tester) async {
      service.waiting = Completer<void>();
      final two = downloadFixture(root.path, cid: 99);
      await tester.runAsync(
        () => Directory(two.entryDirPath).create(recursive: true),
      );
      service.downloadList.add(two);
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [FlutterSmartDialog.observer],
          builder: FlutterSmartDialog.init(),
          home: const Scaffold(body: Text('entry')),
        ),
      );
      final menu = showDownloadUpdateMenu(
        context: tester.element(find.text('entry')),
        downloadService: service,
        entries: [entry, two],
      );
      await tester.pumpAndSettle();
      expect(find.text('更新空降片段'), findsOneWidget);
      await tester.tap(find.text('更新字幕/分段'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(service.requests, 1);
      expect(find.text('取消'), findsOneWidget);
      await tester.tap(find.text('取消'));
      service.waiting!.complete();
      await tester.pumpAndSettle();
      await menu;
      expect(service.requests, 1);
      expect(
        await tester.runAsync(
          () => DownloadPlaybackFiles.readSubtitles(entry.entryDirPath),
        ),
        isEmpty,
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
  );
}
