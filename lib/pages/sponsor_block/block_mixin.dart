import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:math' as math;

import 'package:PiliMax/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliMax/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/sponsor_block.dart';
import 'package:PiliMax/models/common/sponsor_block/segment_model.dart';
import 'package:PiliMax/models/common/sponsor_block/segment_type.dart';
import 'package:PiliMax/models/common/sponsor_block/skip_type.dart';
import 'package:PiliMax/models_new/sponsor_block/segment_item.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/services/local_ad_detector.dart';
import 'package:PiliMax/utils/duration_utils.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart' show BoxEvent;
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:media_kit/media_kit.dart';

enum BlockSkipSource { manual, automatic }

final class LocalAdSegment extends SegmentModel {
  LocalAdSegment(this.candidate)
    : super(
        uuid: '',
        segmentType: SegmentType.sponsor,
        segment: (candidate.startMs, candidate.endMs),
        skipType: SkipType.skipManually,
      );

  final LocalAdCandidate candidate;

  String get evidenceLabel => switch (candidate.source) {
    .chapter => '章节',
    .description => '简介',
    .subtitle => '字幕',
    .danmaku => '弹幕',
  };
}

enum SponsorBlockQueryState {
  idle,
  loading,
  success,
  empty,
  notFound,
  networkError,
  parseError,
}

mixin BlockConfigMixin {
  late final pgcSkipType = Pref.pgcSkipType;
  late final enablePgcSkip = pgcSkipType != SkipType.disable;
  bool get enableSponsorBlock => Pref.enableSponsorBlock;
  bool get enableBlock => enableSponsorBlock || enablePgcSkip;
  late final blockColor = Pref.blockColor;
  late final blockLimit = Pref.blockLimit * 1000;
  late final blockSettings = Pref.blockSettings;
  late final blockSkipWhenSeekIntoSegment = Pref.blockSkipWhenSeekIntoSegment;
  late final enableList = blockSettings
      .where((item) => item.second != SkipType.disable)
      .map((item) => item.first.name)
      .toSet();

  Color _getColor(SegmentType segment) => blockColor[segment.index];
}

