import 'package:PiliMax/pilimax/services/local_ad_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const durationMs = 300000;

  test('auto skip requires eligibility and a playhead near the start', () {
    final candidate = LocalAdDetector.detect(
      durationMs: durationMs,
      chapters: const [(startMs: 20000, endMs: 40000, title: '广告')],
    ).single;

    expect(candidate.canAutoSkipAt(19999), isFalse);
    expect(candidate.canAutoSkipAt(20000), isTrue);
    expect(candidate.canAutoSkipAt(21500), isTrue);
    expect(candidate.canAutoSkipAt(21501), isFalse);
    expect(candidate.canAutoSkipAt(40000), isFalse);
  });

  test('keeps bounded, explicitly labelled chapters', () {
    expect(
      LocalAdDetector.detect(
        durationMs: durationMs,
        chapters: const [
          (startMs: 20000, endMs: 40000, title: '【廣告環節】'),
          (startMs: 41000, endMs: 55000, title: '无广告的产品评测'),
          (startMs: 55000, endMs: 70000, title: '广告是如何拍摄的'),
          (startMs: 297000, endMs: 310000, title: '广告'),
          (startMs: 91000, endMs: 90000, title: '广告'),
          (startMs: 0, endMs: 250000, title: '广告'),
        ],
      ),
      const [
        (
          startMs: 20000,
          endMs: 40000,
          source: LocalAdEvidence.chapter,
          autoEligible: true,
        ),
      ],
    );
  });

  test('uses the next timestamp or an explicitly written end', () {
    expect(
      LocalAdDetector.detect(
        durationMs: durationMs,
        description: '''
00:00 开场
00:30：广告：品牌
00:48 正片
[01:40～02:03] 赞助环节
04:30 广告
''',
      ),
      const [
        (
          startMs: 30000,
          endMs: 48000,
          source: LocalAdEvidence.description,
          autoEligible: true,
        ),
        (
          startMs: 100000,
          endMs: 123000,
          source: LocalAdEvidence.description,
          autoEligible: true,
        ),
      ],
    );
  });

  test('skips ambiguous or missing explicit description boundaries', () {
    expect(
      LocalAdDetector.detect(
        durationMs: durationMs,
        description: '''
P1
00:30 广告
00:70 正片
P2
00:20 开场
00:40 正片
''',
      ),
      isEmpty,
    );
    expect(
      LocalAdDetector.detect(durationMs: durationMs, description: '01:00 广告'),
      isEmpty,
    );
  });

  test('finds a sponsorship with a pitch and an observed return', () {
    expect(
      LocalAdDetector.detect(
        durationMs: durationMs,
        subtitles: const [
          (startMs: 45000, endMs: 47500, text: '這期影片的評測開始了'),
          (startMs: 50000, endMs: 52000, text: '本期视频由测试品牌赞助'),
          (startMs: 60000, endMs: 63000, text: '评论区有链接和优惠'),
          (startMs: 71000, endMs: 74000, text: '好，回到正题'),
          (startMs: 80000, endMs: 84000, text: 'This video is sponsored by X'),
          (startMs: 90000, endMs: 93000, text: 'End of the sponsor segment'),
        ],
      ),
      const [
        (
          startMs: 50000,
          endMs: 71000,
          source: LocalAdEvidence.subtitle,
          autoEligible: false,
        ),
        (
          startMs: 80000,
          endMs: 90000,
          source: LocalAdEvidence.subtitle,
          autoEligible: false,
        ),
      ],
    );
  });

  test(
    'only short, explicitly bounded sponsor reads with a pitch allow auto skip',
    () {
      final candidates = LocalAdDetector.detect(
        durationMs: 600000,
        subtitles: const [
          (startMs: 10000, endMs: 12000, text: '本期视频由测试品牌赞助'),
          (startMs: 20000, endMs: 22000, text: '评论区可以领券'),
          (startMs: 30000, endMs: 32000, text: '广告结束'),
          (startMs: 50000, endMs: 52000, text: '本期视频由测试品牌赞助'),
          (startMs: 150000, endMs: 152000, text: '使用优惠码'),
          (startMs: 180000, endMs: 182000, text: '广告结束'),
        ],
      );

      expect(candidates.map((item) => item.canAutoSkipAt(item.startMs)), [
        true,
        false,
      ]);
    },
  );

  test('keeps discussion, generic links and unbounded pitches in playback', () {
    expect(
      LocalAdDetector.detect(
        durationMs: durationMs,
        subtitles: const [
          (startMs: 10000, endMs: 12000, text: '本视频没有任何赞助'),
          (startMs: 15000, endMs: 18000, text: '评论区有产品的链接'),
          (startMs: 25000, endMs: 27500, text: '回到正题'),
          (startMs: 30000, endMs: 37000, text: '本期视频由测试品牌赞助'),
          (startMs: 39000, endMs: 41000, text: '回到正题'),
          (startMs: 120000, endMs: 122500, text: '这段是广告'),
          (startMs: 134000, endMs: 138000, text: '输入我们的折扣码'),
        ],
      ),
      isEmpty,
    );
  });

  test('repeated or single pointers cannot corroborate themselves', () {
    final candidates = LocalAdDetector.detect(
      durationMs: durationMs,
      danmaku: const [
        (timeMs: 120000, text: '跳过广告 3:00'),
        (timeMs: 120500, text: '跳过广告 3:00！'),
        (timeMs: 90000, text: '空降 1:55'),
        (timeMs: 90100, text: '空降 1:55'),
        (timeMs: 90200, text: '指路 1:55'),
      ],
    );
    expect(candidates.map((item) => item.endMs), [115000, 180000]);
    expect(candidates.every((item) => !item.autoEligible), isTrue);
  });

  test('combines a forward pointer with an independent nearby cue', () {
    expect(
      LocalAdDetector.detect(
        durationMs: durationMs,
        danmaku: const [
          (timeMs: 49000, text: '这段是广告'),
          (timeMs: 51000, text: '空降 1:19'),
          (timeMs: 51500, text: '空降 1:19!'),
          (timeMs: 195000, text: '跳过广告 3:40'),
          (timeMs: 197000, text: '空降 3:40'),
          (timeMs: 223000, text: '广告开始了'),
          (timeMs: 224000, text: '空降 3:30'),
          (timeMs: 225000, text: '空降 6:00'),
        ],
      ),
      const [
        (
          startMs: 49000,
          endMs: 79000,
          source: LocalAdEvidence.danmaku,
          autoEligible: true,
        ),
        (
          startMs: 195000,
          endMs: 220000,
          source: LocalAdEvidence.danmaku,
          autoEligible: true,
        ),
      ],
    );
  });

  test('overlapping inference never widens the author boundary', () {
    expect(
      LocalAdDetector.detect(
        durationMs: durationMs,
        chapters: const [(startMs: 50000, endMs: 70000, title: '广告')],
        description: '00:40–01:20 赞助',
        danmaku: const [
          (timeMs: 45000, text: '广告开始'),
          (timeMs: 46000, text: '空降 1:29'),
        ],
      ),
      const [
        (
          startMs: 50000,
          endMs: 70000,
          source: LocalAdEvidence.chapter,
          autoEligible: true,
        ),
      ],
    );
  });

  test('conflicting inferred end times keep the better interval manual', () {
    const captions = (
      startMs: 10000,
      endMs: 40000,
      source: LocalAdEvidence.subtitle,
      autoEligible: true,
    );
    const danmaku = (
      startMs: 12000,
      endMs: 50000,
      source: LocalAdEvidence.danmaku,
      autoEligible: true,
    );
    expect(LocalAdDetector.reconcile([danmaku, captions]), [
      captions.manualOnly,
    ]);
  });

  test(
    'a failed source retains its old manual candidate until it refreshes',
    () {
      const retained = (
        startMs: 20000,
        endMs: 40000,
        source: LocalAdEvidence.subtitle,
        autoEligible: true,
      );
      const removed = (
        startMs: 70000,
        endMs: 90000,
        source: LocalAdEvidence.danmaku,
        autoEligible: false,
      );
      const fresh = (
        startMs: 110000,
        endMs: 130000,
        source: LocalAdEvidence.chapter,
        autoEligible: true,
      );
      expect(
        LocalAdDetector.mergeRefresh(
          durationMs: durationMs,
          fresh: [fresh],
          previous: [retained, removed],
          unavailable: {LocalAdEvidence.subtitle},
        ),
        [retained.manualOnly, fresh],
      );
    },
  );
}
