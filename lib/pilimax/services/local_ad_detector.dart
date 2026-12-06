enum LocalAdEvidence { chapter, description, subtitle, danmaku }

typedef LocalAdChapter = ({int startMs, int endMs, String title});
typedef LocalAdSubtitle = ({int startMs, int endMs, String text});
typedef LocalAdDanmaku = ({int timeMs, String text});
typedef LocalAdCandidate = ({
  int startMs,
  int endMs,
  LocalAdEvidence source,
  bool autoEligible,
});

extension LocalAdSkipPolicy on LocalAdCandidate {
  bool canAutoSkipAt(int positionMs) =>
      autoEligible &&
      positionMs >= startMs &&
      positionMs < endMs &&
      positionMs - startMs <= 1500;
}

/// Finds possible ad intervals from the data for a single video part.
abstract final class LocalAdDetector {
  static const _second = 1000;
  static const _maxSegmentMs = 240 * _second;
  static const _maxDanmakuTextLength = 80;
  static const _labels = {
    '广告',
    '广告环节',
    '广告时间',
    '赞助',
    '赞助环节',
    '赞助商介绍',
    '推广',
    '推广环节',
    '商单',
    '恰饭',
    '恰饭时间',
    'ad',
    'ads',
    'advertisement',
    'sponsor',
    'sponsor segment',
    'sponsored segment',
  };
  static final _labelPunctuation = RegExp(r'[\[\]【】()（）]');
  static const _clock = r'[0-9]{1,3}[:：][0-9]{2}(?:[:：][0-9]{2})?';
  static final _clockSeparator = RegExp(r'[:：]');
  static final _descriptionRange = RegExp(
    '^\\s*[\\[【(（]?($_clock)\\s*[-—–~～至到]\\s*($_clock)'
    r'[\]】)）]?\s*(?:[-—–:：|、]\s*)?([^0-9\s:：].*)$',
  );
  static final _descriptionEntry = RegExp(
    '^\\s*[\\[【(（]?($_clock)[\\]】)）]?\\s*'
    r'(?:[-—–:：|、]\s*)?([^0-9\s:：].*)$',
  );
  static final _sponsorship = RegExp(
    r'^(?:(?:这期|这段|本期|本段|本视频)(?:视频|内容|节目)?(?:是)?由.{1,24}(?:赞助|冠名)'
    r'|(?:本期|本集)?(?:视频)?赞助商是|(?:这段|接下来)(?:是|为)(?:广告|赞助内容)'
    r"|(?:this (?:video|episode|segment) is|today['’]s video is) sponsored by\b"
    r'|this is a paid promotion\b)',
  );
  static final _pitch = RegExp(
    r'(?:(?:评论区|简介|置顶).{0,12}(?:链接|领券|下单|优惠)'
    r'|(?:使用|输入).{0,8}(?:优惠码|折扣码)'
    r'|(?:promo code|discount code|link in (?:the )?description)\b)',
  );
  static final _explicitReturn = RegExp(
    r'^(?:广告(?:到这里就)?结束|赞助环节结束|end of (?:the )?(?:ad|sponsor segment)\b)',
  );
  static final _returnToContent = RegExp(
    r'^(?:好[，,\s]*)?(?:回到(?:正题|正片|刚才的话题|视频内容)|继续刚才的话题'
    r'|back to (?:the video|the story|our topic)\b)',
  );
  static final _danmakuPointer = RegExp(
    '^(跳过(?:这段)?广告|广告(?:结束|到)|跳过赞助|空降|传送门|指路)'
    '\\s*[:：→]?\\s*($_clock)'
    r'\s*[.!。！]?$',
  );
  static final _adReaction = RegExp(
    r'^(?:广告开始了?|这段是广告|开始恰饭了?|恭喜.{0,6}接广|赞助环节开始了?)[!！。~～]*$',
  );

  static bool isPotentialDanmakuEvidence(String text) {
    if (text.length > _maxDanmakuTextLength) return false;
    final normalized = _normalize(text);
    return _adReaction.hasMatch(normalized) ||
        _danmakuPointer.hasMatch(normalized);
  }

