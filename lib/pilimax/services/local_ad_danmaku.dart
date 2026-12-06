part of 'local_ad_detector.dart';

enum _DanmakuPointerKind { bare, guide, ad, presses }

typedef _DanmakuPointer = ({
  int timeMs,
  int endMs,
  String text,
  _DanmakuPointerKind kind,
});

typedef _DanmakuArrival = ({int timeMs, int? endMs});

typedef _DanmakuSignals = ({
  List<_DanmakuPointer> pointers,
  List<int> startsMs,
  List<_DanmakuArrival> arrivals,
});

/// Interprets Bilibili viewers' timing cues independently of the player UI.
abstract final class LocalAdDanmakuDetector {
  static const _second = 1000;
  static const _minDurationMs = 10 * _second;
  static const _maxDurationMs = 300 * _second;
  static const _openingMs = 30 * _second;
  static const _introMs = 60 * _second;

  static final _spaces = RegExp(r'[\s\u3000]+');
  static final _decorations = RegExp(r'[★☆◆◇■□【】『』「」]');
  static final _fingerprintPunctuation = RegExp(r'[！!。~～]');
  static const _variants = {
    '時': '时',
    '鐘': '钟',
    '鍵': '键',
    '謝': '谢',
    '跳傘': '跳伞',
    '這': '这',
    '廣': '广',
    '贊': '赞',
    '讚': '赞',
    '過': '过',
    '傳': '传',
    '飯': '饭',
    '環節': '环节',
    '領': '领',
    '結束': '结束',
    '請勿': '请勿',
    '歡迎': '欢迎',
    '來': '来',
    '買': '买',
    '單': '单',
  };
  static final _variantsPattern = RegExp('${_variants.keys.join('|')}|[０-９]');
  static final _guide = RegExp(r'空降|跳伞|指路|跳过|跳转|跳[到至]|快进|传送|直达|正片|省流|工程|课代表');
  static final _ad = RegExp(r'广告|恰饭|赞助|商单|接广|广子|植入');
  static final _reaction = RegExp(
    r'广告(?:来了|开始|时间|环节)|(?:开始|又来|前方|准备|进入).{0,6}(?:广告|恰饭|商单)'
    r'|(?:这是|这段是|又是).{0,4}(?:广告|商单)|(?:恭喜|终于).{0,8}接广'
    r'|(?:恰饭|赞助|商单)(?:时间|环节|开始)|赞助商来了|^(?:广告|恰饭|接广|广子)[！!~～。]*$',
  );
  static final _arrival = RegExp(
    r'感谢.{0,8}(?:指路|空降|路标|课代表|工程|侠)|谢谢.{0,8}(?:指路|带路|空降|课代表|侠)'
    r'|空降成功|成功着陆|安全着陆|欢迎回来|已经跳过|回到正片|正片开始|广告(?:完了|结束)|恰饭结束',
  );
  static final _courtesy = RegExp(r'不用谢|无需道谢|不客气');
  static final _negation = RegExp(
    r'(?:不要|别|禁止|请勿|不该|不用|不必).{0,4}(?:跳|空降|快进|拖动)'
    r'|(?:没有|不是|没接|无|非).{0,4}(?:广告|恰饭|赞助|商单)',
  );
  static final _nonTime = RegExp(
    r'\d\s*(?:年|月|日|号|元|块|折|%|％|岁|度|倍|万|亿)|比分|[￥¥]',
  );
  static final _clock = RegExp(
    r'(?<![\d:])(?:(\d{1,2})\s*[:：]\s*)?(\d{1,3})\s*[:：∶;；]\s*([0-5]\d)(?![\d:：])',
  );
  static final _spoken = RegExp(
    r'([\d零〇一二两三四五六七八九十]{1,3})\s*分\s*钟?\s*([\d零〇一二两三四五六七八九十]{1,3})\s*(秒?)',
  );
  static final _decimal = RegExp(
    r'(?<![\d.])(\d{1,2})\s*[.．，·]\s*([0-5]\d)(?![\d.])',
  );
  static final _compact = RegExp(r'(?<!\d)(\d{1,2})([0-5]\d)(?!\d)');
  static final _right = RegExp(
    r'(?:方向键\s*右|向右|右(?:方向)?键|右|→)\s*(\d{1,2})\s*(?:下|次)',
  );
  static final _wait = RegExp(r'等\s*(\d{1,2})\s*秒');

