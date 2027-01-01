part of 'controller.dart';

extension _VideoLocalAdDetection on VideoDetailController {
  Future<void> _refreshLocalAdSegments() {
    if (isClosed || !isCurrentPlayerSource) return Future.value();
    final identity = _currentPlaybackIdentity();
    return _scanLocalAds(
      loadInfo: () async {
        final result = await VideoHttp.playInfo(
          bvid: identity.bvid,
          cid: identity.cid,
        );
        return switch (result) {
          Success(:final response) => response,
          _ => null,
        };
      },
      durationMs: data.timeLength,
      loadAlternateSubtitles: () => _loadDmSubtitleTracks(
        identity.aid,
        identity.cid,
        () => !isClosed && identity == _currentPlaybackIdentity(),
        showFailure: false,
      ),
      forceRefresh: true,
    );
  }

  Future<void> _scanLocalAds({
    required Future<PlayInfoData?> Function() loadInfo,
    required int? durationMs,
    required Future<List<Subtitle>?> Function() loadAlternateSubtitles,
    bool forceRefresh = false,
  }) async {
    if (isClosed ||
        !Pref.enableLocalAdDetection ||
        !supportsLocalAdDetection ||
        !isCurrentPlayerSource ||
        localAdIsLoading.value) {
      return;
    }
    final identity = _currentPlaybackIdentity();
    final revision = localAdSourceRevision.value;
    bool sameVideo() =>
        !isClosed &&
        revision == localAdSourceRevision.value &&
        identity == _currentPlaybackIdentity();
    bool isCurrent() => sameVideo() && isCurrentPlayerSource;

    localAdIsLoading.value = true;
    localAdRefreshFailed.value = false;
    try {
      final info = await loadInfo();
      if (!isCurrent()) return;
      await _detectLocalAds(
        info: info,
        durationMs: durationMs,
        isCurrent: isCurrent,
        loadAlternateSubtitles: loadAlternateSubtitles,
        forceRefresh: forceRefresh,
      );
    } catch (error, stackTrace) {
      if (isCurrent()) {
        if (forceRefresh) localAdRefreshFailed.value = true;
        Utils.reportError(error, stackTrace, 'localAdDetection');
      }
    } finally {
      if (sameVideo()) localAdIsLoading.value = false;
    }
  }

