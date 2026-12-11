import 'dart:math';

import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/pilimax/models/common/rcmd_mode.dart';
import 'package:PiliMax/models/model_rec_video_item.dart';
import 'package:PiliMax/pages/common/common_list_controller.dart';
import 'package:PiliMax/pages/rcmd/batch_buffer.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/services/logger.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:collection/collection.dart';

class RcmdController
    extends
        CommonListController<
          List<BaseRcmdVideoItemModel>,
          BaseRcmdVideoItemModel
        > {
  late bool enableSaveLastData = Pref.enableSaveLastData;
  RcmdMode get rcmdMode => Pref.rcmdMode;
  bool get appRcmd => rcmdMode == RcmdMode.app;

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;
  int _webPage = 0;
  int _appPage = 0;
  final _batches =
      RecommendationBatchBuffer<BaseRcmdVideoItemModel, List<Object?>>(
        sameContext: const DeepCollectionEquality().equals,
      );
  Future<void>? _loadingFuture;
  bool _refreshRequested = false;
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
    try {
      return await (app
          ? VideoHttp.rcmdVideoListApp(freshIdx: index)
          : VideoHttp.rcmdVideoList(freshIdx: index, ps: 20));
    } catch (error) {
      return Error(error.toString());
    }
  }

  @override
  Future<LoadingState<List<BaseRcmdVideoItemModel>>> customGetData() async {
    final epoch = _batches.epoch;
    final useWeb = rcmdMode != RcmdMode.app;
    final useApp = rcmdMode != RcmdMode.web;
    final results = await Future.wait([
      if (useApp) _fetch(true, _appPage),
      if (useWeb) _fetch(false, _webPage),
    ]);
    if (isClosed || !_batches.isCurrent(epoch)) return const Success([]);
    final lists = <List<BaseRcmdVideoItemModel>>[];
    Error? error;
    for (var index = 0; index < results.length; index++) {
      final app = useApp && index == 0;
      switch (results[index]) {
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
    if (lists.length == 1) return Success(lists.single);

    // Keep PiliMax's App/Web merged mode and interleaving order.
    final seen = <String>{};
    final merged = <BaseRcmdVideoItemModel>[];
    final longest = lists.fold<int>(
      0,
      (length, list) => max(length, list.length),
    );
    for (var index = 0; index < longest; index++) {
      for (final list in lists) {
        if (index >= list.length) continue;
        final item = list[index];
        final key = item.aid != null ? 'av${item.aid}' : item.bvid;
        if (key == null || seen.add(key)) merged.add(item);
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
    _webPage = _appPage = page = 0;
    _loadingFuture = null;
    _refreshRequested = false;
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
      _refreshRequested |= isRefresh;
      return loading;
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
      _batches.discardExpired(DateTime.now());
      final usePending = _batches.hasPending;
      if (isRefresh && !usePending) _webPage = _appPage = 0;
      // Even queued deliveries yield so a list builder cannot mutate Rx state.
      final res = await (usePending
          ? Future<LoadingState<List<BaseRcmdVideoItemModel>>>.value(
              const Success([]),
            )
          : customGetData());
      if (isClosed || !_batches.isCurrent(epoch)) return;
      isRefresh |= _refreshRequested;
      if (_syncBatchContext()) return await queryData(isRefresh);
      _refreshRequested = false;
      if (res case Success(:final response)) {
        if (!usePending) _batches.accept(epoch, response, DateTime.now());
        final items = _batches.take(Pref.rcmdLoadLimit);
        if (isRefresh) {
          int? nextRefreshAt;
          if (enableSaveLastData && !_replaceOnNextBatch) {
            if (loadingState.value case Success(:final response)) {
              if (response != null && response.isNotEmpty) {
                nextRefreshAt = savedRcmdTip ? items.length : null;
                items.addAll(
                  response.length > 200 ? response.take(50) : response,
                );
              }
            }
          }
          page = 0;
          lastRefreshAt = nextRefreshAt;
          loadingState.value = Success(items);
        } else if (loadingState.value case Success(:final response)) {
          response?.addAll(items);
          loadingState.refresh();
        }
        _replaceOnNextBatch = false;
        page++;
      } else if (res case Error failure) {
        if (isRefresh &&
            (_replaceOnNextBatch ||
                !enableSaveLastData ||
                loadingState.value
                    is! Success<List<BaseRcmdVideoItemModel>?>)) {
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
    super.onClose();
  }
}