  static final _commercialText = RegExp(
    r'领券|优惠券|优惠码|折扣码|下单|抢购|到手价|秒杀|百亿补贴|旗舰店|包邮|扫码.{0,8}(?:领取|购买)'
    r'|(?:本期|本视频|这期|本节目).{0,22}(?:赞助|冠名|商业合作)|sponsored by|(?:coupon|discount|promo) code',
    caseSensitive: false,
  );

  static bool isPotentialEvidence(String text) {
    if (text.isEmpty || text.length > 80) return false;
    final value = _normalizeText(text);
    return !_isDenied(value) &&
        (_reaction.hasMatch(value) ||
            _arrival.hasMatch(value) ||
            _readTime(value) != null ||
            _readPresses(value) != null);
  }

  static ({List<LocalAdCandidate> candidates, List<int> arrivalsMs}) analyze({
    required int durationMs,
    required Iterable<LocalAdDanmaku> danmaku,
    Iterable<LocalAdSubtitle> subtitles = const [],
  }) {
    final signals = _collect(danmaku);
    final arrivalTimes = [
      for (final arrival in signals.arrivals) arrival.timeMs,
    ];
    final pointers = [
      for (final item in signals.pointers)
        if (item.timeMs < durationMs &&
            item.endMs <= durationMs + 2 * _second &&
            item.endMs - item.timeMs >= _minDurationMs &&
            item.endMs - item.timeMs <= _maxDurationMs)
          item,
    ];
    if (pointers.isEmpty) return (candidates: [], arrivalsMs: arrivalTimes);

    final captionTimes = <int>[];
    final commercialTimes = <int>[];
    for (final subtitle in subtitles) {
      if (subtitle.endMs <= subtitle.startMs || subtitle.text.trim().isEmpty) {
        continue;
      }
      captionTimes.add(subtitle.startMs);
      final text = _normalizeText(subtitle.text);
      if (!_isDenied(text) && _commercialText.hasMatch(text)) {
        commercialTimes.add(subtitle.startMs);
      }
    }
    captionTimes.sort();
    commercialTimes.sort();

    final nominations = <({LocalAdCandidate candidate, int support})>[];
    for (final group in _groupByDestination(pointers)) {
      final destination = _preferredDestination(group).clamp(0, durationMs);
      final viewers = [
        for (final item in group)
          if (destination - item.timeMs >= _minDurationMs &&
              destination - item.timeMs <= _maxDurationMs)
            item,
      ]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
      if (viewers.isEmpty) continue;

      final pointerStart = _pointerStart(viewers);
      final reactionAt = _lowerBound(
        signals.startsMs,
        pointerStart - 6 * _second,
      );
      final reactionStart =
          reactionAt < signals.startsMs.length &&
              signals.startsMs[reactionAt] <= pointerStart + 4 * _second
          ? signals.startsMs[reactionAt]
          : null;
      final commercialAt = _lowerBound(
        commercialTimes,
        pointerStart - 5 * _second,
      );
      final commercialStart =
          commercialAt < commercialTimes.length &&
              commercialTimes[commercialAt] < pointerStart
          ? commercialTimes[commercialAt]
          : null;
      var start = reactionStart ?? commercialStart ?? pointerStart;
      if (destination - start < _minDurationMs) start = pointerStart;
      if (destination - start > _maxDurationMs) continue;

      final adReaction =
          _rangeCount(
            signals.startsMs,
            pointerStart - 6 * _second,
            (pointerStart + 60 * _second).clamp(0, destination),
          ) >
          0;
      final offers = _rangeCount(
        commercialTimes,
        start - 3 * _second,
        destination,
      );
      final hasCommercial = offers > 0;
      final hasAdLanguage = viewers.any(
        (item) => item.kind == _DanmakuPointerKind.ad,
      );
      final guided = viewers.any(
        (item) => item.kind != _DanmakuPointerKind.bare,
      );
      final distinct = viewers.map((item) => item.text).toSet().length;
      // Reactions and arrivals are separate messages. A comment saying
      // "跳过广告 3:00" must not also count as its own corroboration.
      final arrived = _confirmedArrival(
        signals.arrivals,
        arrivalTimes,
        destination,
      );
      final captionsCover = _rangeCount(captionTimes, start, destination) >= 2;
      if (pointerStart < _introMs && !adReaction && !hasCommercial) continue;
      if (pointerStart < _openingMs && destination - start > 120 * _second) {
        continue;
      }

      final otherCue = arrived || adReaction || hasCommercial;
      final hasUsefulPointer =
          guided && (!captionsCover || otherCue || hasAdLanguage);
      if (!hasUsefulPointer &&
          !(distinct >= 3 || (distinct >= 2 && otherCue))) {
        continue;
      }
      final support =
          distinct +
          (arrived ? 2 : 0) +
          (adReaction ? 2 : 0) +
          (hasCommercial ? 2 : 0);
      final automatic =
          pointerStart >= _openingMs &&
          guided &&
          (adReaction ||
              hasCommercial ||
              (hasAdLanguage && (arrived || distinct > 1))) &&
          (otherCue || distinct > 1);
      nominations.add((
        candidate: (
          startMs: start,
          endMs: destination,
          source: LocalAdEvidence.danmaku,
          autoEligible: automatic,
        ),
        support: support,
      ));
    }

    // Many competing destinations usually describe a contents index. Keep
    // their hints, but do not auto-seek on sparse one-off reports.
    return (
      candidates: [
        for (final entry in nominations)
          if (nominations.length > 3 && entry.support < 3)
            (
              startMs: entry.candidate.startMs,
              endMs: entry.candidate.endMs,
              source: LocalAdEvidence.danmaku,
              autoEligible: false,
            )
          else
            entry.candidate,
      ],
      arrivalsMs: arrivalTimes,
    );
  }

