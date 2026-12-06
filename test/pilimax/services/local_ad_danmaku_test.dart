import 'package:PiliMax/pilimax/services/local_ad_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('understands spoken, dotted, and shorthand destination times', () {
    for (final (text, destination) in [
      ('两分十秒空降', 130000),
      ('正片 2.10', 130000),
      ('空降：２：１０', 130000),
      ('空降210', 130000),
      ('2:10 正片开始', 130000),
    ]) {
      final result = LocalAdDanmakuDetector.analyze(
        durationMs: 200000,
        danmaku: [(timeMs: 99000, text: '广告来了'), (timeMs: 100000, text: text)],
      ).candidates;
      expect(result.single.startMs, 99000, reason: text);
      expect(result.single.endMs, destination, reason: text);
      expect(result.single.autoEligible, isTrue, reason: text);
    }
  });

  test(
    'uses Bilibili web arrow-key offsets and prefers a named destination',
    () {
      final result = LocalAdDanmakuDetector.analyze(
        durationMs: 260000,
        danmaku: const [
          (timeMs: 98000, text: '广告开始了'),
          (timeMs: 100000, text: '向右8下'),
          (timeMs: 103000, text: '指路 2:19'),
        ],
      ).candidates;
      expect(result.single.startMs, 98000);
      expect(result.single.endMs, 139000);
      expect(result.single.autoEligible, isTrue);

      final approximate = LocalAdDanmakuDetector.analyze(
        durationMs: 260000,
        danmaku: const [
          (timeMs: 98000, text: '广告开始了'),
          (timeMs: 100000, text: '等2秒右8下'),
        ],
      ).candidates;
      expect(approximate.single.endMs, 142000);
    },
  );

  test(
    'a lone ad pointer or duplicate messages never corroborate themselves',
    () {
      final alone = LocalAdDanmakuDetector.analyze(
        durationMs: 260000,
        danmaku: const [(timeMs: 85000, text: '跳过广告 2:15')],
      ).candidates;
      expect(alone.single.endMs, 135000);
      expect(alone.single.autoEligible, isFalse);

      final result = LocalAdDanmakuDetector.analyze(
        durationMs: 260000,
        danmaku: const [
          (timeMs: 85000, text: '跳过广告 2:15'),
          (timeMs: 86000, text: '跳过广告2:15！'),
        ],
      ).candidates;
      expect(result.single.endMs, 135000);
      expect(result.single.autoEligible, isFalse);

      final withArrival = LocalAdDanmakuDetector.analyze(
        durationMs: 260000,
        danmaku: const [
          (timeMs: 85000, text: '跳过广告 2:15'),
          (timeMs: 137000, text: '感谢指路'),
        ],
      ).candidates;
      expect(withArrival.single.autoEligible, isTrue);
    },
  );

  test(
    'subtitle offers can give an ordinary pointer independent ad evidence',
    () {
      final result = LocalAdDanmakuDetector.analyze(
        durationMs: 260000,
        danmaku: const [(timeMs: 100000, text: '空降 2:30')],
        subtitles: const [
          (startMs: 97000, endMs: 99000, text: '评论区领优惠券'),
          (startMs: 115000, endMs: 118000, text: '用这个优惠码下单'),
        ],
      ).candidates;
      expect(result.single.startMs, 97000);
      expect(result.single.autoEligible, isTrue);
    },
  );

  test('filters negation, amounts, left and right combined, and opening navigation', () {
    final result = LocalAdDanmakuDetector.analyze(
      durationMs: 360000,
      danmaku: const [
        (timeMs: 15000, text: '空降 2:30'),
        (timeMs: 16000, text: '2:30 正片'),
        (timeMs: 90000, text: '不是广告 2:00'),
        (timeMs: 90000, text: '别跳过 2:10'),
        (timeMs: 90000, text: '价格 2.10 元'),
        (timeMs: 90000, text: '左右各右8下'),
      ],
    ).candidates;
    expect(result, isEmpty);
  });

  test('exposes an arrival timestamp even without a complete interval', () {
    final result = LocalAdDanmakuDetector.analyze(
      durationMs: 260000,
      danmaku: const [
        (timeMs: 151000, text: '感谢指路'),
        (timeMs: 98000, text: '广告开始了'),
      ],
    );
    expect(result.arrivalsMs, [151000]);
    expect(result.candidates, isEmpty);
  });
}
