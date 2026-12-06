part 'local_ad_danmaku.dart';
part 'local_ad_subtitle_detection.dart';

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
  LocalAdCandidate get manualOnly => autoEligible
      ? (startMs: startMs, endMs: endMs, source: source, autoEligible: false)
      : this;

  bool canAutoSkipAt(int positionMs) =>
      autoEligible &&
      positionMs >= startMs &&
      positionMs < endMs &&
      positionMs - startMs <= 1500;
}

/// Finds possible ad intervals from the data for a single video part.
abstract final class LocalAdDetector {
  static const _second = 1000;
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
  static bool isPotentialDanmakuEvidence(String text) =>
      LocalAdDanmakuDetector.isPotentialEvidence(text);

  static List<LocalAdCandidate> detect({
    required int durationMs,
    String title = '',
    String description = '',
    Iterable<LocalAdChapter> chapters = const [],
    Iterable<LocalAdSubtitle> subtitles = const [],
    Iterable<LocalAdDanmaku> danmaku = const [],
  }) {
    if (durationMs <= 0) return const [];
    final danmakuAnalysis = LocalAdDanmakuDetector.analyze(
      durationMs: durationMs,
      danmaku: danmaku,
      subtitles: subtitles,
    );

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
          ..._detectSubtitleAds(
            subtitles: subtitles,
            chapters: chapters,
            danmakuBoundaries: danmakuAnalysis.candidates,
            arrivalMs: danmakuAnalysis.arrivalsMs,
            durationMs: durationMs,
            title: title,
          ),
          ...danmakuAnalysis.candidates,
        ]..removeWhere((candidate) {
          final length = candidate.endMs - candidate.startMs;
          final inferred =
              candidate.source.index >= LocalAdEvidence.subtitle.index;
          return candidate.startMs < 0 ||
              candidate.endMs > durationMs ||
              length < (inferred ? 6 : 3) * _second ||
              length > (inferred ? 300 : 240) * _second ||
              length * 3 > durationMs * 2;
        });
    return reconcile(candidates);
  }

  static List<LocalAdCandidate> reconcile(
    Iterable<LocalAdCandidate> candidates,
  ) {
    int rank(LocalAdCandidate item) => switch (item.source) {
      .chapter => 0,
      .description => 1,
      .subtitle => item.autoEligible ? 2 : 5,
      .danmaku => item.autoEligible ? 3 : 4,
    };
    final sorted = candidates.toList()
      ..sort((a, b) {
        final priority = rank(a).compareTo(rank(b));
        if (priority != 0) return priority;
        final start = a.startMs.compareTo(b.startMs);
        return start != 0 ? start : a.endMs.compareTo(b.endMs);
      });
    final result = <LocalAdCandidate>[];
    for (final candidate in sorted) {
      var overlaps = false;
      for (var index = 0; index < result.length; index++) {
        final existing = result[index];
        if (!_overlaps(existing, candidate)) continue;
        overlaps = true;
        if (existing.autoEligible &&
            candidate.autoEligible &&
            existing.source == .subtitle &&
            candidate.source == .danmaku &&
            (existing.endMs - candidate.endMs).abs() > 5 * _second) {
          result[index] = existing.manualOnly;
        }
      }
      if (!overlaps) result.add(candidate);
    }
    return result..sort((a, b) => a.startMs.compareTo(b.startMs));
  }

  static List<LocalAdCandidate> mergeRefresh({
    required int durationMs,
    required List<LocalAdCandidate> fresh,
    required Iterable<LocalAdCandidate> previous,
    required Set<LocalAdEvidence> unavailable,
  }) => reconcile([
    ...fresh,
    for (final item in previous)
      if (unavailable.contains(item.source) &&
          item.endMs <= durationMs &&
          !fresh.any((candidate) => _overlaps(candidate, item)))
        item.manualOnly,
  ]);

  static bool _overlaps(LocalAdCandidate first, LocalAdCandidate second) =>
      first.startMs < second.endMs && second.startMs < first.endMs;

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
}
