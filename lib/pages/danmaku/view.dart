import 'dart:convert';

import 'package:PiliMax/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliMax/pages/danmaku/controller.dart';
import 'package:PiliMax/pages/danmaku/danmaku_model.dart';
import 'package:PiliMax/pages/danmaku/viewport.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/play_status.dart';
import 'package:PiliMax/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliMax/utils/danmaku_utils.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

/// 传入播放器控制器，监听播放进度，加载对应弹幕
class PlDanmaku extends StatefulWidget {
  final int cid;
  final PlPlayerController playerController;
  final bool isPipMode;
  final bool isFullScreen;
  final bool isFileSource;
  final Size size;

  const PlDanmaku({
    super.key,
    required this.cid,
    required this.playerController,
    required this.isPipMode,
    required this.isFullScreen,
    required this.isFileSource,
    required this.size,
  });

  @override
  State<PlDanmaku> createState() => _PlDanmakuState();

  bool get notFullscreen => !isFullScreen || isPipMode;
}

class _PlDanmakuState extends State<PlDanmaku> {
  PlPlayerController get playerController => widget.playerController;

  late final PlDanmakuController _plDanmakuController;
  DanmakuController<DanmakuExtra>? _controller;
  int latestAddedPosition = -1;
  bool _loggedEarlySpecialDanmaku = false;

  @override
  void initState() {
    super.initState();
    if (kDebugMode) {
      debugPrint(
        '[PlDanmaku] init state=${identityHashCode(this)} cid=${widget.cid} '
        'fileSource=${widget.isFileSource} fullScreen=${widget.isFullScreen} '
        'pip=${widget.isPipMode}',
      );
    }
    _plDanmakuController = PlDanmakuController(
      widget.cid,
      playerController,
      widget.isFileSource,
    );
    if (playerController.enableShowDanmaku.value) {
      if (widget.isFileSource) {
        _plDanmakuController.initFileDmIfNeeded();
      } else {
        _plDanmakuController.scheduleInitialSegment(
          DmUtils.calcSegment(playerController.positionInMilliseconds),
        );
      }
    }
    playerController
      ..addStatusLister(playerListener)
      ..addPositionListener(videoPositionListen);
    DanmakuOptions.filterChanges.addListener(_onFiltersChanged);
  }

