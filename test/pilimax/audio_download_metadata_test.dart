import 'package:PiliMax/models_new/download/bili_download_entry_info.dart';
import 'package:PiliMax/plugin/pl_player/models/data_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BiliDownloadEntryInfo entry() => BiliDownloadEntryInfo(
    isCompleted: false,
    totalBytes: 0,
    downloadedBytes: 0,
    title: 'audio',
    cover: '',
    preferedVideoQuality: 80,
    guessedTotalBytes: 0,
    totalTimeMilli: 1000,
    danmakuCount: 0,
    avid: 1,
    bvid: 'test',
  );
  test(
    'audio metadata survives serialization and old entries remain video',
    () {
      final original = entry()
        ..audioOnly = true
        ..audioQuality = 30280
        ..audioQualityPithyDescription = '192K';
      final restored = BiliDownloadEntryInfo.fromJson(original.toJson());
      expect(restored.audioOnly, isTrue);
      expect(restored.audioQuality, 30280);
      expect(restored.qaBadgeText, '音频');
      final legacy = original.toJson()..remove('audio_only');
      expect(BiliDownloadEntryInfo.fromJson(legacy).audioOnly, isFalse);
    },
  );
  test('audio-only file has one primary stream and no external audio', () {
    final source = FileSource(
      dir: 'cache',
      isMp4: false,
      hasDashAudio: true,
      audioOnly: true,
      typeTag: 'audio_30280',
    );
    expect(source.audioSource, isNull);
    expect(source.videoSource, contains('audio_30280'));
  });
}