  static _DanmakuSignals _collect(Iterable<LocalAdDanmaku> events) {
    final pointers = <_DanmakuPointer>[];
    final starts = <int>{};
    final arrivals = <_DanmakuArrival>{};
    final seen = <(int, String)>{};
    for (final event in events) {
      if (event.timeMs < 0 || event.text.isEmpty || event.text.length > 80) {
        continue;
      }
      final text = _normalizeText(event.text);
      final fingerprint = text
          .replaceAll(_spaces, '')
          .replaceAll(_fingerprintPunctuation, '');
      if (_isDenied(text) ||
          !seen.add((event.timeMs ~/ _second, fingerprint))) {
        continue;
      }

      final at = event.timeMs;
      final timestamp = _readTime(text);
      if (_arrival.hasMatch(text) &&
          (timestamp == null || timestamp - at <= 5 * _second)) {
        arrivals.add((timeMs: at, endMs: timestamp));
        continue;
      }
      final presses = _readPresses(text);
      if (timestamp != null && timestamp > at) {
        pointers.add((
          timeMs: at,
          endMs: timestamp,
          text: fingerprint,
          kind: _ad.hasMatch(text)
              ? _DanmakuPointerKind.ad
              : _guide.hasMatch(text)
              ? _DanmakuPointerKind.guide
              : _DanmakuPointerKind.bare,
        ));
      } else if (presses != null) {
        final wait = int.tryParse(_wait.firstMatch(text)?[1] ?? '') ?? 0;
        pointers.add((
          timeMs: at,
          endMs: at + (presses * 5 + wait) * _second,
          text: fingerprint,
          kind: _DanmakuPointerKind.presses,
        ));
      } else if (_reaction.hasMatch(text)) {
        starts.add(at);
      }
    }
    return (
      pointers: pointers,
      startsMs: starts.toList()..sort(),
      arrivals: arrivals.toList()..sort((a, b) => a.timeMs.compareTo(b.timeMs)),
    );
  }

