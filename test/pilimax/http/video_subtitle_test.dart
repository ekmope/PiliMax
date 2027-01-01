import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliMax/utils/subtitle_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('subtitle preprocessing initializes the filler pattern', () {
    final result = VideoHttp.preprocessSubtitlesForAi([
      {'from': 0, 'content': 'hello'},
    ]);

    expect(result.text, '[00:00] hello');
    expect(result.isTooLong, isFalse);
  });

  test('清理独立口头语，保留有意义的相邻词并跳过坏行', () {
    final result = VideoHttp.preprocessSubtitlesForAi([
      null,
      {'from': -1, 'content': '跳过'},
      {'from': double.infinity, 'content': '跳过'},
      {'from': 0, 'content': '嗯嗯'},
      {'from': 1.5, 'content': '啊，那个视频的金额'},
      {'from': 3601, 'content': '就是说，第二段'},
    ]);
    expect(result.text, '[00:00:01] 那个视频的金额\n[01:00:01] 第二段');
  });

  test('字幕候选地址优先主轨，回退到 V2，归一化后去重', () {
    const url = 'https://subtitle.example.invalid/body?x=1';
    final item = Subtitle(
      lan: 'zh',
      subtitleUrl: url.substring(6),
      subtitleUrlV2: url,
    );
    expect(item.remoteUrls, [url]);
    item.subtitleUrl = 'http://subtitle.example.invalid/first';
    expect(item.remoteUrls, ['https://subtitle.example.invalid/first', url]);
    for (final invalid in [
      null,
      '',
      'file:///path',
      'https://name@host/sub',
      'https://host:9000/sub',
      '/path',
    ]) {
      item.subtitleUrl = invalid;
      expect(item.remoteUrls, [url]);
    }
  });

  test('先舍入总毫秒，再按秒、分钟和小时进位', () {
    final body = [
      {'from': 1.9996, 'to': 59.9994, 'content': 'a'},
      {'from': 59.9996, 'to': 3599.9996, 'content': 'b'},
    ];
    expect(
      SubtitleUtils.json2Srt(body),
      contains('00:00:02,000 --> 00:00:59,999'),
    );
    expect(
      SubtitleUtils.json2Srt(body),
      contains('00:01:00,000 --> 01:00:00,000'),
    );
    expect(
      SubtitleUtils.json2Vtt(body),
      contains('00:01:00.000 --> 01:00:00.000'),
    );
    expect(
      SubtitleUtils.bccToSrt(body),
      contains('00:01:00,000 --> 01:00:00,000'),
    );
    for (final invalid in [double.nan, -1, double.infinity]) {
      expect(
        () => SubtitleUtils.json2Srt([
          {'from': invalid, 'to': 2, 'content': 'bad'},
        ]),
        throwsFormatException,
      );
    }
  });
}
