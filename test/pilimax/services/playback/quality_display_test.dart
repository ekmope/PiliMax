import 'package:PiliMax/models/common/video/base_quality.dart';
import 'package:PiliMax/models/video/play/url.dart';
import 'package:flutter_test/flutter_test.dart';

VideoItem stream(
  int code, {
  bool extra = false,
  bool trial = false,
  String url = 'https://example.org/video',
  String codec = 'avc1',
}) => VideoItem(
  id: code,
  baseUrl: url,
  codecs: codec,
  quality: VideoQuality.fromCode(code),
  frameRate: '60000/1001',
  isPreview: trial,
  isUnlockStream: extra,
);

PlayUrlModel model(List<VideoItem> videos) =>
    PlayUrlModel(dash: Dash(duration: 600, video: videos));

void main() {
  test('no badge below 1080P+ even on additional or preview tracks', () {
    for (final code in [16, 32, 64, 74, 80, 100]) {
      final data = model([
        stream(code, extra: true),
        stream(code, trial: true),
      ]);
      expect(data.qualityBadgeLabel(code), isNull);
      expect(data.showsTrialBadge(code), isFalse);
    }
  });
  test(
    'high quality shows capability and only additional tracks get trial prefix',
    () {
      for (final code in [112, 116, 120, 125, 126, 127, 129]) {
        final data = model([stream(code, extra: true)]);
        expect(data.qualityBadgeLabel(code), startsWith('试看/'));
        expect(data.qualityBadgeLabel(code), endsWith('/60帧'));
        expect(data.isPreviewQuality(code), isFalse);
        expect(
          model([stream(code, trial: true)]).showsTrialBadge(code),
          isTrue,
        );
        expect(model([stream(code, url: '')]).qualityBadgeLabel(code), isNull);
      }
    },
  );
  test('preserves normal entitlement even if original codec was replaced', () {
    final data = model([stream(112)])..rememberOriginalQualities();
    data.dash!.video = [stream(112, extra: true), stream(120, extra: true)];
    expect(data.qualityBadgeLabel(112), '1080P+/60帧');
    expect(data.qualityBadgeLabel(120), '试看/4K/60帧');
  });
  test('late quality follows preference, ignores unplayable tracks and never downgrades', () {
    final data = model([stream(80)]);
    int? upgrade(int current, int preferred) => data.defaultQualityUpgrade(
      current: current,
      preferred: preferred,
      supportsCodec: (c) => c == 'avc1',
    );
    expect(upgrade(80, 120), isNull);
    data.dash!.video!.addAll([
      stream(112),
      stream(116, trial: true),
      stream(120),
      stream(125, url: ''),
      stream(126, codec: 'unknown'),
    ]);
    expect(upgrade(80, 116), 112);
    expect(upgrade(80, 120), 120);
    expect(upgrade(80, 126), 120);
    expect(upgrade(120, 80), isNull);
    expect(upgrade(80, 80), isNull);
  });
}