  static String _normalizeText(String text) => text
      .toLowerCase()
      .replaceAllMapped(_variantsPattern, (match) {
        final value = match[0]!;
        return _variants[value] ??
            String.fromCharCode(value.codeUnitAt(0) - 0xfee0);
      })
      .replaceAll(_decorations, ' ')
      .replaceAll(_spaces, ' ')
      .trim();

  static bool _isDenied(String text) =>
      _negation.hasMatch(text.replaceAll(_courtesy, ' '));

  static int? _readPresses(String text) {
    if (text.contains('左右') || text.contains('左键')) return null;
    final match = _right.firstMatch(text);
    return match == null ? null : int.parse(match[1]!);
  }

  static int? _readTime(String text) {
    final clock = _clock.firstMatch(text);
    if (clock != null) {
      final hours = int.tryParse(clock[1] ?? '') ?? 0;
      final minutes = int.parse(clock[2]!);
      if (clock[1] != null && minutes >= 60) return null;
      return (hours * 3600 + minutes * 60 + int.parse(clock[3]!)) * _second;
    }
    final spoken = _spoken.firstMatch(text);
    if (spoken != null && (spoken[1] != '十' || spoken[3] == '秒')) {
      final minutes = _readChineseNumber(spoken[1]!);
      final seconds = _readChineseNumber(spoken[2]!);
      if (minutes != null && seconds != null && seconds < 60) {
        return (minutes * 60 + seconds) * _second;
      }
    }
    if (_nonTime.hasMatch(text)) return null;
    final decimal = _decimal.firstMatch(text);
    final guided = _guide.hasMatch(text) || _arrival.hasMatch(text);
    if (decimal != null && (guided || decimal[0] == text)) {
      return (int.parse(decimal[1]!) * 60 + int.parse(decimal[2]!)) * _second;
    }
    if (!guided) return null;
    final compact = _compact.firstMatch(text);
    return compact == null
        ? null
        : (int.parse(compact[1]!) * 60 + int.parse(compact[2]!)) * _second;
  }

  static int? _readChineseNumber(String text) {
    const digits = {
      '零': 0,
      '〇': 0,
      '一': 1,
      '二': 2,
      '两': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
    };
    final decimal = int.tryParse(text);
    if (decimal != null) return decimal;
    if (!text.contains('十')) {
      return digits[text.startsWith('零') && text.length == 2 ? text[1] : text];
    }
    final parts = text.split('十');
    if (parts.length != 2) return null;
    final tens = parts.first.isEmpty ? 1 : digits[parts.first];
    final ones = parts.last.isEmpty ? 0 : digits[parts.last];
    return tens == null || ones == null ? null : tens * 10 + ones;
  }

  static List<List<_DanmakuPointer>> _groupByDestination(
    List<_DanmakuPointer> pointers,
  ) {
    final exact =
        pointers
            .where((item) => item.kind != _DanmakuPointerKind.presses)
            .toList()
          ..sort((a, b) => a.endMs.compareTo(b.endMs));
    final approximate =
        pointers
            .where((item) => item.kind == _DanmakuPointerKind.presses)
            .toList()
          ..sort((a, b) => a.endMs.compareTo(b.endMs));
    final groups = _groups(exact, 3 * _second);
    final starts = [for (final group in groups) group.first.endMs];
    final postingTimes = [
      for (final group in groups)
        group.map((item) => item.timeMs).toList()..sort(),
    ];
    final unmatched = <_DanmakuPointer>[];
    for (final estimate in approximate) {
      int? nearest;
      var distance = 20 * _second + 1;
      for (
        var index = _lowerBound(starts, estimate.endMs - 20 * _second);
        index < starts.length && starts[index] <= estimate.endMs + 20 * _second;
        index++
      ) {
        final difference = (starts[index] - estimate.endMs).abs();
        if (difference < distance &&
            _rangeCount(
                  postingTimes[index],
                  estimate.timeMs - 60 * _second,
                  estimate.timeMs + 60 * _second,
                ) >
                0) {
          nearest = index;
          distance = difference;
        }
      }
      if (nearest != null) {
        groups[nearest].add(estimate);
      } else {
        unmatched.add(estimate);
      }
    }
    return [...groups, ..._groups(unmatched, 10 * _second)];
  }