  static List<LocalAdCandidate> detect({
    required int durationMs,
    String description = '',
    Iterable<LocalAdChapter> chapters = const [],
    Iterable<LocalAdSubtitle> subtitles = const [],
    Iterable<LocalAdDanmaku> danmaku = const [],
  }) {
    if (durationMs <= 0) return const [];

    final candidates =
        <LocalAdCandidate>[
            for (final chapter in chapters)
              if (_isAdLabel(chapter.title))
                (
                  startMs: chapter.startMs,
                  endMs: chapter.endMs,
                  source: LocalAdEvidence.chapter,
                  autoEligible: true,
                ),
            ..._fromDescription(description),
            ..._fromSubtitles(subtitles),
            ..._fromDanmaku(danmaku, durationMs),
          ]
          ..removeWhere((candidate) {
            final length = candidate.endMs - candidate.startMs;
            final inferred =
                candidate.source.index >= LocalAdEvidence.subtitle.index;
            return candidate.startMs < 0 ||
                candidate.endMs > durationMs ||
                length < (inferred ? 6 : 3) * _second ||
                length > _maxSegmentMs ||
                length * 3 > durationMs * 2;
          })
          ..sort((a, b) {
            final priority = a.source.index.compareTo(b.source.index);
            if (priority != 0) return priority;
            final start = a.startMs.compareTo(b.startMs);
            return start != 0 ? start : a.endMs.compareTo(b.endMs);
          });

    // Keep an explicit boundary when another source disagrees with it.
    // Combining the outer bounds can include part of the actual video.
    final result = <LocalAdCandidate>[];
    for (final candidate in candidates) {
      if (!result.any(
        (existing) =>
            existing.startMs < candidate.endMs &&
            candidate.startMs < existing.endMs,
      )) {
        result.add(candidate);
      }
    }
    return result..sort((a, b) => a.startMs.compareTo(b.startMs));
  }

  static bool _isAdLabel(String title) {
    final label = _normalize(title).replaceAll(_labelPunctuation, '').trim();
    return _labels.contains(label.split(_clockSeparator).first.trim());
  }

  static const _variants = {
    '廣告': '广告',
    '贊助': '赞助',
    '環節': '环节',
    '時間': '时间',
    '推廣': '推广',
    '簡介': '简介',
    '連結': '链接',
    '優惠': '优惠',
    '結束': '结束',
    '正題': '正题',
    '跳過': '跳过',
    '這': '这',
  };
  static final _traditional = RegExp(_variants.keys.join('|'));

  static String _normalize(String text) => text
      .trim()
      .toLowerCase()
      .replaceAllMapped(_traditional, (match) => _variants[match[0]]!);

  static int? _parseClock(String clock) {
    final parts = clock
        .split(_clockSeparator)
        .map(int.parse)
        .toList(growable: false);
    if (parts.last >= 60 || (parts.length == 3 && parts[1] >= 60)) return null;
    return parts.fold<int>(0, (total, value) => total * 60 + value) * _second;
  }

  static Iterable<LocalAdCandidate> _fromDescription(String description) sync* {
    final entries = <({int timeMs, String title})>[];
    final explicit = <LocalAdCandidate>[];
    var ordered = true;
    for (final rawLine in description.split('\n')) {
      final line = rawLine.trim();
      final range = _descriptionRange.firstMatch(line);
      if (range != null) {
        final startMs = _parseClock(range[1]!);
        final endMs = _parseClock(range[2]!);
        if (startMs != null && endMs != null && _isAdLabel(range[3]!)) {
          explicit.add((
            startMs: startMs,
            endMs: endMs,
            source: LocalAdEvidence.description,
            autoEligible: true,
          ));
        }
        continue;
      }
      final entry = _descriptionEntry.firstMatch(line);
      if (entry == null) continue;
      final timeMs = _parseClock(entry[1]!);
      if (timeMs == null) continue;
      // Repeated or decreasing timestamps can indicate a multi-part timeline.
      ordered &= entries.isEmpty || timeMs > entries.last.timeMs;
      entries.add((timeMs: timeMs, title: entry[2]!));
    }
    yield* explicit;
    if (!ordered) return;
    for (var index = 0; index + 1 < entries.length; index++) {
      final entry = entries[index];
      if (_isAdLabel(entry.title)) {
        yield (
          startMs: entry.timeMs,
          endMs: entries[index + 1].timeMs,
          source: LocalAdEvidence.description,
          autoEligible: true,
        );
      }
    }
  }

