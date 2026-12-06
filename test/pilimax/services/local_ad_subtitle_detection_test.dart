import 'package:PiliMax/pilimax/services/local_ad_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const durationMs = 300000;

  test(
    'joins split sponsor wording with promotion and a return in context',
    () {
      final ads = LocalAdDetector.detect(
        durationMs: durationMs,
        subtitles: [
          _caption(100, 102, '今天先说一句，本期视频由'),
          _caption(102, 104, '北岸品牌赞助'),
          _caption(105, 107, '点击简介里的链接'),
          _caption(109, 111, '新用户首次下单可以领取优惠券'),
          _caption(112, 114, '活动还赠送配件'),
          _caption(116, 118, '接下来回到正题'),
        ],
      );
      expect(ads.single, (
        startMs: 100000,
        endMs: 116000,
        source: LocalAdEvidence.subtitle,
        autoEligible: true,
      ));
    },
  );

  test('keeps bounded subtitle-only promotion clusters available manually', () {
    const body = [
      (startMs: 50000, endMs: 52000, text: '点击置顶里的链接'),
      (startMs: 54500, endMs: 57500, text: '可以领券，限时免费试用'),
    ];
    final ads = LocalAdDetector.detect(durationMs: durationMs, subtitles: body);
    expect(ads.single, (
      startMs: 50000,
      endMs: 57500,
      source: LocalAdEvidence.subtitle,
      autoEligible: false,
    ));
    expect(
      LocalAdDetector.detect(
        durationMs: durationMs,
        title: '第一课教程与操作说明',
        subtitles: body,
      ),
      isEmpty,
    );
  });

  test('ignores quoted sponsor examples and negated captions', () {
    expect(
      LocalAdDetector.detect(
        durationMs: durationMs,
        subtitles: [
          _caption(30, 32, '我们举例讲一下广告文案'),
          _caption(33, 35, '本期视频由北岸品牌赞助'),
          _caption(36, 38, '点击置顶链接'),
          _caption(39, 41, '还有专属优惠券和免费试用'),
          _caption(42, 44, '广告结束'),
          _caption(70, 72, '请勿'),
          _caption(72, 75, '点击置顶链接'),
          _caption(77, 80, '不要输入优惠码'),
        ],
      ),
      isEmpty,
    );
  });

  test('uses the end of a matching chapter once the read is established', () {
    final ads = LocalAdDetector.detect(
      durationMs: durationMs,
      chapters: const [(startMs: 98000, endMs: 119000, title: '插曲')],
      subtitles: [
        _caption(100, 102, '本期节目由北岸品牌赞助'),
        _caption(104, 106, '前往官网领取优惠券'),
        _caption(108, 110, '会员支持售后服务'),
        _caption(114, 117, '现在可以试用'),
      ],
    );
    expect(ads.single, (
      startMs: 100000,
      endMs: 119000,
      source: LocalAdEvidence.subtitle,
      autoEligible: true,
    ));
  });

  test('uses corroborated danmaku to close a sustained captioned read', () {
    final ads = LocalAdDetector.detect(
      durationMs: durationMs,
      danmaku: const [
        (timeMs: 101000, text: '广告来了'),
        (timeMs: 103000, text: '空降 02:04'),
        (timeMs: 124000, text: '感谢指路'),
      ],
      subtitles: [
        _caption(100, 102, '本期视频由北岸品牌赞助'),
        _caption(103, 105, '前往官网领取优惠券'),
        _caption(108, 111, '新用户现在可以试用'),
        _caption(115, 118, '还会赠送配件'),
      ],
    );
    expect(ads.single, (
      startMs: 100000,
      endMs: 124000,
      source: LocalAdEvidence.subtitle,
      autoEligible: true,
    ));
  });

  test('does not use a mention of the upcoming ad end as the boundary', () {
    final ads = LocalAdDetector.detect(
      durationMs: durationMs,
      subtitles: [
        _caption(100, 102, '本期节目由北岸品牌赞助'),
        _caption(104, 106, '前往官网领取优惠券'),
        _caption(108, 110, '广告结束前，记得领取赠品'),
        _caption(114, 116, '今天下单还有立减'),
        _caption(119, 121, '广告结束'),
      ],
    );
    expect(ads.single.endMs, 119000);
    expect(ads.single.autoEligible, isTrue);
  });

  test('separates adjacent sponsor reads at a new independent disclosure', () {
    final ads = LocalAdDetector.detect(
      durationMs: durationMs,
      subtitles: [
        _caption(100, 102, '本期视频由北岸品牌赞助'),
        _caption(103, 105, '点击链接领取优惠券'),
        _caption(107, 110, '现在可以试用'),
        _caption(115, 117, '这段视频由远山品牌赞助'),
        _caption(120, 122, '点击官网查看'),
        _caption(125, 127, '广告结束'),
      ],
    );
    expect(ads.map((item) => (item.startMs, item.endMs, item.autoEligible)), [
      (100000, 110000, false),
      (115000, 125000, true),
    ]);
  });

  test('downgrades a sponsor read with a wide gap in subtitle coverage', () {
    final ads = LocalAdDetector.detect(
      durationMs: durationMs,
      subtitles: [
        _caption(100, 102, '本期视频由北岸品牌赞助'),
        _caption(112, 114, '点击置顶链接'),
        _caption(116, 118, '还可以领取优惠券'),
        _caption(122, 124, '广告结束'),
      ],
    );
    expect(ads.single.autoEligible, isFalse);
    expect(ads.single.endMs, 122000);
  });
}

LocalAdSubtitle _caption(int start, int end, String text) =>
    (startMs: start * 1000, endMs: end * 1000, text: text);