  static List<List<_DanmakuPointer>> _groups(
    List<_DanmakuPointer> items,
    int tolerance,
  ) {
    final groups = <List<_DanmakuPointer>>[];
    for (final item in items) {
      if (groups.isEmpty || item.endMs - groups.last.first.endMs > tolerance) {
        groups.add([item]);
      } else {
        groups.last.add(item);
      }
    }
    return groups;
  }

  static int _preferredDestination(List<_DanmakuPointer> group) {
    final votes = <int, int>{};
    final voters = <(int, String)>{};
    final exact = group.first.kind != _DanmakuPointerKind.presses;
    for (final item in group) {
      if (exact && item.kind == _DanmakuPointerKind.presses) continue;
      final second = (item.endMs / _second).round();
      if (!voters.add((second, item.text))) continue;
      votes.update(
        second,
        (count) => count + (item.kind == _DanmakuPointerKind.bare ? 1 : 2),
        ifAbsent: () => item.kind == _DanmakuPointerKind.bare ? 1 : 2,
      );
    }
    final winner = votes.entries.reduce((a, b) {
      if (a.value == b.value) return a.key < b.key ? a : b;
      return a.value > b.value ? a : b;
    });
    return winner.key * _second;
  }

  static int _pointerStart(List<_DanmakuPointer> viewers) {
    if (viewers.length == 1) return viewers.first.timeMs;
    if (viewers.length == 2 &&
        viewers.last.timeMs - viewers.first.timeMs > 12 * _second) {
      return viewers.last.timeMs;
    }
    var bestStart = viewers.first.timeMs;
    var largest = 0;
    var end = 0;
    final window = (viewers.length >= 6 ? 6 : 4) * _second;
    for (var start = 0; start < viewers.length; start++) {
      final time = viewers[start].timeMs;
      while (end < viewers.length && viewers[end].timeMs - time <= window) {
        end++;
      }
      if (end - start > largest) {
        largest = end - start;
        bestStart = time;
      }
    }
    if (largest == 1) {
      for (final viewer in viewers) {
        if (viewer.kind != _DanmakuPointerKind.bare) return viewer.timeMs;
      }
    }
    return bestStart;
  }

  static bool _confirmedArrival(
    List<_DanmakuArrival> arrivals,
    List<int> times,
    int endMs,
  ) {
    for (
      var index = _lowerBound(times, endMs - 5 * _second);
      index < arrivals.length && times[index] <= endMs + 40 * _second;
      index++
    ) {
      final arrival = arrivals[index];
      if (arrival.endMs case final named?) {
        if ((named - endMs).abs() <= 4 * _second) return true;
      } else if (arrival.timeMs >= endMs - 2 * _second &&
          arrival.timeMs <= endMs + 10 * _second) {
        return true;
      }
    }
    return false;
  }

  static int _rangeCount(List<int> values, int startMs, int endMs) =>
      _lowerBound(values, endMs + 1) - _lowerBound(values, startMs);

  static int _lowerBound(List<int> values, int target) {
    var lower = 0;
    var upper = values.length;
    while (lower < upper) {
      final middle = (lower + upper) >> 1;
      if (values[middle] < target) {
        lower = middle + 1;
      } else {
        upper = middle;
      }
    }
    return lower;
  }
}