  static Iterable<LocalAdCandidate> _fromSubtitles(
    Iterable<LocalAdSubtitle> subtitles,
  ) sync* {
    final ordered =
        subtitles
            .where((line) => line.startMs >= 0 && line.endMs > line.startMs)
            .toList()
          ..sort((a, b) => a.startMs.compareTo(b.startMs));
    int? startMs;
    var sawPitch = false;
    for (final line in ordered) {
      final content = _normalize(line.text);
      if (_sponsorship.hasMatch(content)) {
        if (startMs == null || line.startMs - startMs > _maxSegmentMs) {
          startMs = line.startMs;
          sawPitch = false;
        }
        sawPitch |= _pitch.hasMatch(content);
        continue;
      }
      if (startMs == null) continue;
      final elapsed = line.startMs - startMs;
      if (elapsed > _maxSegmentMs) {
        startMs = null;
        continue;
      }
      final explicitEnd = _explicitReturn.hasMatch(content);
      if (explicitEnd || _returnToContent.hasMatch(content)) {
        if (explicitEnd || sawPitch) {
          yield (
            startMs: startMs,
            endMs: line.startMs,
            source: LocalAdEvidence.subtitle,
            autoEligible: explicitEnd && sawPitch && elapsed <= 120 * _second,
          );
        }
        startMs = null;
      } else if (_pitch.hasMatch(content)) {
        sawPitch = true;
      }
    }
  }

  static Iterable<LocalAdCandidate> _fromDanmaku(
    Iterable<LocalAdDanmaku> danmaku,
    int durationMs,
  ) sync* {
    // Distinct roles must come from separate comments. Near-identical pointers
    // always supply one role, regardless of how often the text was repeated.
    final pointers = <({int startMs, int endMs, bool mentionsAd})>{};
    final reactions = <int>{};
    for (final comment in danmaku) {
      if (comment.timeMs < 0 ||
          comment.timeMs >= durationMs ||
          comment.text.length > _maxDanmakuTextLength) {
        continue;
      }
      final content = _normalize(comment.text);
      if (_adReaction.hasMatch(content)) {
        reactions.add(comment.timeMs ~/ _second);
        continue;
      }
      final match = _danmakuPointer.firstMatch(content);
      if (match == null) continue;
      final endMs = _parseClock(match[2]!);
      if (endMs == null || endMs > durationMs) continue;
      final length = endMs - comment.timeMs;
      if (length < 6 * _second || length > _maxSegmentMs) continue;
      final cue = match[1]!;
      pointers.add((
        startMs: comment.timeMs,
        endMs: endMs,
        mentionsAd: cue.contains('广告') || cue.contains('赞助'),
      ));
    }
    final generic = <(int, int)>{
      for (final pointer in pointers)
        if (!pointer.mentionsAd)
          (pointer.startMs ~/ _second, pointer.endMs ~/ _second),
    };
    for (final pointer in pointers) {
      final fromSecond = pointer.startMs ~/ _second;
      final toSecond = pointer.endMs ~/ _second;
      var supported = false;
      for (var nearby = fromSecond - 4; nearby <= fromSecond + 4; nearby++) {
        if (reactions.contains(nearby) ||
            (pointer.mentionsAd &&
                (generic.contains((nearby, toSecond - 1)) ||
                    generic.contains((nearby, toSecond)) ||
                    generic.contains((nearby, toSecond + 1))))) {
          supported = true;
          break;
        }
      }
      if (supported) {
        yield (
          startMs: pointer.startMs,
          endMs: pointer.endMs,
          source: LocalAdEvidence.danmaku,
          autoEligible: false,
        );
      }
    }
  }
}