  Future<void> _detectLocalAds({
    required PlayInfoData? info,
    required int? durationMs,
    required bool Function() isCurrent,
    required Future<List<Subtitle>?> Function() loadAlternateSubtitles,
    required bool forceRefresh,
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
    VideoDetailData? refreshedIntro;
    VideoDetailData? currentIntro() {
      if (refreshedIntro != null) return refreshedIntro;
      final detail = intro?.value;
      return detail?.bvid == requestBvid ? detail : null;
    }

    bool isInteractive() =>
        graphVersion != null || currentIntro()?.rights?.isSteinGate == 1;

    if (isInteractive()) return;
    final length = durationMs != null && durationMs > 0
        ? durationMs
        : plPlayerController.durationInMilliseconds;
    if (length <= 0) {
      if (forceRefresh) localAdRefreshFailed.value = true;
      return;
    }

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
    var analysisRevision = 0;
    _LocalAdInput? analyzedInput;
    var analyzedCandidates = const <LocalAdCandidate>[];
    final refreshedEvidence = <LocalAdEvidence>{if (info != null) .chapter};

    Future<void> publish({bool complete = false}) async {
      if (!canApply() || (forceRefresh && !complete)) return;
      final analysis = ++analysisRevision;
      final detail = currentIntro();
      if (info == null && detail == null && !forceRefresh) return;

      // 简介是 BV 级数据，只有明确的单 P 视频才能安全使用其中的时间轴。
      final pages = detail?.pages;
      final hasMatchingSinglePart =
          pages != null && pages.length == 1 && pages.single.cid == requestCid;
      final description = hasMatchingSinglePart ? detail?.desc ?? '' : '';

      if (isInteractive()) {
        clearLocalAdCandidates();
        return;
      }
      final input = (
        durationMs: length,
        title: detail?.title ?? '',
        description: description,
        chapters: chapters,
        subtitles: detectedSubtitles,
        danmaku: detectedDanmaku,
      );
      // 各来源完成后替换整份列表。收尾时复用原始候选，再独立决定自动跳过资格。
      if (input != analyzedInput) {
        final result = input.danmaku.length + input.subtitles.length > 2000
            ? await compute(_analyzeLocalAds, input)
            : _analyzeLocalAds(input);
        if (!canApply() || analysis != analysisRevision) return;
        analyzedInput = input;
        analyzedCandidates = result;
      }
      var candidates = analyzedCandidates;
      if (isInteractive()) {
        clearLocalAdCandidates();
        return;
      }
      if (forceRefresh) {
        final missing = LocalAdEvidence.values.toSet().difference(
          refreshedEvidence,
        );
        localAdRefreshFailed.value = missing.isNotEmpty;
        candidates = LocalAdDetector.mergeRefresh(
          durationMs: length,
          fresh: candidates,
          previous: localAdSegments.map((item) => item.candidate),
          unavailable: missing,
        );
      }
      if (!complete) {
        candidates = [
          for (final item in candidates)
            if (item.source == .subtitle || item.source == .danmaku)
              item.manualOnly
            else
              item,
        ];
      }
      if (!forceRefresh &&
          const ListEquality<LocalAdCandidate>().equals(
            candidates,
            published,
          )) {
        return;
      }
      published = candidates;
      updateLocalAdCandidates(candidates, length);
    }

    Future<void> collectDescription() async {
      if (forceRefresh) {
        try {
          final result = await VideoHttp.videoIntro(bvid: requestBvid);
          if (!canApply()) return;
          if (result case Success(:final response)
              when response.bvid == requestBvid) {
            refreshedIntro = response;
            refreshedEvidence.add(.description);
          }
        } catch (_) {
          // Other inputs can still be refreshed independently.
        }
        return;
      }
      if (intro == null || currentIntro() != null) return;
      await intro.stream
          .where((detail) => detail.bvid == requestBvid)
          .take(1)
          .timeout(
            const Duration(seconds: 6),
            onTimeout: (sink) => sink.close(),
          )
          .drain<void>();
      await publish();
    }

    Future<void> collectSubtitles() async {
      try {
        var tracks = info?.subtitle?.subtitles;
        if (tracks?.isNotEmpty != true) {
          if (!canApply() || isInteractive()) return;
          tracks = await loadAlternateSubtitles();
        }
        final urls = _localAdSubtitleUrls(tracks ?? []).take(2).toList();
        if (urls.isEmpty && tracks?.isEmpty == true) {
          refreshedEvidence.add(.subtitle);
        }
        const budget = Duration(seconds: 6);
        final elapsed = Stopwatch()..start();
        for (final (index, url) in urls.indexed) {
          if (!canApply() || isInteractive()) return;
          final timeout = index == 0 && urls.length > 1
              ? budget ~/ 2
              : budget - elapsed.elapsed;
          if (timeout <= Duration.zero) return;
          final cancelToken = CancelToken();
          List? body;
          try {
            body =
                await VideoHttp.fetchSubtitleBody(
                  url,
                  cancelToken: cancelToken,
                ).timeout(
                  timeout,
                  onTimeout: () {
                    cancelToken.cancel();
                    throw TimeoutException(
                      'Subtitle request timed out',
                      timeout,
                    );
                  },
                );
          } catch (_) {
            // 优先轨不可读时尝试备用字幕轨。
            continue;
          }
          if (!canApply() || isInteractive()) return;
          if (body == null) continue;
          final lines = body
              .map((row) => _localAdSubtitleLine(row, length))
              .nonNulls
              .toList();
          if (lines.isEmpty) continue;
          refreshedEvidence.add(.subtitle);
          detectedSubtitles = lines;
          await publish();
          return;
        }
      } catch (_) {
        // 字幕不可用时仍使用其他线索。
      }
    }

    Future<void> collectDanmaku() async {
      // 长视频只复用已有请求，避免为识别单独下载大量分段。
      final active = _dmElemsCid == requestCid ? _dmElemsFuture : null;
      if (!forceRefresh &&
          active == null &&
          length > const Duration(hours: 1).inMilliseconds) {
        return;
      }
      try {
        final elems = await (forceRefresh
            ? DanmakuDensityTrend.fetchAll(
                cid: requestCid,
                durationMs: length,
                shouldCancel: () => !canApply() || isInteractive(),
                requireComplete: true,
              )
            : active ?? _fetchAllDanmaku());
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
        refreshedEvidence.add(.danmaku);
        await publish();
      } catch (_) {
        // 弹幕不可用时仍使用其他线索。
      }
    }

    await publish();
    await Future.wait([
      collectDescription(),
      collectSubtitles(),
      collectDanmaku(),
    ]);
    await publish(complete: true);
  }
}

typedef _LocalAdInput = ({
  int durationMs,
  String title,
  String description,
  List<LocalAdChapter> chapters,
  List<LocalAdSubtitle> subtitles,
  List<LocalAdDanmaku> danmaku,
});

List<LocalAdCandidate> _analyzeLocalAds(_LocalAdInput input) =>
    LocalAdDetector.detect(
      durationMs: input.durationMs,
      title: input.title,
      description: input.description,
      chapters: input.chapters,
      subtitles: input.subtitles,
      danmaku: input.danmaku,
    );

Iterable<String> _localAdSubtitleUrls(List<Subtitle> tracks) {
  final byPriority = List.generate(4, (_) => <String>[]);
  for (final track in tracks) {
    final rawLanguage = track.lan.toLowerCase();
    final language = rawLanguage.replaceFirst('ai-', '');
    final isAi = track.isAi || rawLanguage.startsWith('ai-');
    final priority = switch (language.split('-').first) {
      'zh' => isAi ? 1 : 0,
      'en' => isAi ? 3 : 2,
      _ => 4,
    };
    if (priority >= byPriority.length) continue;

    for (final remoteUrl in track.remoteUrls) {
      final url = Uri.parse(remoteUrl);
      if (url.hasPort) continue;
      if (!const [
        'hdslb.com',
        'bilibili.com',
        'bilivideo.com',
      ].any((domain) => url.host == domain || url.host.endsWith('.$domain'))) {
        continue;
      }
      byPriority[priority].add(remoteUrl);
    }
  }
  return byPriority.expand((urls) => urls).toSet();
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