mixin BlockMixin on GetxController {
  int? _lastBlockPos;
  int? _startAnchorMs;
  int? _pendingServerSkipTargetMs;
  int? _pendingServerSkipStartMs;
  final Set<SegmentModel> _handledInside = Set<SegmentModel>.identity();
  BlockConfigMixin get blockConfig;
  StreamSubscription<Duration>? _blockListener;
  StreamSubscription<Duration>? get blockListener => _blockListener;
  late final RxList<SegmentModel> _segmentList = <SegmentModel>[].obs;
  List<SegmentModel> get segmentList => _segmentList;
  final _localAdSegments = <LocalAdSegment>[].obs;
  StreamSubscription<Duration>? _localAdListener;
  StreamSubscription<BoxEvent>? _localAdColorListener;
  Player? _localAdPlayer;
  LocalAdSegment? _activeLocalAd;
  int? _localAdDurationMs;
  num? _serverSegmentDurationMs;
  int? get localAdDurationMs => _localAdDurationMs;
  List<LocalAdSegment> get localAdSegments =>
      List.unmodifiable(_localAdSegments);
  bool get hasLocalAdSegments => _visibleLocalAds.isNotEmpty;
  bool get showSkipMarkers =>
      segmentProgressList.isNotEmpty &&
      (blockConfig.enableBlock || hasLocalAdSegments);
  bool get shouldRestoreSkipListener =>
      hasLocalAdSegments ||
      (blockConfig.enableSponsorBlock && _segmentList.isNotEmpty);

  Iterable<LocalAdSegment> get _visibleLocalAds => _localAdSegments.where(
    (local) => !_segmentList.any(
      (remote) =>
          remote.segmentType == SegmentType.sponsor &&
          remote.segment.$1 < local.segment.$2 &&
          local.segment.$1 < remote.segment.$2,
    ),
  );

  late final RxList<Segment> segmentProgressList = <Segment>[].obs;
  late final Rx<SponsorBlockQueryState> sponsorBlockState =
      SponsorBlockQueryState.idle.obs;
  String? sponsorBlockError;

  int _sponsorBlockQueryRevision = 0;
  String? _lastSponsorBlockBvid;
  int? _lastSponsorBlockCid;
  bool Function()? _lastSponsorBlockIsCurrent;

  bool get sponsorBlockIsLoading =>
      sponsorBlockState.value == SponsorBlockQueryState.loading;
  bool get sponsorBlockCanRetry => switch (sponsorBlockState.value) {
    SponsorBlockQueryState.networkError ||
    SponsorBlockQueryState.parseError => true,
    _ => false,
  };

  Timer? _skipTimer;
  late final listKey = GlobalKey<AnimatedListState>();
  late final List<Object> listData = [];

  RxString? get videoLabel => null;
  Player? get player;
  bool get autoPlay;
  int? get timeLength;
  bool get preInitPlayer;
  bool get isBlockSourceCurrent => true;
  bool get isLocalAdSeekInProgress => false;
  bool get canAutoSkip => true;
  int get currPosInMilliseconds;
  bool get isFullScreen => false;

  /// 标记预期起播位置（续播位置）。起播时的自动跳过判定应使用这个稳定值，
  /// 而不是 seek 落地前播放器瞬时发出的 0。
  void markStartAnchor(Duration? start) {
    final ms = start?.inMilliseconds ?? 0;
    _startAnchorMs = ms > 0 ? ms : null;
  }

  int get _resolvedStartPositionMs => _startAnchorMs ?? currPosInMilliseconds;

  bool get isUgc;
  late final isBlock = isUgc || !blockConfig.enablePgcSkip;

  Future<void> querySponsorBlock({
    required String bvid,
    required int cid,
    bool Function()? isCurrent,
    bool forceRefresh = false,
  }) async {
    // This request starts before the player source becomes loaded. Route
    // identity prevents stale responses; source readiness is enforced when a
    // skip listener is attached or a seek is performed.
    if (isClosed || !(isCurrent?.call() ?? true)) return;
    final revision = ++_sponsorBlockQueryRevision;
    bool isRequestCurrent() =>
        !isClosed &&
        revision == _sponsorBlockQueryRevision &&
        (isCurrent?.call() ?? true);
    _lastSponsorBlockBvid = bvid;
    _lastSponsorBlockCid = cid;
    _lastSponsorBlockIsCurrent = isCurrent;
    sponsorBlockError = null;
    sponsorBlockState.value = SponsorBlockQueryState.loading;
    resetBlock(keepLocalAds: true);

    LoadingState<List<SegmentItemModel>> result;
    try {
      result = await SponsorBlock.getSkipSegmentsCached(
        bvid: bvid,
        cid: cid,
        forceRefresh: forceRefresh,
      );
    } catch (error) {
      if (isRequestCurrent()) {
        sponsorBlockError = 'SponsorBlock 请求失败：${error.runtimeType}';
        sponsorBlockState.value = SponsorBlockQueryState.networkError;
      }
      return;
    }
    if (!isRequestCurrent()) return;
    switch (result) {
      case Success<List<SegmentItemModel>>(:final response):
        await handleSBData(response, isCurrent: isRequestCurrent);
        if (isRequestCurrent()) {
          sponsorBlockState.value = _segmentList.isEmpty
              ? SponsorBlockQueryState.empty
              : SponsorBlockQueryState.success;
        }
      case Error(:final code, :final errMsg):
        sponsorBlockError = errMsg;
        sponsorBlockState.value = switch (code) {
          404 => SponsorBlockQueryState.notFound,
          -2 => SponsorBlockQueryState.parseError,
          _ => SponsorBlockQueryState.networkError,
        };
        if (kDebugMode && code != 404) {
          result.toast();
        }
      case Loading():
        sponsorBlockError = 'SponsorBlock 请求状态未知';
        sponsorBlockState.value = SponsorBlockQueryState.networkError;
    }
  }

  Future<void> retrySponsorBlock() async {
    final bvid = _lastSponsorBlockBvid;
    final cid = _lastSponsorBlockCid;
    if (bvid == null || cid == null) return;
    await querySponsorBlock(
      bvid: bvid,
      cid: cid,
      isCurrent: _lastSponsorBlockIsCurrent,
      forceRefresh: true,
    );
  }

  void initSkip() {
    if (isClosed || !isBlockSourceCurrent) {
      cancelBlockListener();
      return;
    }
    _initLocalAdSkip();
    if (_segmentList.isNotEmpty) {
      if (segmentProgressList.length !=
          _segmentList.length + _visibleLocalAds.length) {
        _updateSegmentProgressList();
      }
      _blockListener?.cancel();
      final skipWhenSeekIntoSegment = blockConfig.blockSkipWhenSeekIntoSegment;
      _blockListener = player?.stream.position.listen((position) {
        if (!isBlockSourceCurrent || !canAutoSkip) return;
        final currentPos = position.inMilliseconds;
        // 播放器产生真实非零位置时，说明续播 seek 已落地，锚点不再需要。
        if (currentPos > 0) {
          _startAnchorMs = null;
        }
        // 续播落地前的瞬时 0 位置不应触发跳过：若仍存在待恢复的起播锚点，
        // 本帧直接放行，等真正的续播位置到达后再正常监听后续片段。
        if (currentPos == 0 && (_startAnchorMs ?? 0) > 0) return;
        if (currentPos != _lastBlockPos) {
          _lastBlockPos = currentPos;
          final msPos = currentPos;
          if (_pendingServerSkipTargetMs case final target?) {
            if (msPos >= target || msPos < (_pendingServerSkipStartMs ?? 0)) {
              _pendingServerSkipTargetMs = null;
              _pendingServerSkipStartMs = null;
            } else {
              return;
            }
          }
          _handledInside.removeWhere((item) => !item.segment.contains(msPos));
          for (SegmentModel item in _segmentList) {
            // if (kDebugMode) {
            //   debugPrint(
            //       '${position.inSeconds},,${item.segment.first},,${item.segment.second},,${item.skipType.name},,${item.hasSkipped}');
            // }
            if (item.segment.isEq || _handledInside.contains(item)) continue;
            if (item.segment.contains(msPos) &&
                (skipWhenSeekIntoSegment ||
                 msPos - item.segment.$1 <= (1000 * (player?.state.rate ?? 1)).round())) {
              switch (item.skipType) {
                case SkipType.alwaysSkip:
                  _handledInside.add(item);
                  onSkip(
                    item,
                    isSeek: false,
                    skipSource: BlockSkipSource.automatic,
                  );
                  break;
                case SkipType.skipOnce:
                  if (!item.hasSkipped) {
                    item.hasSkipped = true;
                    onSkip(
                      item,
                      isSeek: false,
                      skipSource: BlockSkipSource.automatic,
                    );
                  }
                  break;
                case SkipType.skipManually:
                  onAddItem(item);
                  break;
                default:
                  break;
              }
              break;
            }
          }
        }
      });
    }
  }

  Future<void> handleSBData(
    List<SegmentItemModel> list, {
    bool Function()? isCurrent,
  }) async {
    bool canApply() => !isClosed && (isCurrent?.call() ?? true);
    if (list.isNotEmpty && canApply()) {
      try {
        Future<void>? future;
        // segmentList
        _segmentList.addAll(
          list
              .where(
                (item) {
                  final resolved = SegmentType.resolveCategory(item.category);
                  return resolved != null &&
                      blockConfig.enableList.contains(resolved.type.name) &&
                      item.segment.length == 2 &&
                      item.segment[1] >= item.segment[0];
                },
              )
              .map((item) {
                final segmentModel = SegmentModel.fromItemModel(
                  item,
                  isBlock ? blockConfig : null,
                );
                if (segmentModel.segment == const (0, 0)) {
                  videoLabel?.value +=
                      '${videoLabel!.value.isNotEmpty ? '/' : ''}${segmentModel.displayTitle}';
                }

                if (_blockListener == null &&
                    autoPlay &&
                    player != null &&
                    isBlockSourceCurrent) {
                  final currPos = _resolvedStartPositionMs;

                  if (segmentModel.segment.contains(currPos)) {
                    _lastBlockPos = currPos;

                    switch (segmentModel.skipType) {
                      case SkipType.alwaysSkip:
                      case SkipType.skipOnce:
                        segmentModel.hasSkipped = true;
                        if (player!.state.playing) {
                          future = onSkip(
                            segmentModel,
                            skipSource: BlockSkipSource.automatic,
                          );
                        } else {
                          player!.stream.playing.firstWhere((e) {
                            if (!canApply()) {
                              return true;
                            }
                            if (e) {
                              // 播放真正开始时用稳定起播锚点复核，避免续播落地
                              // 到片段之外时误跳过开场/过场片段。
                              if (segmentModel.segment.contains(
                                _resolvedStartPositionMs,
                              )) {
                                future = onSkip(
                                  segmentModel,
                                  skipSource: BlockSkipSource.automatic,
                                );
                              }
                              return true;
                            }
                            return false;
                          }, orElse: () => false);
                        }
                        break;
                      case SkipType.skipManually:
                        onAddItem(segmentModel);
                        break;
                      default:
                        break;
                    }
                  }
                }

                return segmentModel;
              }),
        );

        num? videoDuration;
        for (final item in list) {
          final duration = item.videoDuration;
          if (duration != null && duration > 0) {
            videoDuration = duration;
            break;
          }
        }
        if (videoDuration != null && videoDuration > 0) {
          _serverSegmentDurationMs = videoDuration;
          _updateSegmentProgressList();
        } else if (isBlockSourceCurrent) {
          _updateSegmentProgressList();
        }
        _initLocalAdSkip();

        if (_blockListener == null && (autoPlay || preInitPlayer)) {
          await future;
          if (canApply()) {
            initSkip();
          }
        }
      } catch (e) {
        if (kDebugMode) debugPrint('failed to parse sponsorblock: $e');
      }
    }
  }

  void updateLocalAdCandidates(
    List<LocalAdCandidate> candidates,
    int durationMs,
  ) {
    if (isClosed || !Pref.enableLocalAdDetection) return;
    final previous = {
      for (final item in _localAdSegments) item.candidate: item,
    };
    _localAdDurationMs = durationMs;
    _localAdSegments.assignAll([
      for (final candidate in candidates)
        previous[candidate] ??
            (LocalAdSegment(candidate)
              ..hasSkipped = previous.values.any(
                (item) =>
                    item.hasSkipped &&
                    item.segment.$1 < candidate.endMs &&
                    candidate.startMs < item.segment.$2,
              )),
    ]);
    _localAdColorListener ??= GStorage.setting
        .watch(key: SettingBoxKey.localAdMarkerColor)
        .listen((_) {
          if (!isClosed) _updateSegmentProgressList();
        });
    _updateSegmentProgressList();
    _initLocalAdSkip();
  }

  void clearLocalAdCandidates() {
    if (_localAdDurationMs == null) return;
    _localAdDurationMs = null;
    _localAdSegments.clear();
    unawaited(_localAdColorListener?.cancel());
    _localAdColorListener = null;
    _cancelLocalAdListener();
    _updateSegmentProgressList();
  }

  void _initLocalAdSkip() {
    if (isClosed || !hasLocalAdSegments || !isBlockSourceCurrent) {
      _cancelLocalAdListener();
      return;
    }
    final currentPlayer = player;
    if (currentPlayer == null) {
      _cancelLocalAdListener();
      return;
    }
    if (_localAdPlayer != currentPlayer) {
      _localAdListener?.cancel();
      _localAdPlayer = currentPlayer;
      _localAdListener = currentPlayer.stream.position.listen((position) {
        _updateLocalAdPrompt(position.inMilliseconds);
      });
    }
    _updateLocalAdPrompt(currentPlayer.state.position.inMilliseconds);
  }

  void _updateLocalAdPrompt(int positionMs) {
    if (!isBlockSourceCurrent) {
      _clearLocalAdPrompt();
      return;
    }
    final resuming = (_startAnchorMs ?? 0) > 0;
    if (positionMs >= 1000) _startAnchorMs = null;
    LocalAdSegment? active;
    if (Pref.enableLocalAdDetection && (positionMs > 0 || !resuming)) {
      for (final item in _visibleLocalAds) {
        if (item.segment.contains(positionMs)) {
          active = item;
          break;
        }
      }
    }
    if (active != null && !resuming && _canAutoSkipLocalAd(active, positionMs)) {
      _clearLocalAdPrompt();
      unawaited(
        onSkip(active, isSeek: false, skipSource: BlockSkipSource.automatic),
      );
      return;
    }
    if (identical(active, _activeLocalAd)) return;
    _clearLocalAdPrompt();
    _activeLocalAd = active;
    if (active != null) onAddItem(active);
  }

  void _clearLocalAdPrompt() {
    if (_activeLocalAd case final item?) _removeListItem(item);
    _activeLocalAd = null;
  }

  void _cancelLocalAdListener() {
    _localAdListener?.cancel();
    _localAdListener = null;
    _localAdPlayer = null;
    _clearLocalAdPrompt();
  }

  bool _canSkipLocalAd(LocalAdSegment item) {
    final positionMs = player?.state.position.inMilliseconds;
    return positionMs != null &&
        item.segment.contains(positionMs) &&
        canJumpToLocalAd(item) &&
        _visibleLocalAds.contains(item);
  }

  bool canJumpToLocalAd(LocalAdSegment item) =>
      !isClosed &&
      isBlockSourceCurrent &&
      Pref.enableLocalAdDetection &&
      _localAdSegments.contains(item);

  Future<void> jumpToLocalAd(LocalAdSegment item, {required bool toEnd}) async {
    if (!canJumpToLocalAd(item)) return;
    // An explicit jump should let the viewer inspect or return to this interval.
    item.hasSkipped = true;
    final targetMs = toEnd ? item.segment.$2 : item.segment.$1;
    final durationMs = player?.state.duration.inMilliseconds ?? 0;
    await seekTo(
      Duration(milliseconds: durationMs > 0 ? math.min(targetMs, durationMs) : targetMs),
      isSeek: false,
    );
  }

  bool _canAutoSkipLocalAd(LocalAdSegment item, int positionMs) =>
      Pref.localAdAutoSkip &&
      canAutoSkip &&
      !item.hasSkipped &&
      !isLocalAdSeekInProgress &&
      player?.state.playing == true &&
      item.candidate.canAutoSkipAt(positionMs);

  Color _segmentColor(SegmentModel item) => item is LocalAdSegment
      ? Pref.localAdMarkerColor
      : blockConfig._getColor(item.segmentType);

  void _updateSegmentProgressList() {
    final serverDuration = _segmentList.isEmpty
        ? null
        : _serverSegmentDurationMs ?? timeLength;
    final localDuration = _localAdDurationMs;
    Segment marker(SegmentModel item, num duration) => Segment(
      start: (item.segment.$1 / duration).clamp(0.0, 1.0),
      end: (item.segment.$2 / duration).clamp(0.0, 1.0),
      color: _segmentColor(item),
    );
    segmentProgressList.assignAll([
      if (serverDuration != null && serverDuration > 0)
        for (final item in _segmentList) marker(item, serverDuration),
      if (localDuration != null && localDuration > 0)
        for (final item in _visibleLocalAds) marker(item, localDuration),
    ]);
  }

  void onAddItem(Object item) {
    if (listData.contains(item)) return;
    listData.insert(0, item);
    listKey.currentState?.insertItem(0);
    _skipTimer ??= Timer.periodic(const Duration(seconds: 4), (_) {
      if (listData.isNotEmpty) {
        onRemoveItem(listData.last);
      }
    });
  }

  void onRemoveItem(Object item) {
    EasyThrottle.throttle(
      'onRemoveItem',
      const Duration(milliseconds: 500),
      () => _removeListItem(item),
    );
  }

  void _removeListItem(Object item) {
    final index = listData.indexOf(item);
    if (index == -1) return;
    listData.removeAt(index);
    if (listData.isEmpty) _stopSkipTimer();
    listKey.currentState?.removeItem(
      index,
      (context, animation) => buildItem(item, animation),
    );
  }

  Widget buildItem(Object item, Animation<double> animation) =>
      throw UnimplementedError();

  void _stopSkipTimer() {
    if (_skipTimer != null) {
      _skipTimer!.cancel();
      _skipTimer = null;
    }
  }

  Future<void>? seekTo(
    Duration duration, {
    required bool isSeek,
    BlockSkipSource skipSource = BlockSkipSource.manual,
  });

  void _skipToast(SegmentModel item) {
    if (autoPlay && Pref.blockToast) {
      _showBlockToast(
        item is LocalAdSegment
            ? '已跳过疑似广告'
            : '已跳过${item.shortTitle}片段',
      );
    }
    if (item is! LocalAdSegment && isBlock && Pref.blockTrack) {
      SponsorBlock.viewedVideoSponsorTime(item.uuid);
    }
  }

  Future<void> onSkip(
    SegmentModel item, {
    bool isSkip = true,
    bool isSeek = true,
    BlockSkipSource skipSource = BlockSkipSource.manual,
  }) async {
    final localAd = item is LocalAdSegment ? item : null;
    try {
      if (!isBlockSourceCurrent) return;
      if (skipSource == BlockSkipSource.automatic && !canAutoSkip) return;
      if (localAd != null) {
        if (!_canSkipLocalAd(localAd)) return;
        if (skipSource == BlockSkipSource.automatic &&
            !_canAutoSkipLocalAd(
              localAd,
              player!.state.position.inMilliseconds,
            )) {
          return;
        }
        localAd.hasSkipped = true;
      }
      var targetMs = item.segment.$2;
      if (localAd == null && skipSource == BlockSkipSource.automatic) {
        final handled = <SegmentModel>{item};
        var extended = true;
        while (extended) {
          extended = false;
          for (final next in _segmentList) {
            if (handled.contains(next) || next.segment.isEq ||
                next.segment.$1 > targetMs || next.segment.$2 <= item.segment.$1) continue;
            if (next.skipType == SkipType.alwaysSkip ||
                (next.skipType == SkipType.skipOnce && !next.hasSkipped)) {
              handled.add(next);
              next.hasSkipped = true;
              _handledInside.add(next);
              if (next.segment.$2 > targetMs) { targetMs = next.segment.$2; extended = true; }
            }
          }
        }
        _pendingServerSkipStartMs = item.segment.$1;

      }
      final durationMs = player?.state.duration.inMilliseconds ?? 0;
      if (durationMs > 0) targetMs = targetMs.clamp(0, math.max(0, durationMs - 1));
      if (localAd == null && skipSource == BlockSkipSource.automatic) {
        _pendingServerSkipTargetMs = targetMs;
      }
      await seekTo(
        Duration(milliseconds: targetMs),
        isSeek: isSeek,
        skipSource: skipSource,
      );
      if (!isBlockSourceCurrent) return;
      if (isSkip) {
        _skipToast(item);
      } else {
        _showBlockToast('已跳至${item.shortTitle}');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('failed to skip: $e');
      if (isSkip) {
        _pendingServerSkipTargetMs = null;
        _pendingServerSkipStartMs = null;
        _handledInside.remove(item);
        _showBlockToast('${item.shortTitle}片段跳过失败');
      } else {
        _showBlockToast('跳转失败');
      }
    }
  }

  void _showBlockToast(String msg) {
    SmartDialog.showToast(
      msg,
      alignment: isFullScreen ? const Alignment(0, 0.7) : null,
    );
  }

  void _showVoteDialog(SegmentModel segment) {
    showDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: [
          DialogOption(
            child: const Text('赞成票', style: TextStyle(fontSize: 14)),
            onPressed: () {
              Get.back();
              _doVote(segment.uuid, 1);
            },
          ),
          DialogOption(
            child: const Text('反对票', style: TextStyle(fontSize: 14)),
            onPressed: () {
              Get.back();
              _doVote(segment.uuid, 0);
            },
          ),
          DialogOption(
            child: const Text('更改类别', style: TextStyle(fontSize: 14)),
            onPressed: () {
              Get.back();
              _showCategoryDialog(segment);
            },
          ),
        ],
      ),
    );
  }

  void _doVote(String uuid, int type) => SponsorBlock.voteOnSponsorTime(
    uuid: uuid,
    type: type,
  ).then((i) => SmartDialog.showToast(i.isSuccess ? '投票成功' : '投票失败: $i'));

  void _showCategoryDialog(SegmentModel segment) {
    showDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: SegmentType.values
            .map(
              (item) => ListTile(
                dense: true,
                onTap: () {
                  Get.back();
                  SponsorBlock.voteOnSponsorTime(
                    uuid: segment.uuid,
                    category: item,
                  ).then((i) {
                    SmartDialog.showToast(
                      '类别更改${i.isSuccess ? '成功' : '失败: $i'}',
                    );
                  });
                },
                title: Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          height: 10,
                          width: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: blockConfig._getColor(item),
                          ),
                        ),
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                      TextSpan(
                        text: ' ${item.title}',
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                    ],
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  void showSBDetail() {
    showDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: _segmentList
            .map(
              (item) => ListTile(
                onTap: () {
                  Get.back();
                  if (isBlock) _showVoteDialog(item);
                },
                dense: true,
                title: Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          height: 10,
                          width: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _segmentColor(item),
                          ),
                        ),
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                      TextSpan(
                        text: ' ${item.segmentType.title}',
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                    ],
                  ),
                ),
                contentPadding: const EdgeInsets.only(left: 16, right: 8),
                subtitle: Text(
                  '${DurationUtils.formatDuration(item.segment.$1 / 1000)} 至 ${DurationUtils.formatDuration(item.segment.$2 / 1000)}',
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.skipType.label,
                      style: const TextStyle(fontSize: 13),
                    ),
                    if (item.segment.$2 != 0)
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: IconButton(
                          tooltip: item.skipType == SkipType.showOnly
                              ? '跳至此片段'
                              : '跳过此片段',
                          onPressed: () {
                            Get.back();
                            onSkip(
                              item,
                              isSkip: item.skipType != SkipType.showOnly,
                              isSeek: false,
                            );
                          },
                          style: IconButton.styleFrom(
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: Icon(
                            item.skipType == SkipType.showOnly
                                ? Icons.my_location
                                : MdiIcons.debugStepOver,
                            size: 18,
                            color: ColorScheme.of(
                              context,
                            ).onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 10),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  void cancelBlockListener() {
    _cancelLocalAdListener();
    _cancelServerBlockListener();
  }

  void _cancelServerBlockListener() {
    if (_blockListener != null) {
      _blockListener!.cancel();
      _blockListener = null;
    }
  }

  void resetBlock({bool keepLocalAds = false}) {
    _cancelServerBlockListener();
    _lastBlockPos = null;
    _pendingServerSkipTargetMs = null;
    _pendingServerSkipStartMs = null;
    _handledInside.clear();
    videoLabel?.value = '';
    _segmentList.clear();
    _serverSegmentDurationMs = null;
    if (!keepLocalAds) {
      _startAnchorMs = null;
      clearLocalAdCandidates();
    }
    _updateSegmentProgressList();
    if (keepLocalAds) _initLocalAdSkip();
  }

  Duration? getFirstSegment([int pos = 0]) {
    for (var i in _segmentList..sortOnly()) {
      final (start, end) = i.segment;
      if (start == end) {
        continue;
      } else if (start - pos < 100) {
        if (switch (i.skipType) {
          .alwaysSkip => true,
          .skipOnce => !i.hasSkipped,
          _ => false,
        }) {
          _skipToast(i);
          pos = math.max(pos, i.segment.$2);
        }
      } else {
        break;
      }
    }
    if (pos != 0) {
      return Duration(milliseconds: pos);
    }
    return null;
  }

  @override
  void onClose() {
    _stopSkipTimer();
    if (blockConfig.enableBlock || _localAdDurationMs != null) {
      resetBlock();
    }
    super.onClose();
  }
}