  @override
  void didUpdateWidget(PlDanmaku oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notFullscreen != widget.notFullscreen &&
        !DanmakuOptions.sameFontScale) {
      _controller?.updateOption(
        DanmakuOptions.get(
          notFullscreen: widget.notFullscreen,
          speed: playerController.playbackSpeed,
        ),
      );
    }
  }

  // 播放器状态监听
  void playerListener(PlayerStatus status) {
    if (_controller case final controller?) {
      if (status.isPlaying) {
        controller.resume();
      } else {
        controller.pause();
      }
    }
  }

  void _onFiltersChanged() {
    // Rules can be saved while their management route is being disposed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _controller == null) return;
      _controller!.clear();
      latestAddedPosition = -1;
      videoPositionListen(
        Duration(milliseconds: playerController.positionInMilliseconds),
        refresh: true,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @pragma('vm:notify-debugger-on-exception')
  void videoPositionListen(Duration position, {bool refresh = false}) {
    if (_controller == null || !playerController.enableShowDanmaku.value) {
      return;
    }

    if (!playerController.showDanmaku && !widget.isPipMode) {
      return;
    }

    if (!refresh && !playerController.playerStatus.isPlaying) {
      return;
    }

    int currentPosition = position.inMilliseconds;
    currentPosition -= currentPosition % 100; //取整百的毫秒数
    if (currentPosition == latestAddedPosition) {
      return;
    }

    List<DanmakuElem>? currentDanmakuList = _plDanmakuController
        .getCurrentDanmaku(currentPosition);
    if (currentDanmakuList == null) {
      return;
    }

    latestAddedPosition = currentPosition;
    if (currentDanmakuList.isNotEmpty) {
      final blockColorful = DanmakuOptions.blockColorful;
      for (DanmakuElem e in currentDanmakuList) {
        if (e.weight < DanmakuOptions.danmakuWeight) continue;
        if (e.mode == 7) {
          if (kDebugMode &&
              !_loggedEarlySpecialDanmaku &&
              currentPosition <= 10000) {
            _loggedEarlySpecialDanmaku = true;
            debugPrint(
              '[PlDanmaku] early special danmaku state=${identityHashCode(this)} '
              'cid=${widget.cid} position=$currentPosition progress=${e.progress} '
              'mode=${e.mode} contentLength=${e.content.length}',
            );
          }
          try {
            _controller!.addDanmaku(
              SpecialDanmakuContentItem.fromList(
                DmUtils.decimalToColor(e.color),
                e.fontsize.toDouble(),
                jsonDecode(e.content.replaceAll('\n', '\\n')),
                extra: VideoDanmaku(
                  id: e.id.toInt(),
                  mid: e.midHash,
                  like: e.likeCount.toInt(),
                ),
              ),
            );
          } catch (_) {}
        } else {
          final displayCount = e.count > Pref.mergeDanmakuMarkThreshold
              ? e.count
              : null;
          final preferredCountPosition =
              switch (Pref.mergeDanmakuMarkPosition) {
                0 => DanmakuCountPosition.hidden,
                2 => DanmakuCountPosition.tail,
                _ => DanmakuCountPosition.head,
              };
          final countPosition = displayCount == null
              ? DanmakuCountPosition.hidden
              : preferredCountPosition;
          // Apply fontSize for merged danmaku (count > 1)
          // e.fontsize contains base * enlargeRate, multiply by user's scale
          double? itemFontSize;
          if (e.fontsize > 0 && e.count > 1) {
            final scale = !widget.isFullScreen || widget.isPipMode
                ? DanmakuOptions.danmakuFontScale
                : DanmakuOptions.danmakuFontScaleFS;
            itemFontSize = e.fontsize.toDouble() * scale;
          }
          // If itemFontSize is null, canvas_danmaku uses global fontSize from DanmakuOption

          _controller!.addDanmaku(
            DanmakuContentItem(
              e.content,
              color: blockColorful
                  ? Colors.white
                  : DmUtils.decimalToColor(e.color),
              type: DmUtils.getPosition(e.mode),
              isColorful:
                  playerController.showVipDanmaku &&
                  e.colorful == DmColorfulType.VipGradualColor,
              count: displayCount,
              countPosition: countPosition,
              fontSize: itemFontSize,
              selfSend: e.isSelf,
              extra: VideoDanmaku(
                id: e.id.toInt(),
                mid: e.midHash,
                like: e.likeCount.toInt(),
              ),
            ),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    DanmakuOptions.filterChanges.removeListener(_onFiltersChanged);
    if (kDebugMode) {
      debugPrint(
        '[PlDanmaku] dispose state=${identityHashCode(this)} cid=${widget.cid}',
      );
    }
    playerController
      ..removePositionListener(videoPositionListen)
      ..removeStatusLister(playerListener);
    _plDanmakuController.dispose();
    _controller = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final option = DanmakuOptions.get(
      notFullscreen: widget.notFullscreen,
      speed: playerController.playbackSpeed,
    );
    return Obx(
      () => AnimatedOpacity(
        opacity: playerController.enableShowDanmaku.value
            ? playerController.danmakuOpacity.value
            : 0,
        duration: const Duration(milliseconds: 100),
        child: DanmakuViewport<DanmakuExtra>(
          createdController: (e) {
            if (kDebugMode) {
              debugPrint(
                '[PlDanmaku] created canvas controller state=${identityHashCode(this)} '
                'cid=${widget.cid} controller=${identityHashCode(e)}',
              );
            }
            playerController.danmakuController = _controller = e;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _controller != null) {
                videoPositionListen(
                  Duration(
                    milliseconds: playerController.positionInMilliseconds,
                  ),
                );
              }
            });
          },
          option: option,
          size: widget.size,
        ),
      ),
    );
  }
}
