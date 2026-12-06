part of 'controller.dart';

extension _VideoLocalAdDetection on VideoDetailController {
  Future<void> _detectLocalAds({
    required PlayInfoData? info,
    required int? durationMs,
    required bool Function() isCurrent,
    required void Function(List<LocalAdCandidate>, int) onCandidates,
    Future<List<Subtitle>?>? fallbackSubtitles,
  }) async {
    bool canApply() => Pref.enableLocalAdDetection && isCurrent();
    if (!canApply() ||
        isFileSource ||
        !isUgc ||
        (_actualVideoType ?? videoType) != VideoType.ugc ||
        bvid.isEmpty ||
        cid.value <= 0 ||
        graphVersion != null ||
        (info?.interaction?.graphVersion ?? 0) > 0 ||
        (info?.interaction?.historyNode?.nodeId ?? 0) > 0) {
      return;
    }

    final requestBvid = bvid;
    final requestCid = cid.value;
    final intro = Get.isRegistered<UgcIntroController>(tag: heroTag)
        ? Get.find<UgcIntroController>(tag: heroTag).videoDetail
        : null;
    VideoDetailData? currentIntro() {
      final detail = intro?.value;
      return detail?.bvid == requestBvid ? detail : null;
    }

    bool isInteractive() =>
        graphVersion != null || currentIntro()?.rights?.isSteinGate == 1;

    if (isInteractive()) return;
    final length = durationMs != null && durationMs > 0
        ? durationMs
        : plPlayerController.durationInMilliseconds;
    if (length <= 0) return;

    final chapters = <LocalAdChapter>[
      for (final chapter in info?.viewPoints ?? [])
        if ((chapter.type, chapter.from, chapter.to, chapter.content) case (
          2,
          final int start,
          final int end,
          final String title,
        ))
          (startMs: start * 1000, endMs: end * 1000, title: title),
    ];
    var detectedSubtitles = const <LocalAdSubtitle>[];
    var detectedDanmaku = const <LocalAdDanmaku>[];
    var published = const <LocalAdCandidate>[];

    void publish() {
      if (!canApply()) return;
      final detail = currentIntro();
      if (info == null && detail == null) return;

      // 简介是 BV 级数据，只有明确的单 P 视频才能安全使用其中的时间轴。
      final pages = detail?.pages;
      final hasMatchingSinglePart =
          pages != null && pages.length == 1 && pages.single.cid == requestCid;
      final description = hasMatchingSinglePart ? detail?.desc ?? '' : '';

      final candidates = isInteractive()
          ? const <LocalAdCandidate>[]
          : LocalAdDetector.detect(
              durationMs: length,
              description: description,
              chapters: chapters,
              subtitles: detectedSubtitles,
              danmaku: detectedDanmaku,
            );
      if (const ListEquality<LocalAdCandidate>().equals(
        candidates,
        published,
      )) {
        return;
      }
      published = candidates;
      onCandidates(candidates, length);
    }

    Future<void> collectDescription() async {
      if (intro == null || currentIntro() != null) return;
      await intro.stream
          .where((detail) => detail.bvid == requestBvid)
          .take(1)
          .timeout(
            const Duration(seconds: 6),
            onTimeout: (sink) => sink.close(),
          )
          .drain<void>();
      publish();
    }

    Future<void> collectSubtitles() async {
      try {
        var tracks = info?.subtitle?.subtitles;
        if ((tracks == null || tracks.isEmpty) && fallbackSubtitles != null) {
          tracks = await fallbackSubtitles;
        }
        if (!canApply() || isInteractive()) return;
        final url = _localAdSubtitleUrl(tracks ?? []);
        if (url == null) return;
        final cancelToken = CancelToken();
        final body =
            await VideoHttp.fetchSubtitleBody(
              url,
              cancelToken: cancelToken,
            ).timeout(
              const Duration(seconds: 6),
              onTimeout: () {
                cancelToken.cancel();
                return null;
              },
            );
        if (body == null || !canApply()) return;
        detectedSubtitles = body
            .map((row) => _localAdSubtitleLine(row, length))
            .nonNulls
            .toList();
        publish();
      } catch (_) {
        // 字幕不可用时仍使用其他线索。
      }
    }

    Future<void> collectDanmaku() async {
      // 长视频只复用已有请求，避免为识别单独下载大量分段。
      final active = _dmElemsCid == requestCid ? _dmElemsFuture : null;
      if (active == null && length > const Duration(hours: 1).inMilliseconds) {
        return;
      }
      try {
        final elems = await (active ?? _fetchAllDanmaku());
        if (elems == null || !canApply() || isInteractive()) return;
        final seen = <(int, String)>{};
        final relevant = <LocalAdDanmaku>[];
        for (var index = 0; index < elems.length; index++) {
          if (index > 0 && index % 2048 == 0) {
            await Future<void>.delayed(Duration.zero);
            if (!canApply() || isInteractive()) return;
          }
          final elem = elems[index];
          if (elem.progress >= 0 &&
              elem.progress < length &&
              LocalAdDetector.isPotentialDanmakuEvidence(elem.content)) {
            final text = elem.content.trim();
            if (seen.add((elem.progress ~/ 1000, text))) {
              relevant.add((timeMs: elem.progress, text: text));
            }
          }
        }
        detectedDanmaku = relevant;
        publish();
      } catch (_) {
        // 弹幕不可用时仍使用其他线索。
      }
    }

    publish();
    await Future.wait([
      collectDescription(),
      collectSubtitles(),
      collectDanmaku(),
    ]);
  }
}

String? _localAdSubtitleUrl(List<Subtitle> tracks) {
  String? selected;
  var bestPriority = 4;
  for (final track in tracks) {
    final rawLanguage = track.lan.toLowerCase();
    final language = rawLanguage.replaceFirst('ai-', '');
    final isAi = track.isAi || rawLanguage.startsWith('ai-');
    final priority = switch (language.split('-').first) {
      'zh' => isAi ? 1 : 0,
      'en' => isAi ? 3 : 2,
      _ => 4,
    };
    if (priority >= bestPriority) continue;

    for (final rawUrl in [track.subtitleUrl, track.subtitleUrlV2].nonNulls) {
      final url = Uri.tryParse(rawUrl);
      if (url == null ||
          !url.hasAuthority ||
          !const ['', 'http', 'https'].contains(url.scheme) ||
          url.hasPort ||
          url.userInfo.isNotEmpty) {
        continue;
      }
      if (!const [
        'hdslb.com',
        'bilibili.com',
        'bilivideo.com',
      ].any((domain) => url.host == domain || url.host.endsWith('.$domain'))) {
        continue;
      }
      selected = url.replace(scheme: '').toString();
      bestPriority = priority;
      break;
    }
  }
  return selected;
}

LocalAdSubtitle? _localAdSubtitleLine(Object? row, int durationMs) {
  if (row
      case {
        'from': final num from,
        'to': final num to,
        'content': final String text,
      }
      when from.isFinite &&
          to.isFinite &&
          from >= 0 &&
          to > from &&
          to <= durationMs / 1000 &&
          text.trim().isNotEmpty) {
    return (
      startMs: (from * 1000).round(),
      endMs: (to * 1000).round(),
      text: text,
    );
  }
  return null;
}
