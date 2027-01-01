import 'dart:math';

import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/pilimax/models/common/rcmd_mode.dart';
import 'package:PiliMax/models/model_rec_video_item.dart';
import 'package:PiliMax/pages/common/common_list_controller.dart';
import 'package:PiliMax/pages/rcmd/batch_buffer.dart';
import 'package:PiliMax/pages/rcmd/source_loader.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/services/logger.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/extension/scroll_controller_ext.dart';
import 'package:collection/collection.dart';

typedef RecommendationRequest =
    Future<LoadingState<List<BaseRcmdVideoItemModel>>> Function(
      bool app,
      int index,
    );

class RcmdController
    extends
        CommonListController<
          List<BaseRcmdVideoItemModel>,
          BaseRcmdVideoItemModel
        > {
  RcmdController({this.request, this.pcRequest, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _mergedSources = RecommendationSourceLoader(clock: clock);

  final RecommendationRequest? request;
  final Future<LoadingState<List<BaseRcmdVideoItemModel>>> Function(
    int index,
    int pageSize,
  )?
  pcRequest;
  int _pcPage = 0;
  final _pcSeen = <String>{};
  bool _refreshingFromButton = false;

  Future<void> toTopAndRefresh() async {
    if (isClosed || _refreshingFromButton) return;
    _refreshingFromButton = true;
    try {
      scrollController.jumpToTop();
      await showRefresh();
    } finally {
      _refreshingFromButton = false;
    }
  }

  static String? _identity(BaseRcmdVideoItemModel item) =>
      item.aid != null ? 'av${item.aid}' : item.bvid;

  final DateTime Function() _clock;
  DateTime? _responseFetchedAt;
  late bool enableSaveLastData = Pref.enableSaveLastData;
  RcmdMode get rcmdMode => Pref.rcmdMode;
  bool get appRcmd => rcmdMode == RcmdMode.app;

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;
  int _webPage = 0;
  int _appPage = 0;
  final RecommendationSourceLoader<BaseRcmdVideoItemModel> _mergedSources;
  int? _mergedRound;
  final _mergedSeen = <String>{};
  final _batches =
      RecommendationBatchBuffer<BaseRcmdVideoItemModel, List<Object?>>(
        sameContext: const DeepCollectionEquality().equals,
      );
  Future<void>? _loadingFuture;
  bool _replaceOnNextBatch = false;
  double _lastScrollOffset = 0;

  @override
  bool get isEnd => false;

  @override
  void onInit() {
    super.onInit();
    scrollController.addListener(_loadMoreOnScroll);
    page = 0;
    queryData();
  }

  void _loadMoreOnScroll() {
    if (scrollController.positions.length != 1) return;
    final position = scrollController.position;
    final movingDown = position.pixels > _lastScrollOffset;
    _lastScrollOffset = position.pixels;
    if (Pref.rcmdLoadLimit > 0 &&
        !isLoading &&
        movingDown &&
        position.extentBefore > 0 &&
        position.extentAfter < 200) {
      onLoadMore();
    }
  }

  Future<LoadingState<List<BaseRcmdVideoItemModel>>> _fetch(
    bool app,
    int index,
  ) async {
    final watch = Stopwatch()..start();
    try {
      final result = request != null
          ? await request!(app, index)
          : await (app
                ? VideoHttp.rcmdVideoListApp(freshIdx: index)
                : VideoHttp.rcmdVideoList(freshIdx: index, ps: 20));
      final outcome = switch (result) {
        Success(:final response) => 'success (${response.length} items)',
        Error() => 'error',
        _ => 'loading',
      };
      logger.d(
        'Home recommendation ${app ? "App" : "Web"}: '
        '${watch.elapsedMilliseconds}ms, $outcome',
      );
      return result;
    } catch (error) {
      logger.d(
        'Home recommendation ${app ? "App" : "Web"}: '
        '${watch.elapsedMilliseconds}ms, transport error',
      );
      return Error(error.toString());
    }
  }

  @override
  Future<LoadingState<List<BaseRcmdVideoItemModel>>> customGetData() async {
    final epoch = _batches.epoch;
    final mode = rcmdMode;
    final Map<RecommendationSource, LoadingState<List<BaseRcmdVideoItemModel>>>
    results;
    DateTime? fetchedAt;
    if (mode == RcmdMode.desktop) {
      const size = 30;
      final index = _pcPage;
      try {
        final response =
            await (pcRequest?.call(index, size) ??
                VideoHttp.rcmdVideoList(
                  freshIdx: index,
                  ps: size,
                  desktop: true,
                ));
        if (isClosed || !_batches.isCurrent(epoch)) return const Success([]);
        if (response case Success(:final response)) {
          _pcPage++;
          _responseFetchedAt = _clock();
          return Success(
            response.where((item) {
              final key = _identity(item);
              return key == null || _pcSeen.add(key);
            }).toList(),
          );
        }
        return response;
      } catch (error) {
        return Error(error.toString());
      }
    }
    if (mode == RcmdMode.merged) {
      Future<RecommendationSourceBatch<BaseRcmdVideoItemModel>> loadSources() =>
          _mergedSources.load(
            (source) => switch (source) {
              .app => _fetch(true, _appPage),
              .web => _fetch(false, _webPage),
            },
          );
      var batch = await loadSources();
      if (isClosed || !_batches.isCurrent(epoch)) return const Success([]);
      // A failed late source must not leave a successful feed's next-batch
      // action empty. Try one new round, without retrying an all-failed round
      // indefinitely or replacing cards already on screen.
      if (_mergedRound == batch.round &&
          batch.responses.isNotEmpty &&
          batch.responses.values.every((state) => state is Error)) {
        batch = await loadSources();
        if (isClosed || !_batches.isCurrent(epoch)) return const Success([]);
      }
      if (_mergedRound != batch.round) {
        _mergedRound = batch.round;
        _mergedSeen.clear();
      }
      results = batch.responses;
      fetchedAt = batch.fetchedAt;
    } else {
      final app = mode == RcmdMode.app;
      results = {
        app ? RecommendationSource.app : RecommendationSource.web: await _fetch(
          app,
          app ? _appPage : _webPage,
        ),
      };
    }
    if (isClosed || !_batches.isCurrent(epoch)) return const Success([]);
    _responseFetchedAt = fetchedAt ?? _clock();
    final lists = <List<BaseRcmdVideoItemModel>>[];
    Error? error;
    for (final entry in results.entries) {
      final app = entry.key == RecommendationSource.app;
      switch (entry.value) {
        case Success(:final response):
          lists.add(response);
          if (app) {
            _appPage++;
          } else {
            _webPage++;
          }
        case Error failure:
          error = failure;
          logger.w('${app ? "App" : "Web"}端推荐获取失败: $failure');
        default:
      }
    }
    if (lists.isEmpty) return error ?? const Error('推荐获取失败');
    if (mode != RcmdMode.merged) return Success(lists.single);

    // Interleave sources that are ready together. A late source appends through
    // the normal batch buffer, retaining order and deduplication for the round.
    final merged = <BaseRcmdVideoItemModel>[];
    final longest = lists.fold<int>(
      0,
      (length, list) => max(length, list.length),
    );
    for (var index = 0; index < longest; index++) {
      for (final list in lists) {
        if (index >= list.length) continue;
        final item = list[index];
        final key = _identity(item);
        if (key == null || _mergedSeen.add(key)) merged.add(item);
      }
    }
    return Success(merged);
  }

  List<Object?> _readBatchContext() => [
    Accounts.get(.recommend),
    rcmdMode,
    Pref.banWordForRecommend,
    Pref.banWordForRecommendUpName,
    Pref.banWordForZone,
    Pref.minDurationForRcmd,
    Pref.minPlayForRcmd,
    Pref.minLikeRatioForRecommend,
    Pref.exemptFilterForFollowed,
    Pref.removeBlockedRcmd,
    Set<int>.of(Pref.blackMids),
    Pref.whitelistMids.keys.toSet(),
    Pref.recommendBlockedMids.keys.toSet(),
  ];

  bool _syncBatchContext() {
    final hadContext = _batches.hasContext;
    if (!_batches.updateContext(_readBatchContext())) return false;
    _mergedSources.invalidate();
    _mergedRound = null;
    _mergedSeen.clear();
    _pcSeen.clear();
    _pcPage = _webPage = _appPage = page = 0;
    _loadingFuture = null;
    isLoading = false;
    // Never preserve content fetched under another account or filter policy.
    if (hadContext) _replaceOnNextBatch = true;
    return true;
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (isClosed) return Future.value();
    _syncBatchContext();
    final loading = _loadingFuture;
    if (loading != null) {
      if (!isRefresh) return loading;
      // An explicit refresh owns a new epoch. Release a pending slow source
      // immediately and prevent its completion/finally from touching the retry.
      _batches.invalidate();
      _mergedSources.invalidate();
      _mergedRound = null;
      _mergedSeen.clear();
      _loadingFuture = null;
      isLoading = false;
    }
    return _loadingFuture = _loadBatch(isRefresh);
  }

  Future<void> _loadBatch(bool isRefresh) async {
    final epoch = _batches.epoch;
    isRefresh |=
        _replaceOnNextBatch ||
        loadingState.value is! Success<List<BaseRcmdVideoItemModel>?>;
    isLoading = true;
    try {
      _batches.discardExpired(_clock());
      final usePending = _batches.hasPending;
      if (isRefresh && !usePending) {
        _pcSeen.clear();
        _pcPage = _webPage = _appPage = 0;
        _mergedSources.invalidate();
        _mergedRound = null;
        _mergedSeen.clear();
      }
      // Even queued deliveries yield so a list builder cannot mutate Rx state.
      final res = await (usePending
          ? Future<LoadingState<List<BaseRcmdVideoItemModel>>>.value(
              const Success([]),
            )
          : customGetData());
      if (isClosed || !_batches.isCurrent(epoch)) return;
      if (_syncBatchContext()) return await queryData(isRefresh);
      if (res case Success(:final response)) {
        if (!usePending) {
          // A late source keeps its original completion time when entering
          // the batch buffer; moving between queues must not extend its TTL.
          _batches.accept(epoch, response, _responseFetchedAt ?? _clock());
        }
        final items = _batches.take(Pref.rcmdLoadLimit);
        if (isRefresh) {
          int? nextRefreshAt;
          if (enableSaveLastData && !_replaceOnNextBatch) {
            if (loadingState.value case Success(:final response)) {
              if (response != null && response.isNotEmpty) {
                Iterable<BaseRcmdVideoItemModel> saved = response.length > 200
                    ? response.take(50)
                    : response;
                if (rcmdMode == RcmdMode.desktop) {
                  final seen = items.map(_identity).whereType<String>().toSet();
                  saved = saved.where((item) {
                    final key = _identity(item);
                    return key == null || seen.add(key);
                  });
                }
                final boundary = items.length;
                items.addAll(saved);
                if (savedRcmdTip && items.length > boundary) {
                  nextRefreshAt = boundary;
                }
              }
            }
          }
          page = 0;
          lastRefreshAt = nextRefreshAt;
          loadingState.value = Success(items);
        } else if (loadingState.value case Success(:final response)) {
          if (rcmdMode == RcmdMode.desktop && response != null) {
            final seen = response.map(_identity).whereType<String>().toSet();
            items.removeWhere((item) {
              final key = _identity(item);
              return key != null && !seen.add(key);
            });
          }
          response?.addAll(items);
          loadingState.refresh();
        }
        _replaceOnNextBatch = false;
        page++;
      } else if (res case Error failure) {
        if (isRefresh &&
            (_replaceOnNextBatch ||
                !enableSaveLastData ||
                loadingState.value.dataOrNull?.isNotEmpty != true)) {
          lastRefreshAt = null;
          loadingState.value = failure;
        } else {
          failure.toast();
        }
      }
    } finally {
      if (_batches.isCurrent(epoch)) {
        isLoading = false;
        _loadingFuture = null;
      }
    }
  }

  @override
  Future<void> onRefresh() => queryData();

  @override
  void onClose() {
    _batches.invalidate();
    _mergedSources.invalidate();
    super.onClose();
  }
}
