import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as path;
import 'package:PiliMax/grpc/bilibili/app/listener/v1.pb.dart'
    show PlaylistSource;
import 'package:PiliMax/models_new/download/bili_download_entry_info.dart';
import 'package:PiliMax/pages/audio/controller.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/pages/audio/offline_audio_queue.dart';
import 'package:PiliMax/pilimax/utils/storage/watch_progress_store.dart';
import 'package:PiliMax/services/audio_handler.dart';
import 'package:PiliMax/services/service_locator.dart';
import 'package:PiliMax/utils/path_utils.dart';

import 'download_fixture.dart';

class _Streams implements PlayerStream {
  @override
  Stream<Duration> get position => const Stream.empty();
  @override
  Stream<Duration> get duration => const Stream.empty();
  @override
  Stream<bool> get completed => const Stream.empty();
  @override
  Stream<bool> get playing => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _LocalPlayer implements Player {
  @override
  final state = PlayerState();
  @override
  final stream = _Streams();
  @override
  bool disposed = false;
  final opened = <Media>[];
  final plays = StreamController<int>.broadcast();
  @override
  Future<void> open(
    Playable playable, {
    bool play = true,
    bool synchronized = true,
  }) async {
    final media = playable as Media;
    expect(File(media.uri).existsSync(), true);
    expect(play, false);
    opened.add(media);
    state
      ..duration = const Duration(seconds: 120)
      ..position = media.start ?? Duration.zero
      ..playing = false;
  }

  @override
  Future<void> setVolume(double value, {bool synchronized = true}) async {}
  @override
  Future<void> play({bool synchronized = true}) async {
    state.playing = true;
    plays.add(opened.length);
  }

  @override
  Future<void> pause({bool synchronized = true}) async {
    state.playing = false;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await plays.close();
  }

  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName == #getProperty) return '';
    return super.noSuchMethod(i);
  }
}

class _Audio extends AudioController {
  final local = _LocalPlayer();
  @override
  Future<Player> createPlayer(PlayerConfiguration configuration) async => local;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late BiliDownloadEntryInfo mixed, separate, only;
  late OfflineAudioQueue queue;
  late VideoPlayerServiceHandler media;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pilimax-queue-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.watchProgressStore = WatchProgressStore(
      await Hive.openBox<int>('watch'),
      orderStore: GStorage.localCache,
    );
  });
  tearDownAll(() async {
    await GStorage.watchProgressStore.beginClose();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  setUp(() async {
    Get.testMode = true;
    media = VideoPlayerServiceHandler()..enableBackgroundPlay = true;
    videoPlayerServiceHandler = media;
    BiliDownloadEntryInfo entry(int cid) =>
        downloadFixture(dir.path, cid: cid)..totalTimeMilli = 120000;
    mixed = entry(3)..mediaType = 1;
    separate = entry(7)
      ..mediaType = 2
      ..hasDashAudio = true;
    only = entry(9)
      ..mediaType = 2
      ..audioOnly = true
      ..typeTag = 'audio_30280';
    for (final e in [mixed, separate, only]) {
      final folder = await Directory(path.join(e.entryDirPath, e.typeTag))
          .create(recursive: true);
      final names = e.mediaType == 1
          ? [PathUtils.videoNameType1]
          : [
              PathUtils.videoNameType2,
              if (e.hasDashAudio) PathUtils.audioNameType2,
            ];
      for (final name in names) {
        await File(path.join(folder.path, name)).writeAsBytes([1, 2, 3]);
      }
    }
    await GStorage.watchProgressStore.clear();
    queue = OfflineAudioQueue.from([only, mixed, separate, only], mixed)!;
  });
  tearDown(() {
    videoPlayerServiceHandler = null;
    media.forceClear();
    Get.reset();
  });
  test('local audio file, merged MP4 and split DASH keep the selected folder order', () {
    expect(queue.entries.keys, [9, 3, 7]);
    expect(queue.initialIndex, 1);
    expect(OfflineAudioQueue.source(only), endsWith('video.m4s'));
    expect(OfflineAudioQueue.source(mixed), endsWith('0.mp4'));
    expect(OfflineAudioQueue.source(separate), endsWith('audio.m4s'));
    expect(OfflineAudioQueue.from([separate], mixed), isNull);
    expect(OfflineAudioQueue.from([only], only)!.playlist(), hasLength(1));
    separate.isCompleted = false;
    expect(OfflineAudioQueue.from([separate], separate), isNull);
  });
  test(
    'missing audio and unsafe type tags never fall back to a video or URL',
    () async {
      await File(OfflineAudioQueue.source(separate)!).delete();
      expect(OfflineAudioQueue.from([separate], separate), isNull);
      only.typeTag = '../x';
      expect(OfflineAudioQueue.source(only), isNull);
    },
  );
  test(
    'resuming a completed episode starts over and persistence is per CID',
    () async {
      await OfflineAudioQueue.save(only, const Duration(milliseconds: 41000));
      await OfflineAudioQueue.save(
        mixed,
        const Duration(seconds: 119),
        completed: true,
      );
      expect(OfflineAudioQueue.resume(only), const Duration(seconds: 41));
      expect(OfflineAudioQueue.resume(mixed), isNull);
      expect(GStorage.watchProgressStore.get('3'), 120000);
    },
  );
  test('audio page and system callbacks switch only local files and sync exact progress back to video', () async {
    await GStorage.watchProgressStore.put('3', 30250);
    Get.routing.args = {
      'oid': mixed.avid,
      'subId': [mixed.cid],
      'itemType': 0,
      'from': PlaylistSource.MEDIA_LIST,
      'offline': queue,
    };
    final c = _Audio();
    addTearDown(c.onClose);
    final p = c.local;
    Future<void> run(void Function() action) async {
      final done = p.plays.stream.first.timeout(const Duration(seconds: 4));
      action();
      await done;
      await Future<void>.delayed(Duration.zero);
    }

    await run(c.onInit);
    expect(c.index, 1);
    expect(p.opened.single.start, const Duration(milliseconds: 30250));
    expect(media.mediaItem.value?.artUri, isNull);
    expect(media.hasEpisodes?.call(), true);
    p.state.position = const Duration(milliseconds: 32251);
    await run(media.skipToNext);
    expect(c.index, 2);
    expect(p.opened.last.uri, endsWith(PathUtils.audioNameType2));
    expect(c.playNext(), false);
    expect(GStorage.watchProgressStore.get('3'), 32251);
    await run(media.skipToPrevious);
    expect(p.opened.last.start, const Duration(milliseconds: 32251));
    await run(() {
      c
        ..playIndex(2)
        ..playIndex(0);
    });
    expect(c.index, 0);
    expect(c.playPrev(), false);
    expect(p.opened, hasLength(4));
    expect(p.opened.last.uri, endsWith(PathUtils.videoNameType2));
    p.state.position = const Duration(milliseconds: 15200);
    await c.syncBackToVideoPlayer();
    expect(GStorage.watchProgressStore.get('9'), 15200);
    expect(p.opened.every((m) => path.isAbsolute(m.uri)), true);
    await media.pause();
    expect(c.isPlaying(), false);
    await media.play();
    expect(c.isPlaying(), true);
  });
}
