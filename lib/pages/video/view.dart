import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:piliplus_share/video_box_constraints.dart';

import 'dart:ui';

import 'package:PiliMax/common/assets.dart';
import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/common/widgets/icon/custom_icons.dart';
import 'package:PiliMax/common/widgets/dialog/dialog.dart';
import 'package:PiliMax/common/widgets/flutter/pop_scope.dart';
import 'package:PiliMax/pilimax/forks/common/widgets/flutter/popup_menu.dart';
import 'package:PiliMax/common/widgets/image/network_img_layer.dart';
import 'package:PiliMax/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliMax/pilimax/common/widgets/pip_mini_video_content.dart';
import 'package:PiliMax/common/widgets/route_aware_mixin.dart';
import 'package:PiliMax/common/widgets/scroll_behavior.dart'
    show NoOverscrollIndicator;
import 'package:PiliMax/common/widgets/scroll_physics.dart';
import 'package:PiliMax/common/widgets/sliver/video_header.dart';
import 'package:PiliMax/common/widgets/svg/play_icon.dart';
import 'package:PiliMax/models/common/episode_panel_type.dart';
import 'package:PiliMax/models/common/pgc_episode_type.dart';
import 'package:PiliMax/pilimax/models/common/list_order.dart';
import 'package:PiliMax/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliMax/models_new/video/video_tag/data.dart';
import 'package:PiliMax/pilimax/pages/ai_chat/controller.dart';
import 'package:PiliMax/pilimax/pages/ai_chat/view.dart';
import 'package:PiliMax/pages/live_room/controller.dart';
import 'package:PiliMax/pages/common/common_intro_controller.dart';
import 'package:PiliMax/pages/danmaku/view.dart';
import 'package:PiliMax/pages/setting/pages/toolbar_settings.dart';
import 'package:PiliMax/pages/episode_panel/view.dart';
import 'package:PiliMax/pages/video/ai_conclusion/view.dart';
import 'package:PiliMax/pages/video/controller.dart';
import 'package:PiliMax/pages/video/introduction/local/controller.dart';
import 'package:PiliMax/pages/video/introduction/local/view.dart';
import 'package:PiliMax/pages/video/introduction/pgc/controller.dart';
import 'package:PiliMax/pages/video/introduction/pgc/view.dart';
import 'package:PiliMax/pages/video/introduction/pgc/widgets/intro_detail.dart';
import 'package:PiliMax/pages/video/introduction/pgc/widgets/season.dart'
    as pgc;
import 'package:PiliMax/pages/video/introduction/ugc/controller.dart';
import 'package:PiliMax/pages/video/introduction/ugc/view.dart';
import 'package:PiliMax/pages/video/introduction/ugc/widgets/page.dart';
import 'package:PiliMax/pages/video/introduction/ugc/widgets/season.dart';
import 'package:PiliMax/pages/video/member/controller.dart';
import 'package:PiliMax/pages/video/member/view.dart';
import 'package:PiliMax/pilimax/forks/pages/video/related/controller.dart';
import 'package:PiliMax/pages/video/related/view.dart';
import 'package:PiliMax/pages/video/reply/controller.dart';
import 'package:PiliMax/pages/video/reply/view.dart';
import 'package:PiliMax/pilimax/pages/video/video_detail_args.dart';
import 'package:PiliMax/pilimax/pages/video/video_detail_fullscreen_exit_settle.dart';
import 'package:PiliMax/pilimax/pages/video/video_detail_session.dart';
import 'package:PiliMax/pilimax/pages/video/video_detail_transition_timing.dart';
import 'package:PiliMax/pilimax/pages/video/video_layout_metrics.dart';
import 'package:PiliMax/pages/video/view_point/view.dart';
import 'package:PiliMax/pages/video/widgets/header_control.dart';
import 'package:PiliMax/pages/video/widgets/pane_resizer.dart';
import 'package:PiliMax/pages/video/widgets/video_layout_constraints.dart';
import 'package:PiliMax/pages/video/widgets/player_focus.dart';
import 'package:PiliMax/pages/video/widgets/keyboard_scrollable.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliMax/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliMax/plugin/pl_player/models/play_status.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:PiliMax/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliMax/plugin/pl_player/view/view.dart';
import 'package:PiliMax/pilimax/services/live_pip_overlay_service.dart';
import 'package:PiliMax/services/logger.dart';
import 'package:PiliMax/pilimax/services/playback/completed_gate.dart';
import 'package:PiliMax/pilimax/services/pip_overlay_service.dart';
import 'package:PiliMax/pilimax/services/playback/player_diagnostics.dart';
import 'package:PiliMax/pilimax/services/pip_transition_coordinator.dart';
import 'package:PiliMax/services/service_locator.dart';
import 'package:PiliMax/services/shutdown_timer_service.dart'
    show shutdownTimerService;
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/utils/android/bindings.g.dart';
import 'package:PiliMax/utils/extension/scroll_controller_ext.dart';
import 'package:PiliMax/utils/extension/theme_ext.dart';
import 'package:PiliMax/utils/image_utils.dart';
import 'package:PiliMax/utils/max_screen_size.dart';
import 'package:PiliMax/utils/mobile_observer.dart';
import 'package:PiliMax/utils/num_utils.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/theme_utils.dart';

import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:PiliMax/pilimax/common/widgets/extended_visibility_detector.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show SystemChrome;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';

typedef VideoDetailInitialVisualReady = void Function(
  VideoDetailSession session,
);

typedef VideoDetailInitialLayoutReady = void Function(
  VideoDetailSession session,
);

class _InitialVideoSourceBaseline {
  const _InitialVideoSourceBaseline({
    required this.videoController,
    required this.sourceGeneration,
  });

  final VideoController? videoController;
  final int? sourceGeneration;
}

class VideoDetailPageV extends StatefulWidget {
  const VideoDetailPageV({
    super.key,
    this.session,
    this.onInitialVisualReady,
    this.onInitialLayoutReady,
  });

  final VideoDetailSession? session;
  final VideoDetailInitialVisualReady? onInitialVisualReady;
  final VideoDetailInitialLayoutReady? onInitialLayoutReady;

  @override
  State<VideoDetailPageV> createState() => _VideoDetailPageVState();
}

class _VideoDetailPageVState extends PopScopeState<VideoDetailPageV>
    with RouteAware, RouteAwareMixin, WidgetsBindingObserver {
  final Map _videoArgs = VideoDetailArgs.normalize(Get.arguments);
  late final String heroTag = _resolveControllerTag();
  late final bool _fromPip = _videoArgs['fromPip'] ?? false;

  String _resolveControllerTag() {
    final requestedTag = _videoArgs['heroTag'] as String;
    final targetContextKey = PipOverlayService.contextKeyFromArgs(_videoArgs);
    if (_videoArgs['fromPip'] != true &&
        targetContextKey != null &&
        targetContextKey == PipOverlayService.savedVideoContextKey &&
        PipOverlayService.isInPipMode) {
      final savedController =
          PipOverlayService.getSavedController<VideoDetailController>();
      if (savedController != null) {
        try {
          _videoArgs['fromPip'] = true;
          _videoArgs['heroTag'] = savedController.heroTag;
        } catch (_) {}
        return savedController.heroTag;
      }
    }
    if (_videoArgs['fromPip'] == true ||
        !_isControllerTagOccupied(requestedTag)) {
      return requestedTag;
    }

    var suffix = 0;
    late String candidate;
    do {
      candidate = '$requestedTag-route-${identityHashCode(this)}-${suffix++}';
    } while (_isControllerTagOccupied(candidate));
    try {
      _videoArgs['heroTag'] = candidate;
      return candidate;
    } catch (_) {
      return requestedTag;
    }
  }

  bool _isControllerTagOccupied(String tag) =>
      Get.isRegistered<VideoDetailController>(tag: tag) ||
      Get.isRegistered<VideoReplyController>(tag: tag) ||
      Get.isRegistered<UgcIntroController>(tag: tag) ||
      Get.isRegistered<PgcIntroController>(tag: tag) ||
      Get.isRegistered<LocalIntroController>(tag: tag) ||
      Get.isRegistered<RelatedController>(tag: tag) ||
      Get.isRegistered<AiChatController>(tag: tag);

  late final VideoDetailController videoDetailController;
  bool _hasVideoDetailController = false;
  late final VideoReplyController _videoReplyController;
  PlPlayerController? plPlayerController;
  PlPlayerController? _playerListenersController;
  PlPlayerController? _predictiveBackController;
  VideoController? _nativePipVideoController;
  int? _nativePipSourceGeneration;
  bool? _lastObservedNativePip;
  bool _nativePipRestorePending = false;
  bool _mobileObserverRegistered = false;
  late final VideoDetailPipExitIntent _pipExitIntentProvider;
  final List<Worker> _predictiveBackWorkers = <Worker>[];
  final Set<TabController> _pendingTabControllerDisposals = <TabController>{};
  static const Duration _fullScreenExitSettleTimeout = Duration(seconds: 2);
  static const Duration _pipReturnPosterFadeDuration = Duration(
    milliseconds: 180,
  );
  // A newly-created VideoController has a real native first-frame signal.
  // Keep waiting for it for the same bounded interval as the surface probe;
  // geometry alone can be valid before Android has uploaded a texture frame.
  static const Duration _initialFirstFrameSignalWait = Duration(seconds: 5);
  static const Duration _initialVideoSurfaceWaitTimeout = Duration(seconds: 5);
  final VideoDetailFullScreenExitSettleTracker _fullScreenExitSettleTracker =
      VideoDetailFullScreenExitSettleTracker();
  bool _layoutReadyForRoutePop = false;
  bool _fullScreenExitSettling = false;
  bool _fullScreenExitAwaitingStateChange = false;
  int? _fullScreenExitSettleCheckScheduledGeneration;
  bool _pendingPopAfterFullScreenExit = false;
  bool? _lastObservedFullScreen;
  int _fullScreenExitSettleGeneration = 0;
  Timer? _fullScreenExitSettleTimer;
  Animation<double>? _initialRouteAnimation;
  bool _initialRouteAnimationAttachScheduled = false;
  bool _initialHeroTransitionCompleted = false;
  bool _initialVideoSourceReady = false;
  bool _initialPlayerStarted = false;
  Future<int?>? _initialPlayerPrewarm;
  _InitialVideoSourceBaseline? _prewarmBaseline;
  bool Function()? _prewarmCurrent;
  bool _allowPlayerMount = false;
  bool _initialLayoutReadyScheduled = false;
  bool _initialLayoutReadyReported = false;
  bool _initialVisualReadyReported = false;
  int _initialVisualReadyGeneration = 0;
  int _viewMetricsGeneration = 0;
  // 页面可见性切换时递增，阻止旧的播放器恢复任务回写已离开的页面。
  int _didPopNextGeneration = 0;

  // 标志位：是否正在进入 PiP 模式（用于防止 dispose/didPushNext 时清理播放器状态）
  bool _isEnteringPipMode = false;

  // 标志位：_onPopInvokedWithResult 触发了 didPop=true 但 PiP 被其他视频/直播抢占，
  // 需要在 didPopNext 关闭其他 PiP 后重试启动
  bool _pipRetryPending = false;

  // One-shot bypass set by the manual PiP menu action.
  bool _manualPipRequested = false;
  Animation<double>? _pendingPipRouteAnimation;
  AnimationStatusListener? _pendingPipRouteListener;
  VoidCallback? _pendingPipStart;

  // 从 PiP 恢复时提前取出的 additional controllers（在 stopPip 清空前保存）
  dynamic _savedIntroControllerFromPip;
  VideoReplyController? _savedReplyControllerFromPip;

  // The destination player stays laid out but invisible until the overlay's
  // restore animation and page attachment handshake both complete.
  bool _pipRestoreInFlight = false;
  int _pipRestoreRectAttempts = 0;
  Timer? _pipRestoreFallbackTimer;
  bool _pipReturnPosterVisible = false;
  bool _pipReturnPosterFading = false;
  int _pipReturnPresentationGeneration = 0;
  PlPlayerController? _pipReturnPosterController;
  VideoController? _pipReturnPosterVideoController;
  int? _pipReturnPosterSourceGeneration;
  int? _pipReturnPosterCid;
  String? _pipReturnPosterCover;
  int? _pipReturnPosterSourceRevision;
  bool _pipReturnPosterWaiting = false;
  int? _pipReturnPosterRetirementScheduledFor;
  bool _needsExitCover() {
    if (!mounted || !_isPageOwner || videoDetailController.isFileSource) {
      return false;
    }
    // Once attached, the live page owns the manual, PiP and first-frame
    // presentations. A temporary loss of dimensions must not hide a frame.
    if (!videoDetailController.autoPlay || _pipReturnPosterVisible) {
      return false;
    }
    return !_allowPlayerMount ||
        !videoDetailController.videoState.value ||
        plPlayerController?.videoController == null;
  }

  Rect? _exitBounds() =>
      mounted && _isPageOwner ? _playerRect(relativeToPage: true) : null;
  final _pageRootKey = GlobalKey();

  void _ensureMobileObserverRegistered() {
    if (_mobileObserverRegistered) {
      return;
    }
    addObserverMobile(this);
    _mobileObserverRegistered = PlatformUtils.isMobile;
  }

  void _removeMobileObserver() {
    if (!_mobileObserverRegistered) {
      return;
    }
    removeObserverMobile(this);
    _mobileObserverRegistered = false;
  }

  // intro ctr
  late final CommonIntroController introController =
      videoDetailController.isFileSource
      ? localIntroController
      : videoDetailController.isUgc
      ? ugcIntroController
      : pgcIntroController;
  late final UgcIntroController ugcIntroController;
  late final PgcIntroController pgcIntroController;
  late final LocalIntroController localIntroController;

  void _logSponsorBlock(String message) {
    if (!kDebugMode) return;
    logger.i('[${videoDetailController.hashCode}] [SponsorBlock] $message');
  }

  bool get autoExitFullscreen =>
      videoDetailController.plPlayerController.autoExitFullscreen;

  bool get autoPlayEnable =>
      videoDetailController.plPlayerController.autoPlayEnable;

  bool get enableVerticalExpand =>
      videoDetailController.plPlayerController.enableVerticalExpand;

  bool get pipNoDanmaku =>
      videoDetailController.plPlayerController.pipNoDanmaku;

  bool isShowing = true;
  double? _lastPinnedHeight;
  final CompletedGateScheduler _completedGateScheduler =
      CompletedGateScheduler();
  bool _completedProgressSynced = false;

  bool get isFullScreen =>
      videoDetailController.plPlayerController.isFullScreen.value;

  bool get _canPopPage =>
      videoDetailController.canPopPage(isPortrait: isPortrait);

  bool get _isPageOwner => identical(videoDetailController.pageOwner, this);

  final _paneResizerKey = GlobalKey<VideoPaneResizerState>();

  bool get _isPageRatioEnabled =>
      _isPageOwner &&
      isShowing &&
      !isFullScreen &&
      !videoDetailController.plPlayerController.isPipMode &&
      !videoDetailController.plPlayerController.isDesktopPip;

  bool get _canAdjustPageRatio =>
      _isPageRatioEnabled && (_paneResizerKey.currentState?.canAdjust ?? false);

  void _showPageRatio() {
    if (_canAdjustPageRatio) {
      _paneResizerKey.currentState?.showRatioDialog();
    }
  }

  GlobalKey<T>? _ownedKey<T extends State<StatefulWidget>>(GlobalKey<T> key) =>
      _isPageOwner ? key : null;

  bool get _canPopVideoRouteWithoutFullScreenSettle {
    if (!_layoutReadyForRoutePop) {
      return true;
    }
    final controller = videoDetailController.plPlayerController;
    return !controller.controlsLock.value &&
        !controller.isFullScreen.value &&
        !controller.isPipMode &&
        !controller.isDesktopPip &&
        (videoDetailController.horizontalScreen || isPortrait);
  }

  bool get _allowVideoRoutePop =>
      !_fullScreenExitSettling && _canPopVideoRouteWithoutFullScreenSettle;

  void _syncAndroidPredictiveBack() {
    final canPop = _allowVideoRoutePop;
    if (canPopNotifier.value != canPop) {
      canPopNotifier.value = canPop;
    }
  }

  void _bindAndroidPredictiveBack(PlPlayerController controller) {
    if (identical(_predictiveBackController, controller)) {
      _syncAndroidPredictiveBack();
      return;
    }
    _disposeAndroidPredictiveBackWorkers();
    _predictiveBackController = controller;
    _lastObservedFullScreen = controller.isFullScreen.value;
    _predictiveBackWorkers
      ..add(
        ever<bool>(
          controller.controlsLock,
          (_) => _syncAndroidPredictiveBack(),
        ),
      )
      ..add(
        ever<bool>(
          controller.isEnteringFullScreen,
          _handleFullScreenEntryProcessingChanged,
        ),
      )
      ..add(
        ever<bool>(
          controller.isExitingFullScreen,
          _handleFullScreenExitProcessingChanged,
        ),
      )
      ..add(ever<bool>(controller.isFullScreen, _handleFullScreenChanged))
      ..add(
        ever<bool>(controller.isNativePip, _handleNativePipChanged),
      );
    _lastObservedNativePip = controller.isNativePip.value;
    _nativePipRestorePending = controller.isNativePip.value;
    if (_nativePipRestorePending) {
      _nativePipVideoController = controller.videoController;
      _nativePipSourceGeneration = controller.activeSourceGeneration;
    }
    _syncAndroidPredictiveBack();
  }

  void _disposeAndroidPredictiveBackWorkers() {
    for (final worker in _predictiveBackWorkers) {
      worker.dispose();
    }
    _predictiveBackWorkers.clear();
    _predictiveBackController = null;
    _clearPendingNativePipRestore();
    _lastObservedNativePip = null;
    _nativePipRestorePending = false;
    _lastObservedFullScreen = null;
  }

  void _handleNativePipChanged(bool isNativePip) {
    final wasNativePip = _lastObservedNativePip;
    _lastObservedNativePip = isNativePip;
    _syncAndroidPredictiveBack();
    if (isNativePip) {
      _paneResizerKey.currentState?.cancelEditing();
      _ensureMobileObserverRegistered();
      if (wasNativePip != true) {
        _nativePipRestorePending = true;
        final controller = _predictiveBackController;
        _nativePipVideoController = controller?.videoController;
        _nativePipSourceGeneration = controller?.activeSourceGeneration;
      }
    } else if (wasNativePip == true) {
      _ensureMobileObserverRegistered();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _tryRestoreAfterNativePip();
      });
    }
  }

  bool _isPipReturnSourceSnapshotCurrent(
    PlPlayerController controller,
    VideoController videoController,
    int sourceGeneration,
  ) =>
      mounted &&
      identical(plPlayerController, controller) &&
      identical(videoDetailController.plPlayerController, controller) &&
      identical(controller.videoController, videoController) &&
      controller.activeSourceGeneration == sourceGeneration &&
      controller.isSourceOwnerActive(videoDetailController) &&
      videoDetailController.isCurrentPlayerSource;

  bool _isPipReturnSourceCurrent(
    PlPlayerController controller,
    VideoController videoController,
    int sourceGeneration,
  ) =>
      _isPipReturnSourceSnapshotCurrent(
        controller,
        videoController,
        sourceGeneration,
      ) &&
      _isPageOwner &&
      isShowing;

  bool _hasReusablePipSurface(
    PlPlayerController controller,
    VideoController videoController,
  ) {
    final textureId = videoController.id.value;
    final state = videoController.player.state;
    return textureId != null &&
        textureId >= 0 &&
        state.width > 1 &&
        state.height > 1 &&
        controller.activeSourceGeneration != null &&
        controller.isSourceOwnerActive(videoDetailController);
  }

  void _clearPendingNativePipRestore() {
    _nativePipRestorePending = false;
    _nativePipVideoController = null;
    _nativePipSourceGeneration = null;
  }

  bool _isPipReturnPosterCurrent(int currentCid, int currentSourceRevision) {
    final controller = _pipReturnPosterController;
    final videoController = _pipReturnPosterVideoController;
    final sourceGeneration = _pipReturnPosterSourceGeneration;
    return _pipReturnPosterVisible &&
        controller != null &&
        videoController != null &&
        sourceGeneration != null &&
        _pipReturnPosterCid == currentCid &&
        _pipReturnPosterSourceRevision == currentSourceRevision &&
        _pipReturnPosterCover == videoDetailController.cover.value &&
        _isPipReturnSourceCurrent(
          controller,
          videoController,
          sourceGeneration,
        );
  }

  void _clearPipReturnPosterState() {
    _pipReturnPosterVisible = false;
    _pipReturnPosterFading = false;
    _pipReturnPosterController = null;
    _pipReturnPosterVideoController = null;
    _pipReturnPosterSourceGeneration = null;
    _pipReturnPosterCid = null;
    _pipReturnPosterCover = null;
    _pipReturnPosterSourceRevision = null;
    _pipReturnPosterWaiting = false;
    _pipReturnPosterRetirementScheduledFor = null;
  }

  void _restorePipReturnPresentation({
    required PlPlayerController controller,
    required VideoController videoController,
    required int sourceGeneration,
  }) {
    if (!_isPipReturnSourceCurrent(
      controller,
      videoController,
      sourceGeneration,
    )) {
      return;
    }

    _clearPendingNativePipRestore();
    ++_pipReturnPresentationGeneration;
    // A PiP return already has a decoded frame in the shared player. Reusing
    // the native surface keeps the frame continuous while the page expands.
    // The poster remains a fallback only when the decoder has no reusable
    // surface at all, such as a failed or interrupted PiP source.
    final keepPosterUntilSurfaceReady =
        !_hasReusablePipSurface(controller, videoController) &&
        videoDetailController.autoPlay &&
        videoDetailController.cover.value.isNotEmpty;
    _pipReturnPosterVisible = keepPosterUntilSurfaceReady;
    _pipReturnPosterFading = false;
    _pipReturnPosterController = keepPosterUntilSurfaceReady
        ? controller
        : null;
    _pipReturnPosterVideoController = keepPosterUntilSurfaceReady
        ? videoController
        : null;
    _pipReturnPosterSourceGeneration = keepPosterUntilSurfaceReady
        ? sourceGeneration
        : null;
    _pipReturnPosterCid = keepPosterUntilSurfaceReady
        ? videoDetailController.cid.value
        : null;
    _pipReturnPosterCover = keepPosterUntilSurfaceReady
        ? videoDetailController.cover.value
        : null;
    _pipReturnPosterSourceRevision = keepPosterUntilSurfaceReady
        ? controller.sourceRevision.value
        : null;
    videoDetailController.videoState.value = true;
    setState(() {});
    if (keepPosterUntilSurfaceReady) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _startPipReturnPosterFadeCheck();
      });
    }
  }

  void _schedulePipReturnPresentationRestore({
    required PlPlayerController controller,
    required VideoController videoController,
    required int sourceGeneration,
  }) {
    final generation = ++_pipReturnPresentationGeneration;
    unawaited(() async {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || generation != _pipReturnPresentationGeneration) {
        return;
      }
      if (!_isPipReturnSourceCurrent(
        controller,
        videoController,
        sourceGeneration,
      )) {
        return;
      }
      // A user may pause the player while the PiP route is being restored.
      // Restoring the page presentation must not implicitly resume playback.
      _restorePipReturnPresentation(
        controller: controller,
        videoController: videoController,
        sourceGeneration: sourceGeneration,
      );
    }());
  }

  void _tryRestoreAfterNativePip() {
    if (!_nativePipRestorePending || !mounted || !isShowing || !_isPageOwner) {
      return;
    }
    final controller = _predictiveBackController;
    final videoController = _nativePipVideoController;
    final sourceGeneration = _nativePipSourceGeneration;
    if (controller == null ||
        videoController == null ||
        sourceGeneration == null) {
      _clearPendingNativePipRestore();
      return;
    }
    if (!_isPipReturnSourceSnapshotCurrent(
      controller,
      videoController,
      sourceGeneration,
    )) {
      _clearPendingNativePipRestore();
      return;
    }
    if (!isShowing ||
        !_isPageOwner ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        controller.isPipMode) {
      return;
    }
    _restorePipReturnPresentation(
      controller: controller,
      videoController: videoController,
      sourceGeneration: sourceGeneration,
    );
  }

  Future<void> _waitForPipReturnSurface({
    required int presentationGeneration,
    required PlPlayerController controller,
    required VideoController videoController,
    required int sourceGeneration,
  }) async {
    bool isCurrent() =>
        presentationGeneration == _pipReturnPresentationGeneration &&
        _isPipReturnSourceCurrent(
          controller,
          videoController,
          sourceGeneration,
        );

    final playbackAdvanced =
        !controller.playerStatus.isPlaying ||
        await _waitForCurrentPlaybackAdvance(
          generation: presentationGeneration,
          session: widget.session,
          controller: controller,
          videoController: videoController,
          sourceGeneration: sourceGeneration,
          minimumAdvanceEvents: Platform.isAndroid ? 2 : 1,
          isStillCurrent: isCurrent,
        );
    final surfaceReady =
        playbackAdvanced &&
        await _waitForStableInitialVideoSurface(
          generation: presentationGeneration,
          session: widget.session,
          controller: controller,
          videoController: videoController,
          sourceGeneration: sourceGeneration,
          stableFrameCount: 3,
          isStillCurrent: isCurrent,
        );
    if (surfaceReady && isCurrent()) {
      setState(() => _pipReturnPosterFading = true);
    } else {
      _clearPipReturnPosterIfSourceChanged(
        presentationGeneration,
        controller,
        videoController,
        sourceGeneration,
      );
    }
  }

  void _startPipReturnPosterFadeCheck() {
    if (!_pipReturnPosterVisible || _pipReturnPosterFading || !mounted) {
      return;
    }
    if (_pipReturnPosterWaiting || _pipRestoreInFlight) {
      return;
    }
    final controller = _pipReturnPosterController;
    final videoController = _pipReturnPosterVideoController;
    final sourceGeneration = _pipReturnPosterSourceGeneration;
    final presentationGeneration = _pipReturnPresentationGeneration;
    if (controller == null ||
        videoController == null ||
        sourceGeneration == null ||
        !_isPipReturnPosterCurrent(
          videoDetailController.cid.value,
          controller.sourceRevision.value,
        )) {
      _retirePipReturnPoster(presentationGeneration);
      return;
    }
    _pipReturnPosterWaiting = true;
    unawaited(() async {
      try {
        await _waitForPipReturnSurface(
          presentationGeneration: presentationGeneration,
          controller: controller,
          videoController: videoController,
          sourceGeneration: sourceGeneration,
        );
      } finally {
        if (mounted &&
            presentationGeneration == _pipReturnPresentationGeneration) {
          _pipReturnPosterWaiting = false;
        }
      }
    }());
  }

  void _retirePipReturnPoster(int presentationGeneration) {
    if (!mounted ||
        presentationGeneration != _pipReturnPresentationGeneration ||
        !_pipReturnPosterVisible) {
      return;
    }
    setState(() {
      _pipReturnPresentationGeneration++;
      _clearPipReturnPosterState();
    });
  }

  void _schedulePipReturnPosterRetirement(
    int presentationGeneration,
    int currentCid,
    int currentSourceRevision,
  ) {
    if (_pipReturnPosterRetirementScheduledFor == presentationGeneration) {
      return;
    }
    _pipReturnPosterRetirementScheduledFor = presentationGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pipReturnPosterRetirementScheduledFor == presentationGeneration) {
        _pipReturnPosterRetirementScheduledFor = null;
      }
      if (!mounted ||
          presentationGeneration != _pipReturnPresentationGeneration ||
          _isPipReturnPosterCurrent(currentCid, currentSourceRevision)) {
        return;
      }
      _retirePipReturnPoster(presentationGeneration);
    });
  }

  void _clearPipReturnPosterIfSourceChanged(
    int presentationGeneration,
    PlPlayerController controller,
    VideoController videoController,
    int sourceGeneration,
  ) {
    if (!mounted ||
        presentationGeneration != _pipReturnPresentationGeneration ||
        _isPipReturnSourceSnapshotCurrent(
          controller,
          videoController,
          sourceGeneration,
        )) {
      return;
    }
    setState(_clearPipReturnPosterState);
  }

  void _finishPipReturnPosterFade(
    int presentationGeneration,
    int currentCid,
    int currentSourceRevision,
  ) {
    if (!mounted ||
        presentationGeneration != _pipReturnPresentationGeneration ||
        !_pipReturnPosterVisible ||
        !_pipReturnPosterFading) {
      return;
    }
    if (!_isPipReturnPosterCurrent(currentCid, currentSourceRevision)) {
      _retirePipReturnPoster(presentationGeneration);
      return;
    }
    setState(_clearPipReturnPosterState);
  }

  void _handleFullScreenEntryProcessingChanged(bool isEntering) {
    if (isEntering) {
      _cancelFullScreenExitSettle(clearPendingPop: true);
    }
  }

  void _handleFullScreenExitProcessingChanged(bool isExiting) {
    if (!isExiting ||
        _predictiveBackController?.isFullScreen.value != true ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _beginFullScreenExitSettle(awaitStateChange: true);
  }

  double? _beforeFullScreenOffset;

  void _restoreHeaderOffset() {
    final offset = _beforeFullScreenOffset;
    _beforeFullScreenOffset = null;
    if (offset == null || !_isPageOwner || isFullScreen || !isPortrait) return;
    final positions = videoDetailController.scrollCtr.positions;
    if (positions.length != 1) return;
    final position = positions.single;
    if (!position.hasContentDimensions || position.isScrollingNotifier.value) {
      return;
    }
    final target = offset
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((position.pixels - target).abs() > 0.5) position.jumpTo(target);
  }

  void _handleFullScreenChanged(bool isFullScreen) {
    final wasFullScreen = _lastObservedFullScreen;
    _lastObservedFullScreen = isFullScreen;
    if (isFullScreen) {
      final positions = videoDetailController.scrollCtr.positions;
      _beforeFullScreenOffset =
          _isPageOwner &&
              isPortrait &&
              positions.length == 1 &&
              positions.single.hasPixels
          ? positions.single.pixels
          : null;
      _paneResizerKey.currentState?.cancelEditing();
      _cancelFullScreenExitSettle(clearPendingPop: true);
    } else if (wasFullScreen == true &&
        ModalRoute.of(context)?.isCurrent == true) {
      if (_fullScreenExitSettling) {
        _startFullScreenExitSettleChecks();
      } else {
        _beginFullScreenExitSettle(awaitStateChange: false);
      }
    } else {
      _syncAndroidPredictiveBack();
    }
  }

  void _beginFullScreenExitSettle({required bool awaitStateChange}) {
    if (_fullScreenExitSettling) {
      if (!awaitStateChange) {
        _startFullScreenExitSettleChecks();
      }
      return;
    }
    final generation = ++_fullScreenExitSettleGeneration;
    _fullScreenExitSettling = true;
    _fullScreenExitAwaitingStateChange = awaitStateChange;
    _fullScreenExitSettleTracker.reset();
    _syncAndroidPredictiveBack();
    if (!awaitStateChange) {
      _startFullScreenExitSettleChecks(generation: generation);
    }
  }

  void _startFullScreenExitSettleChecks({int? generation}) {
    if (!_fullScreenExitSettling) {
      return;
    }
    _fullScreenExitAwaitingStateChange = false;
    _fullScreenExitSettleTracker.reset();
    _fullScreenExitSettleTimer?.cancel();
    final activeGeneration = generation ?? _fullScreenExitSettleGeneration;
    _fullScreenExitSettleTimer = Timer(
      _fullScreenExitSettleTimeout,
      () => _finishFullScreenExitSettle(activeGeneration),
    );
    _scheduleFullScreenExitSettleCheck(activeGeneration);
  }

  void _scheduleFullScreenExitSettleCheck(int generation) {
    if (_fullScreenExitSettleCheckScheduledGeneration == generation) {
      return;
    }
    _fullScreenExitSettleCheckScheduledGeneration = generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_fullScreenExitSettleCheckScheduledGeneration == generation) {
        _fullScreenExitSettleCheckScheduledGeneration = null;
      }
      if (!mounted ||
          !_fullScreenExitSettling ||
          _fullScreenExitAwaitingStateChange ||
          generation != _fullScreenExitSettleGeneration) {
        return;
      }
      final mediaQuery = MediaQuery.of(context);
      final signature = Object.hash(
        mediaQuery.size,
        mediaQuery.padding,
        mediaQuery.viewPadding,
        mediaQuery.viewInsets,
        mediaQuery.devicePixelRatio,
      );
      final controller = videoDetailController.plPlayerController;
      final targetLayoutReady =
          _layoutReadyForRoutePop &&
          (!controller.fullScreenExitRequiresPortrait ||
              (isPortrait && mediaQuery.orientation == .portrait));
      if (_fullScreenExitSettleTracker.observe(
        layoutSignature: signature,
        targetLayoutReady: targetLayoutReady,
      )) {
        _finishFullScreenExitSettle(generation);
        return;
      }
      if (targetLayoutReady) {
        _scheduleFullScreenExitSettleCheck(generation);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _finishFullScreenExitSettle(int generation) {
    if (!mounted ||
        !_fullScreenExitSettling ||
        generation != _fullScreenExitSettleGeneration) {
      return;
    }
    _fullScreenExitSettleTimer?.cancel();
    _fullScreenExitSettleTimer = null;
    _fullScreenExitSettling = false;
    _fullScreenExitAwaitingStateChange = false;
    _fullScreenExitSettleTracker.reset();
    _syncAndroidPredictiveBack();
    final shouldPop =
        _pendingPopAfterFullScreenExit &&
        _canPopVideoRouteWithoutFullScreenSettle &&
        ModalRoute.of(context)?.isCurrent == true;
    _pendingPopAfterFullScreenExit = false;
    if (shouldPop) {
      _beforeFullScreenOffset = null;
      _popVideoRoute();
    } else {
      _restoreHeaderOffset();
    }
  }

  void _cancelFullScreenExitSettle({required bool clearPendingPop}) {
    _fullScreenExitSettleGeneration++;
    _fullScreenExitSettleTimer?.cancel();
    _fullScreenExitSettleTimer = null;
    _fullScreenExitSettling = false;
    _fullScreenExitAwaitingStateChange = false;
    _fullScreenExitSettleTracker.reset();
    if (clearPendingPop) {
      _pendingPopAfterFullScreenExit = false;
    }
    _syncAndroidPredictiveBack();
  }

  void _disposeTabControllerAfterBuild(TabController controller) {
    if (!_pendingTabControllerDisposals.add(controller)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingTabControllerDisposals.remove(controller);
      if (controller.animation != null) {
        controller.dispose();
      }
    });
  }

  void _disposeTabControllers() {
    for (final controller in _pendingTabControllerDisposals) {
      if (controller.animation != null) {
        controller.dispose();
      }
    }
    _pendingTabControllerDisposals.clear();
    final controller = videoDetailController.tabCtr;
    if (controller.animation != null) {
      controller.dispose();
    }
  }

  bool get _shouldShowSeasonPanel {
    if (videoDetailController.isFileSource ||
        isPortrait ||
        !videoDetailController.plPlayerController.horizontalSeasonPanel) {
      return false;
    }
    if (videoDetailController.isUgc) {
      final videoDetail = ugcIntroController.videoDetail.value;
      return videoDetail.ugcSeason != null ||
          ((videoDetail.pages?.length ?? 0) > 1);
    }
    return !videoDetailController.isUgc &&
        pgcIntroController.pgcItem.hasEpisodes;
  }

  void _resetEnteringPipFlags() {
    _isEnteringPipMode = false;
    videoDetailController.isEnteringPip = false;
    if (videoDetailController.showReply) {
      _videoReplyController.isEnteringPip = false;
    }
    if (videoDetailController.isFileSource) {
      localIntroController.isEnteringPip = false;
    } else if (videoDetailController.isUgc) {
      ugcIntroController.isEnteringPip = false;
    } else {
      pgcIntroController.isEnteringPip = false;
    }
  }

  final videoReplyPanelKey = GlobalKey();
  final videoRelatedKey = GlobalKey();
  final videoIntroKey = GlobalKey();

  /// 播放器键盘焦点：点/悬停视频区、切换 tab 时抢回，方向键恢复音量控制
  final playerFocusNode = FocusNode();

  Rect? _playerRect({bool relativeToPage = false}) {
    final renderObject = videoDetailController.videoPlayerKey.currentContext
        ?.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize ||
        renderObject.size.isEmpty) {
      return null;
    }
    if (!relativeToPage) {
      return renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }

    final pageRenderObject = _pageRootKey.currentContext?.findRenderObject();
    if (pageRenderObject is! RenderBox || !pageRenderObject.attached) {
      return null;
    }
    return renderObject.localToGlobal(Offset.zero, ancestor: pageRenderObject) &
        renderObject.size;
  }

  void _schedulePipRestoreAttach() {
    _pipRestoreRectAttempts = 0;
    _pipRestoreFallbackTimer?.cancel();
    _pipRestoreFallbackTimer = Timer(const Duration(milliseconds: 2300), () {
      if (!mounted || !_pipRestoreInFlight) return;
      // PipTransitionCoordinator uses a two-second restore handshake. Reveal
      // the page even if an overlay callback is lost during route teardown.
      setState(() => _pipRestoreInFlight = false);
      _resetEnteringPipFlags();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _startPipReturnPosterFadeCheck();
      });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _attachPipRestore());
  }

  void _attachPipRestore() {
    if (!mounted || !_pipRestoreInFlight) return;

    final targetRect = _playerRect(relativeToPage: true);
    if (targetRect == null && _pipRestoreRectAttempts++ < 10) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _attachPipRestore());
      return;
    }

    PipOverlayService.transition.attachRestorePage(
      targetRect: targetRect,
      onCompleted: () {
        _pipRestoreFallbackTimer?.cancel();
        _pipRestoreFallbackTimer = null;
        if (!mounted) {
          _pipRestoreInFlight = false;
          return;
        }
        setState(() => _pipRestoreInFlight = false);
        plPlayerController?.controls = false;
        _resetEnteringPipFlags();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _startPipReturnPosterFadeCheck();
        });
      },
    );
  }

  @override
  void initState() {
    super.initState();
    VideoStackManager.increment(); // 追踪视频页面层级
    final String? targetContextKey = PipOverlayService.contextKeyFromArgs(
      _videoArgs,
    );

    // 如果有直播间 PiP 在运行，关闭它（采用非销毁式，避免干扰视频播放器单例）
    if (LivePipOverlayService.isInPipMode && !_fromPip) {
      final savedLive =
          LivePipOverlayService.getSavedController<LiveRoomController>();
      LivePipOverlayService.cleanupSavedController();
      LivePipOverlayService.stopLivePip(callOnClose: false);
      savedLive?.plPlayerController.pause();
    }

    PlPlayerController.setPlayCallBack(playCallBack);

    // 如果从 PiP 返回，尝试恢复保存的控制器
    if (_fromPip && PipOverlayService.isInPipMode) {
      final savedController =
          PipOverlayService.getSavedController<VideoDetailController>();
      if (savedController != null) {
        // 必须在 stopPip 之前取出所有 additional controllers，
        // 因为 stopPip 会调用 _savedControllers.clear() 清空缓存
        final savedReplyControllerFromPip =
            PipOverlayService.getAdditionalController<VideoReplyController>(
              'reply',
            );
        final savedIntroControllerFromPip =
            PipOverlayService.getAdditionalController('intro');

        // 直接使用保存的控制器
        videoDetailController = savedController;
        videoDetailController.isEnteringPip = false; // 重置标志
        videoDetailController.$reopenLifeCycle(); // 重置 isClosed
        Get.put(savedController, tag: heroTag);

        if (PipOverlayService.transition.phase == PipPhase.restoring &&
            targetContextKey != null &&
            targetContextKey == PipOverlayService.savedVideoContextKey) {
          _pipRestoreInFlight = true;
          _schedulePipRestoreAttach();
        } else {
          PipOverlayService.stopPip(
            callOnClose: false,
            immediate: true,
            targetContextKey: targetContextKey,
          );
        }

        // 将提前取出的 additional controllers 存回局部变量供后续使用
        _savedReplyControllerFromPip = savedReplyControllerFromPip;
        _savedIntroControllerFromPip = savedIntroControllerFromPip;
        _logSponsorBlock(
          'Restored controller from PiP, hashCode: ${savedController.hashCode}, segmentList.length: ${savedController.segmentList.length}',
        );

        // 强制刷新 UI 状态
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _logSponsorBlock('Refreshing videoState and cid after return');
          videoDetailController.videoState.refresh();
          videoDetailController.cid.refresh();
          videoDetailController.update();
        });
      } else {
        // 没有保存的控制器，创建新的
        PipOverlayService.stopPip(
          callOnClose: false,
          immediate: true,
          targetContextKey: targetContextKey,
        );
        videoDetailController = Get.put(VideoDetailController(), tag: heroTag);
      }
    } else {
      // 非 PiP 返回，正常流程（包括原页面还留在栈中或由于某些原因被销毁重构）
      if (PipOverlayService.isInPipMode) {
        // 关闭小窗，释放旧页面 owner（清媒体会话、dispose 播放器，
        // 从列表点击视频应该停止旧的播放）
        final savedController =
            PipOverlayService.getSavedController<VideoDetailController>();
        final fromVideoPage =
            VideoStackManager.getCount() > 1 ||
            PipOverlayService.isVideoLikeRoute(Get.previousRoute);
        final savedWasPlaying =
            fromVideoPage &&
            (savedController?.plPlayerController.playerStatus.isPlaying ??
                false);
        if (savedWasPlaying) {
          savedController!.playerStatus = PlayerStatus.playing;
        }
        PipOverlayService.stopPip(
          callOnClose: false,
          immediate: true,
          targetContextKey: targetContextKey,
          releaseSavedOwner: true,
          // 旧视频页仍在栈内（链式进入新视频）时只暂停不 dispose，
          // 保留播放器实例与计数供返回时恢复
          disposeSavedOwnerPlayer: !fromVideoPage,
        );
      }
      videoDetailController = Get.put(VideoDetailController(), tag: heroTag);
    }
    _hasVideoDetailController = true;

    if (videoDetailController.removeSafeArea) {
      hideSystemBar();
    }

    if (videoDetailController.showReply) {
      // 尝试从 PiP 恢复 ReplyController
      // 注意：_savedReplyControllerFromPip 在 stopPip 之前已提前取出
      final savedReplyController =
          _savedReplyControllerFromPip ??
          (_fromPip
              ? PipOverlayService.getAdditionalController<VideoReplyController>(
                  'reply',
                )
              : null);
      if (savedReplyController != null) {
        _videoReplyController = savedReplyController;
        _videoReplyController.isEnteringPip = false; // 重置标志
        _videoReplyController.$reopenLifeCycle();
        Get.put(savedReplyController, tag: heroTag);
        _logSponsorBlock('Restored VideoReplyController from PiP');
      } else {
        _videoReplyController = Get.put(
          VideoReplyController(
            aid: videoDetailController.aid,
            videoType: videoDetailController.videoType,
            heroTag: heroTag,
          ),
          tag: heroTag,
        );
      }
    }

    // 尝试从 PiP 恢复 IntroController
    // 注意：_savedIntroControllerFromPip 在 stopPip 之前已提前取出
    final savedIntroController =
        _savedIntroControllerFromPip ??
        (_fromPip ? PipOverlayService.getAdditionalController('intro') : null);

    if (videoDetailController.isFileSource) {
      if (savedIntroController != null &&
          savedIntroController is LocalIntroController) {
        localIntroController = savedIntroController;
        localIntroController.isEnteringPip = false; // 重置标志
        localIntroController.$reopenLifeCycle();
        Get.put(localIntroController, tag: heroTag);
        _logSponsorBlock('Restored LocalIntroController from PiP');
      } else {
        localIntroController = Get.put(LocalIntroController(), tag: heroTag);
      }
    } else if (videoDetailController.isUgc) {
      if (savedIntroController != null &&
          savedIntroController is UgcIntroController) {
        ugcIntroController = savedIntroController;
        ugcIntroController.isEnteringPip = false; // 重置标志
        ugcIntroController.$reopenLifeCycle();
        Get.put(ugcIntroController, tag: heroTag);
        ugcIntroController.resumeAfterPip();
        _logSponsorBlock(
          'Restored UgcIntroController from PiP, videoDetail.bvid: ${ugcIntroController.videoDetail.value.bvid}',
        );
      } else {
        ugcIntroController = Get.put(
          UgcIntroController(
            initialVideoIntro: widget.session?.takeInitialIntro(),
          ),
          tag: heroTag,
        );
      }
    } else {
      if (savedIntroController != null &&
          savedIntroController is PgcIntroController) {
        pgcIntroController = savedIntroController;
        // 重置 PiP 标志并恢复控制器生命周期。
        pgcIntroController
          ..isEnteringPip = false
          ..$reopenLifeCycle()
          ..startTimer();
        Get.put(pgcIntroController, tag: heroTag);
        _logSponsorBlock('Restored PgcIntroController from PiP');
      } else {
        pgcIntroController = Get.put(PgcIntroController(), tag: heroTag);
      }
    }

    if (videoDetailController.isUgc &&
        videoDetailController.showRelatedVideo &&
        !Get.isRegistered<RelatedController>(tag: heroTag)) {
      Get.put(
        RelatedController(
          bvid: videoDetailController.bvid,
          initialRelated: widget.session?.takeInitialRelated(),
        ),
        tag: heroTag,
      );
    }

    // AI chat controller - create if not already registered (PiP reuse)
    if (!Get.isRegistered<AiChatController>(tag: heroTag)) {
      Get.put(AiChatController(heroTag: heroTag), tag: heroTag);
    }

    videoDetailController.onRequestInAppPip = _enterInAppPipManually;
    videoDetailController.pageOwner = this;

    _pipExitIntentProvider = _canUseInAppPipExit;
    _videoArgs[videoDetailNeedsCoverKey] = _needsExitCover;
    _videoArgs[videoDetailPlayerBoundsKey] = _exitBounds;
    _videoArgs[videoDetailPipExitIntentKey] = _pipExitIntentProvider;

    if (_fromPip) {
      _allowPlayerMount = true;
      _initialHeroTransitionCompleted = true;
      _initialVideoSourceReady = true;
      _initialPlayerStarted = true;

      plPlayerController = videoDetailController.plPlayerController;
      final pipVideoController = plPlayerController!.videoController;
      final pipSourceGeneration = plPlayerController!.activeSourceGeneration;

      // 重新创建 TabController，因为旧的 vsync (State) 已经失效
      final List<String> initialTabs = [
        videoDetailController.isFileSource ? '离线视频' : '简介',
        if (videoDetailController.showReply) '评论',
      ];
      videoDetailController.tabCtr = TabController(
        vsync: videoDetailController,
        length: initialTabs.length,
        initialIndex: videoDetailController.tabCtr.index.clamp(
          0,
          initialTabs.length - 1,
        ),
      );

      _bindPlayerListeners();

      if (plPlayerController!.isFullScreen.value) {
        plPlayerController!.triggerFullScreen(status: false);
      }
      plPlayerController!.controls = false;

      _logSponsorBlock(
        'Returning from PiP, segmentList.length: ${videoDetailController.segmentList.length}',
      );
      _logSponsorBlock(
        'videoDetailController status: videoState=${videoDetailController.videoState.value}, isClosed=${videoDetailController.isClosed}',
      );

      // 立即调用 setState 触发 build
      if (mounted) {
        setState(() {});
      }

      // 然后在下一帧刷新所有 observable
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        _logSponsorBlock('First postFrameCallback executing');

        videoDetailController.videoState.value = true;
        videoDetailController.videoState.refresh();
        if (pipVideoController != null &&
            pipSourceGeneration != null &&
            _isPipReturnSourceCurrent(
              plPlayerController!,
              pipVideoController,
              pipSourceGeneration,
            )) {
          _schedulePipReturnPresentationRestore(
            controller: plPlayerController!,
            videoController: pipVideoController,
            sourceGeneration: pipSourceGeneration,
          );
        }
        videoDetailController.cid.refresh();
        videoDetailController.cover.refresh();

        // 确保 IntroController 的数据被 UI 识别
        if (videoDetailController.isUgc &&
            savedIntroController is UgcIntroController) {
          _logSponsorBlock(
            'UgcIntroController status: ${savedIntroController.status.value}, videoDetail items: ${savedIntroController.videoDetail.value.pages?.length}',
          );
          savedIntroController.videoDetail.refresh();
          savedIntroController.status.refresh();
          savedIntroController.update();
        } else if (videoDetailController.isFileSource &&
            savedIntroController is LocalIntroController) {
          savedIntroController.videoDetail.refresh();
          savedIntroController.update();
        } else if (!videoDetailController.isUgc &&
            !videoDetailController.isFileSource &&
            savedIntroController is PgcIntroController) {
          savedIntroController.videoDetail.refresh();
          savedIntroController.update();
        } else if (videoDetailController.isFileSource &&
            savedIntroController is LocalIntroController) {
          savedIntroController.videoDetail.refresh();
          savedIntroController.update();
        }

        // 同样刷新 ReplyController
        if (videoDetailController.showReply) {
          try {
            Get.find<VideoReplyController>(tag: heroTag).update();
            _logSponsorBlock('Forced UI refresh for VideoReplyController');
          } catch (e) {
            _logSponsorBlock('Failed to refresh VideoReplyController: $e');
          }
        }

        // 强制 VideoDetailController 也更新
        videoDetailController.update();

        // 再次触发 setState 确保本组件重绘
        if (mounted) setState(() {});

        _logSponsorBlock('Completed postFrameCallback UI refresh');
      });

      // 确保 SponsorBlock 监听器正常工作
      // 从 PiP 返回时，必须重新创建 positionSubscription，因为是新页面实例
      if (videoDetailController.shouldRestoreSkipListener) {
        _logSponsorBlock(
          'Re-creating position subscription for new page instance',
        );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            videoDetailController.initSkip();
            _logSponsorBlock(
              'Re-initialized SponsorBlock after PiP return, segmentList.length: ${videoDetailController.segmentList.length}',
            );
          }
        });
      }
    } else {
      videoSourceInit();
    }

    _ensureMobileObserverRegistered();
  }

  // 获取视频资源，初始化播放器
  void videoSourceInit() {
    if (_shouldDeferInitialPlayerMount) {
      if (videoDetailController.isFileSource) {
        _initialVideoSourceReady = true;
      } else {
        unawaited(
          videoDetailController
              .queryVideoUrl(
                autoFullScreenFlag: false,
                reinitializePlayer: false,
                isInitialPageLoad: true,
              )
              .whenComplete(() {
                if (!mounted) return;
                _initialVideoSourceReady = true;
                _prewarmInitialPlayerDuringHero();
                _startInitialPlayerWhenReady();
              }),
        );
      }
      _startInitialPlayerWhenReady();
      return;
    }

    _allowPlayerMount = true;
    _initialHeroTransitionCompleted = true;
    _initialVideoSourceReady = true;
    videoDetailController.queryVideoUrl(
      autoFullScreenFlag: true,
      isInitialPageLoad: true,
    );
    if (videoDetailController.autoPlay) {
      plPlayerController = videoDetailController.plPlayerController;
      _bindPlayerListeners();
    }
  }

  bool get _shouldDeferInitialPlayerMount =>
      !_fromPip && !videoDetailController.plPlayerController.isPipMode;

  void _attachInitialRouteAnimation() {
    if (_initialHeroTransitionCompleted || _initialRouteAnimation != null) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route?.offstage == true) {
      if (!_initialRouteAnimationAttachScheduled) {
        _initialRouteAnimationAttachScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _initialRouteAnimationAttachScheduled = false;
          if (mounted) {
            _attachInitialRouteAnimation();
          }
        });
      }
      return;
    }
    final animation = route?.animation;
    if (animation == null ||
        animation.status == AnimationStatus.completed ||
        animation.value >= 1) {
      _markInitialHeroTransitionCompleted();
      return;
    }
    _initialRouteAnimation = animation;
    animation.addStatusListener(_handleInitialRouteAnimationStatus);
  }

  void _handleInitialRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _markInitialHeroTransitionCompleted();
    }
  }

  void _markInitialHeroTransitionCompleted() {
    if (_initialHeroTransitionCompleted) {
      return;
    }
    _initialRouteAnimation?.removeStatusListener(
      _handleInitialRouteAnimationStatus,
    );
    _initialRouteAnimation = null;
    _initialHeroTransitionCompleted = true;
    _startInitialPlayerWhenReady();
  }

  void _prewarmInitialPlayerDuringHero() {
    final detail = videoDetailController;
    final player = detail.plPlayerController;
    final route = ModalRoute.of(context);
    if (_initialHeroTransitionCompleted ||
        _initialPlayerStarted ||
        _initialPlayerPrewarm != null ||
        !detail.autoPlay ||
        detail.isFileSource ||
        player.isPipMode ||
        player.activeSourceGeneration != null ||
        route == null ||
        !route.isCurrent ||
        route.animation?.status != AnimationStatus.forward ||
        detail.videoUrl == null ||
        detail.audioUrl == null) {
      return;
    }
    final video = detail.videoUrl;
    final audio = detail.audioUrl;
    final cid = detail.cid.value;
    bool current() =>
        mounted &&
        !detail.isClosed &&
        route.isCurrent &&
        identical(detail, videoDetailController) &&
        detail.autoPlay &&
        !detail.plPlayerController.isPipMode &&
        detail.cid.value == cid &&
        detail.videoUrl == video &&
        detail.audioUrl == audio;
    _prewarmBaseline = _captureInitialVideoSourceBaseline();
    _prewarmCurrent = current;
    _initialPlayerPrewarm = _openPaused(detail, current);
  }

  Future<int?> _openPaused(
    VideoDetailController detail,
    bool Function() current,
  ) async {
    int? opened;
    try {
      await detail.playerInit(
        autoplay: false,
        isCurrentQuery: current,
        onSourceReady: (generation) => opened = generation,
      );
    } catch (error) {
      PlayerDiagnostics.record('paused open failed: ${error.runtimeType}');
    }
    return opened;
  }

  void _startInitialPlayerWhenReady() {
    if (!_initialHeroTransitionCompleted) {
      return;
    }
    if (!_allowPlayerMount && mounted) {
      setState(() {
        _allowPlayerMount = true;
      });
    } else {
      _allowPlayerMount = true;
    }
    _scheduleInitialLayoutReady();
    if (!videoDetailController.autoPlay ||
        _initialPlayerStarted ||
        !_initialVideoSourceReady) {
      return;
    }
    _initialPlayerStarted = true;
    plPlayerController = videoDetailController.plPlayerController;
    _bindPlayerListeners();
    unawaited(
      _startInitialPlayerAndReportVisual(
        ++_initialVisualReadyGeneration,
        sourceBaseline: _prewarmBaseline,
      ),
    );
  }

  void _scheduleInitialLayoutReady() {
    final session = widget.session;
    if (_initialLayoutReadyScheduled ||
        widget.onInitialLayoutReady == null ||
        session == null) {
      return;
    }
    _initialLayoutReadyScheduled = true;
    unawaited(_reportInitialLayoutReady(session));
  }

  Future<void> _reportInitialLayoutReady(VideoDetailSession session) async {
    // _allowPlayerMount may have changed the layout in the preceding setState.
    // Wait an additional frame so the route never releases its cover against a
    // still-empty detail subtree.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        _initialLayoutReadyReported ||
        !identical(widget.session, session)) {
      return;
    }
    // This confirms the mounted route layout, not the active media source.
    // A chained source switch may change the session content key before these
    // frames complete, but it must not discard this one-shot route callback.
    _initialLayoutReadyReported = true;
    widget.onInitialLayoutReady!(session);
  }

  Future<void> _startInitialPlayerAndReportVisual(
    int generation, {
    bool initializePlayer = true,
    _InitialVideoSourceBaseline? sourceBaseline,
  }) async {
    final visualStopwatch = Stopwatch()..start();
    final callback = widget.onInitialVisualReady;
    final session = widget.session;
    final baseline = sourceBaseline ?? _captureInitialVideoSourceBaseline();
    final initialVideoController = baseline.videoController;
    final initialSourceGeneration = baseline.sourceGeneration;
    if (!_isInitialPlayerStartCurrent(generation)) {
      return;
    }

    if (initializePlayer) {
      final prewarm = _initialPlayerPrewarm;
      if (prewarm != null) {
        final current = _prewarmCurrent!;
        _initialPlayerPrewarm = null;
        _prewarmBaseline = null;
        _prewarmCurrent = null;
        final opened = await prewarm;
        if (!_isInitialPlayerStartCurrent(generation) || !current()) return;
        final controller = videoDetailController.plPlayerController;
        if (opened != null) {
          if (controller.activeSourceGeneration != opened ||
              !controller.isSourceOwnerActive(videoDetailController)) {
            return;
          }
          await controller.play();
        } else if (controller.activeSourceGeneration == null) {
          await videoDetailController.playerInit(
            autoplay: true,
            isCurrentQuery: current,
          );
        } else {
          return;
        }
      } else if (videoDetailController.isFileSource) {
        await videoDetailController.queryVideoUrl(autoFullScreenFlag: false);
      } else {
        if (videoDetailController.videoUrl == null ||
            videoDetailController.audioUrl == null) {
          return;
        }
        await videoDetailController.playerInit(
          autoplay: true,
          // Orientation/window changes are performed after the first frame,
          // while the route's opaque handoff cover is still active.
          autoFullScreenFlag: false,
        );
      }
    }

    if (callback == null || !_canReportInitialVisual(generation, session)) {
      return;
    }
    final currentController = videoDetailController.plPlayerController;
    final currentVideoController = currentController.videoController;
    final sourceGeneration = currentController.activeSourceGeneration;
    if (currentVideoController == null ||
        sourceGeneration == null ||
        !currentController.isSourceOwnerActive(videoDetailController)) {
      return;
    }
    if (PlatformUtils.isDesktop && !currentController.controlsLock.value) {
      // The route's handoff cover is non-interactive and may remain briefly
      // above the player while the native surface settles. Keep the desktop
      // controls ready before that cover fades so hit targets and visuals do
      // not diverge.
      currentController.controls = true;
    }
    var validatedVideoController = currentVideoController;

    // media-kit's first-frame Future is one-shot per VideoController. Identity
    // plus source generation, rather than the Future's timing, determines
    // whether that signal belongs to the current source.
    final reusedForNewSource =
        identical(currentVideoController, initialVideoController) &&
        sourceGeneration != initialSourceGeneration;
    final usesPlaybackProgress = videoDetailInitialSurfaceUsesPlaybackProgress(
      isDesktop: PlatformUtils.isDesktop,
      reusesVideoController: reusedForNewSource,
    );
    if (usesPlaybackProgress) {
      if (!await _waitForCurrentPlaybackAdvance(
        generation: generation,
        session: session,
        controller: currentController,
        videoController: currentVideoController,
        sourceGeneration: sourceGeneration,
        minimumAdvanceEvents: Platform.isAndroid ? 2 : 1,
      )) {
        return;
      }
    } else {
      final firstFrameSignalReady = await _waitForInitialFirstFrameSignal(
        currentVideoController.waitUntilFirstFrameRendered,
      );
      // Do not infer a rendered frame from metadata/geometry for a fresh
      // surface. The route-level hard timeout remains the final fallback.
      if (!firstFrameSignalReady) {
        PlayerDiagnostics.record(
          'initial decoded frame not ready after ${visualStopwatch.elapsedMilliseconds}ms',
        );
        return;
      }
    }
    PlayerDiagnostics.record(
      'initial decoded frame ready after ${visualStopwatch.elapsedMilliseconds}ms',
    );
    if (!_isInitialVisualSourceCurrent(
      generation,
      session,
      currentController,
      currentVideoController,
      sourceGeneration,
    )) {
      return;
    }

    // A native first-frame signal or post-active playback advance is enough
    // to release the initial cover once the native surface is usable. Later
    // geometry changes remain guarded by the player surface gate.
    if (!await _waitForStableInitialVideoSurface(
      generation: generation,
      session: session,
      controller: currentController,
      videoController: currentVideoController,
      sourceGeneration: sourceGeneration,
    )) {
      PlayerDiagnostics.record(
        'initial surface not ready after ${visualStopwatch.elapsedMilliseconds}ms',
      );
      return;
    }
    PlayerDiagnostics.record(
      'initial video surface ready after ${visualStopwatch.elapsedMilliseconds}ms',
    );
    if (currentController.autoEnterFullScreen &&
        !currentController.isFullScreen.value) {
      // Re-check immediately before the platform side effect. The surface
      // probe performs asynchronous subscription cleanup, during which the
      // page or shared player can be replaced.
      if (!_isInitialVisualSourceCurrent(
        generation,
        session,
        currentController,
        currentVideoController,
        sourceGeneration,
      )) {
        return;
      }
      if (!mounted) {
        return;
      }
      final metricsGeneration = _viewMetricsGeneration;
      final viewportSize = MediaQuery.sizeOf(context);
      final playerRect = _playerRect();
      try {
        await currentController.triggerFullScreen(
          status: true,
          isManualFS: false,
        );
      } catch (_) {
        // A platform may reject a late orientation request. The player frame
        // is still a valid handoff surface, so continue without fullscreen.
      }
      final postFullscreenVideoController = currentController.videoController;
      if (postFullscreenVideoController == null ||
          !_isInitialVisualSourceCurrent(
            generation,
            session,
            currentController,
            postFullscreenVideoController,
            sourceGeneration,
          )) {
        return;
      }
      if (!identical(postFullscreenVideoController, currentVideoController)) {
        final usesPlaybackProgress =
            videoDetailInitialSurfaceUsesPlaybackProgress(
              isDesktop: PlatformUtils.isDesktop,
              reusesVideoController: false,
            );
        if (usesPlaybackProgress) {
          if (!await _waitForCurrentPlaybackAdvance(
            generation: generation,
            session: session,
            controller: currentController,
            videoController: postFullscreenVideoController,
            sourceGeneration: sourceGeneration,
          )) {
            return;
          }
        } else {
          final firstFrameSignalReady = await _waitForInitialFirstFrameSignal(
            postFullscreenVideoController.waitUntilFirstFrameRendered,
          );
          if (!firstFrameSignalReady) {
            return;
          }
        }
      }
      if (!await _waitForFullscreenLayout(
        generation: generation,
        session: session,
        controller: currentController,
        videoController: postFullscreenVideoController,
        sourceGeneration: sourceGeneration,
        previousMetricsGeneration: metricsGeneration,
        previousViewportSize: viewportSize,
        previousPlayerRect: playerRect,
      )) {
        return;
      }
      // Mobile fullscreen can recreate or rebind its output surface during
      // rotation. Desktop native outputs keep the same source/texture and are
      // fully covered by the stable-layout and stable-surface gates.
      if (!await _waitForStableInitialVideoSurface(
        generation: generation,
        session: session,
        controller: currentController,
        videoController: postFullscreenVideoController,
        sourceGeneration: sourceGeneration,
        stableFrameCount: 1,
      )) {
        return;
      }
      validatedVideoController = postFullscreenVideoController;
    }
    if (!_isInitialVisualSourceCurrent(
      generation,
      session,
      currentController,
      validatedVideoController,
      sourceGeneration,
    )) {
      return;
    }
    // The route's temporary media cover is intentionally non-interactive.
    // Reveal desktop controls with the verified player surface so its visual
    // state cannot lag behind its already-clickable hit targets.
    if (PlatformUtils.isDesktop && !currentController.controlsLock.value) {
      currentController.controls = true;
    }
    _initialVisualReadyReported = true;
    callback(session!);
  }

  Future<bool> _waitForStableInitialVideoSurface({
    required int generation,
    required VideoDetailSession? session,
    required PlPlayerController controller,
    required VideoController videoController,
    required int sourceGeneration,
    int stableFrameCount = 1,
    bool Function()? isStillCurrent,
  }) async {
    final result = Completer<bool>();
    var stopped = false;
    var checkInFlight = false;
    Rect? previousRect;
    int? previousTextureId;
    int? previousWidth;
    int? previousHeight;
    var stableFrames = 0;

    void finish(bool value) {
      if (!result.isCompleted) {
        result.complete(value);
      }
    }

    Future<void> checkSurface() async {
      if (stopped || result.isCompleted || checkInFlight) {
        return;
      }
      checkInFlight = true;
      try {
        await WidgetsBinding.instance.endOfFrame;
        if (stopped || result.isCompleted) {
          return;
        }
        if (!mounted) {
          finish(false);
          return;
        }
        if (!(isStillCurrent?.call() ??
            _isInitialVisualSourceCurrent(
              generation,
              session,
              controller,
              videoController,
              sourceGeneration,
            ))) {
          finish(false);
          return;
        }
        final rect = videoController.rect.value;
        final textureId = videoController.id.value;
        final width = videoController.player.state.width;
        final height = videoController.player.state.height;
        final usable =
            textureId != null &&
            rect != null &&
            !rect.isEmpty &&
            rect.isFinite &&
            width > 0 &&
            height > 0;
        if (!usable) {
          previousRect = null;
          previousTextureId = null;
          previousWidth = null;
          previousHeight = null;
          stableFrames = 0;
          return;
        }
        if (previousRect != null &&
            previousTextureId == textureId &&
            previousWidth == width &&
            previousHeight == height &&
            _rectNearlyEqual(previousRect!, rect)) {
          stableFrames++;
        } else {
          stableFrames = 1;
        }
        previousRect = rect;
        previousTextureId = textureId;
        previousWidth = width;
        previousHeight = height;
        if (stableFrames < stableFrameCount) {
          return;
        }
        if (!(isStillCurrent?.call() ??
            _isInitialVisualSourceCurrent(
              generation,
              session,
              controller,
              videoController,
              sourceGeneration,
            ))) {
          finish(false);
          return;
        }
        finish(true);
      } finally {
        checkInFlight = false;
      }
    }

    void scheduleCheck() {
      unawaited(checkSurface());
    }

    videoController.rect.addListener(scheduleCheck);
    videoController.id.addListener(scheduleCheck);
    final sizeSubscription = videoController.player.stream.size.listen(
      (_) => scheduleCheck(),
    );
    final timeout = Timer(_initialVideoSurfaceWaitTimeout, () => finish(false));
    // Some platforms do not emit a Rect/size notification after a reused
    // controller is reopened. Keep a low-frequency probe during the bounded
    // handoff instead of waiting forever for a missing event.
    final probeTimer = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => scheduleCheck(),
    );
    scheduleCheck();
    try {
      return await result.future;
    } finally {
      stopped = true;
      timeout.cancel();
      probeTimer.cancel();
      videoController.id.removeListener(scheduleCheck);
      videoController.rect.removeListener(scheduleCheck);
      await sizeSubscription.cancel();
    }
  }

  Future<bool> _waitForCurrentPlaybackAdvance({
    required int generation,
    required VideoDetailSession? session,
    required PlPlayerController controller,
    required VideoController videoController,
    required int sourceGeneration,
    int minimumAdvanceEvents = 1,
    bool Function()? isStillCurrent,
  }) async {
    final player = controller.videoPlayerController;
    if (player == null) {
      return false;
    }
    final result = Completer<bool>();
    var stopped = false;
    final baselinePosition = player.state.position;
    var latestPosition = baselinePosition;
    var advanceEvents = 0;

    void finish(bool value) {
      if (!result.isCompleted) {
        result.complete(value);
      }
    }

    void check() {
      if (stopped || result.isCompleted) {
        return;
      }
      if (!(isStillCurrent?.call() ??
          _isInitialVisualSourceCurrent(
            generation,
            session,
            controller,
            videoController,
            sourceGeneration,
          ))) {
        finish(false);
        return;
      }
      final state = player.state;
      if (state.playing &&
          !state.buffering &&
          advanceEvents >= minimumAdvanceEvents) {
        finish(true);
      }
    }

    void onPosition(Duration position) {
      if (position != latestPosition) {
        latestPosition = position;
        if (position != baselinePosition) {
          advanceEvents++;
        }
      }
      check();
    }

    final subscriptions = <StreamSubscription<dynamic>>[
      player.stream.position.listen(onPosition),
      player.stream.playing.listen((_) => check()),
      player.stream.buffering.listen((_) => check()),
    ];
    final timeout = Timer(_initialVideoSurfaceWaitTimeout, () => finish(false));
    check();
    try {
      return await result.future;
    } finally {
      stopped = true;
      timeout.cancel();
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
    }
  }

  Future<bool> _waitForFullscreenLayout({
    required int generation,
    required VideoDetailSession? session,
    required PlPlayerController controller,
    required VideoController videoController,
    required int sourceGeneration,
    required int previousMetricsGeneration,
    required Size previousViewportSize,
    required Rect? previousPlayerRect,
  }) async {
    final result = Completer<bool>();
    var stopped = false;
    var checkInFlight = false;
    var layoutTransitionObserved = false;
    var stableFrames = 0;
    Size? lastViewportSize;
    Rect? lastPlayerRect;

    void finish(bool value) {
      if (!result.isCompleted) {
        result.complete(value);
      }
    }

    Future<void> checkLayout() async {
      if (stopped || result.isCompleted || checkInFlight) {
        return;
      }
      checkInFlight = true;
      try {
        await WidgetsBinding.instance.endOfFrame;
        if (stopped || result.isCompleted) {
          return;
        }
        if (!mounted) {
          finish(false);
          return;
        }
        if (!_isInitialVisualSourceCurrent(
          generation,
          session,
          controller,
          videoController,
          sourceGeneration,
        )) {
          finish(false);
          return;
        }
        final viewportSize = MediaQuery.sizeOf(context);
        final currentPlayerRect = _playerRect();
        final metricsChanged =
            _viewMetricsGeneration != previousMetricsGeneration;
        final viewportChanged = viewportSize != previousViewportSize;
        final playerRectChanged =
            previousPlayerRect != null &&
            currentPlayerRect != null &&
            !_rectNearlyEqual(previousPlayerRect, currentPlayerRect);
        layoutTransitionObserved =
            layoutTransitionObserved ||
            videoDetailFullscreenTransitionObserved(
              requireGeometryChange: PlatformUtils.isMobile,
              fullScreenActive: controller.isFullScreen.value,
              metricsChanged: metricsChanged,
              viewportChanged: viewportChanged,
              playerRectChanged: playerRectChanged,
            );
        if (!layoutTransitionObserved ||
            currentPlayerRect == null ||
            currentPlayerRect.isEmpty ||
            !currentPlayerRect.isFinite) {
          stableFrames = 0;
          return;
        }
        if (lastViewportSize == viewportSize &&
            lastPlayerRect != null &&
            _rectNearlyEqual(lastPlayerRect!, currentPlayerRect)) {
          stableFrames++;
        } else {
          stableFrames = 1;
        }
        lastViewportSize = viewportSize;
        lastPlayerRect = currentPlayerRect;
        if (stableFrames >= 3) {
          finish(true);
        }
      } finally {
        checkInFlight = false;
      }
    }

    final timeout = Timer(_initialVideoSurfaceWaitTimeout, () => finish(false));
    final probeTimer = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => unawaited(checkLayout()),
    );
    unawaited(checkLayout());
    try {
      return await result.future;
    } finally {
      stopped = true;
      timeout.cancel();
      probeTimer.cancel();
    }
  }

  Future<bool> _waitForInitialFirstFrameSignal(Future<void> signal) async {
    try {
      await signal.timeout(_initialFirstFrameSignalWait);
      return true;
    } on TimeoutException {
      // The route-level hard timeout will eventually expose the player's own
      // loading/error state if the platform never emits this signal.
    } catch (_) {
      // Keep the cover on an errored signal; exposing a possibly blank surface
      // is worse than allowing the route's bounded fallback to take over.
    }
    return false;
  }

  bool _rectNearlyEqual(Rect first, Rect second) =>
      (first.left - second.left).abs() < 0.5 &&
      (first.top - second.top).abs() < 0.5 &&
      (first.right - second.right).abs() < 0.5 &&
      (first.bottom - second.bottom).abs() < 0.5;

  bool _isInitialPlayerStartCurrent(int generation) =>
      mounted && generation == _initialVisualReadyGeneration;

  bool _canReportInitialVisual(int generation, VideoDetailSession? session) =>
      _isInitialPlayerStartCurrent(generation) &&
      !_initialVisualReadyReported &&
      session != null &&
      session.matchesLaunchContent;

  bool _isInitialVisualSourceCurrent(
    int generation,
    VideoDetailSession? session,
    PlPlayerController controller,
    Object videoController,
    int sourceGeneration,
  ) =>
      _canReportInitialVisual(generation, session) &&
      identical(videoDetailController.plPlayerController, controller) &&
      identical(controller.videoController, videoController) &&
      controller.activeSourceGeneration == sourceGeneration &&
      controller.isSourceOwnerActive(videoDetailController);

  void _bindPlayerListeners() {
    plPlayerController ??= videoDetailController.plPlayerController;
    final controller = plPlayerController;
    if (controller == null) {
      return;
    }
    if (identical(_playerListenersController, controller)) {
      return;
    }
    _unbindPlayerListeners();
    _playerListenersController = controller;
    _bindAndroidPredictiveBack(controller);
    controller
      ..addStatusLister(playerListener)
      ..addPositionListener(positionListener)
      ..addSeekListener(_onPlayerSeek);
  }

  void _unbindPlayerListeners() {
    final controller = _playerListenersController;
    if (controller == null) {
      return;
    }
    controller
      ..removeStatusLister(playerListener)
      ..removePositionListener(positionListener)
      ..removeSeekListener(_onPlayerSeek);
    _playerListenersController = null;
  }

  void positionListener(Duration position) {
    if (!videoDetailController.isCurrentPlayerSource) {
      return;
    }
    videoDetailController.playedTime = position;
  }

  void _onPlayerSeek(Duration _) {
    _completedProgressSynced = false;
    _completedGateScheduler.cancel();
  }

  void _syncCompletedProgress() {
    if (_completedProgressSynced) {
      return;
    }
    final controller = plPlayerController;
    if (controller == null) {
      return;
    }
    _completedProgressSynced = true;
    videoDetailController.syncCompletedProgressForCurrentVideo(
      fallbackDuration: controller.videoPlayerController?.state.duration,
    );
  }

  void _scheduleCompletedConsume() {
    final controller = plPlayerController;
    final player = controller?.videoPlayerController;
    if (controller == null || player == null) {
      return;
    }
    final remaining = CompletedGate.remaining(
      total: player.state.duration,
      position: player.state.position,
    );
    if (remaining == null) {
      if (kDebugMode) {
        debugPrint('[VideoPage] drop completed candidate: not near tail');
      }
      return;
    }

    final completedAid = videoDetailController.aid;
    final completedBvid = videoDetailController.bvid;
    final completedCid = videoDetailController.cid.value;
    final completedEpId = videoDetailController.epId;
    final completedSeasonId = videoDetailController.seasonId;
    final completedPgcType = videoDetailController.pgcType;
    final completedVideoType = videoDetailController.videoType;
    final playbackRate = player.state.rate > 0
        ? player.state.rate
        : controller.playbackSpeed;
    final delay = CompletedGate.isReady(remaining)
        ? Duration.zero
        : CompletedGate.tailWait(remaining, playbackRate: playbackRate);

    _completedGateScheduler.schedule(delay, () {
      if (!mounted || !isShowing) {
        return;
      }

      final currentController = plPlayerController;
      final currentPlayer = currentController?.videoPlayerController;
      if (currentController == null ||
          currentPlayer == null ||
          !identical(currentController, controller) ||
          !identical(currentPlayer, player) ||
          !currentController.playerStatus.isCompleted ||
          videoDetailController.aid != completedAid ||
          videoDetailController.bvid != completedBvid ||
          videoDetailController.cid.value != completedCid ||
          videoDetailController.epId != completedEpId ||
          videoDetailController.seasonId != completedSeasonId ||
          videoDetailController.pgcType != completedPgcType ||
          videoDetailController.videoType != completedVideoType) {
        return;
      }

      final currentRemaining = CompletedGate.remaining(
        total: currentPlayer.state.duration,
        position: currentPlayer.state.position,
      );
      if (currentRemaining == null ||
          !CompletedGate.isReady(currentRemaining)) {
        return;
      }

      _consumeCompletedPlayback();
    });
  }

  void _consumeCompletedPlayback() {
    final controller = plPlayerController;
    if (controller == null) {
      return;
    }

    _syncCompletedProgress();

    bool exitFlag = true;

    /// 椤哄簭鎾斁 鍒楄〃寰幆
    if (shutdownTimerService.isWaiting) {
      shutdownTimerService.handleWaiting();
    } else {
      switch (controller.playRepeat) {
        case PlayRepeat.singleCycle:
          exitFlag = false;
          unawaited(controller.play(repeat: true));
        case PlayRepeat.listOrder:
        case PlayRepeat.listCycle:
        case PlayRepeat.autoPlayRelated:
          if (!introController.nextPlay()) {
            if (videoDetailController.listOrder.isShuffle &&
                videoDetailController.isPlayAll) {
              exitFlag = false;
              videoDetailController.getMediaList().then((_) {
                introController.nextPlay();
              });
            }
          } else {
            exitFlag = false;
          }
        case PlayRepeat.pause:
      }
    }

    if (exitFlag) {
      if (autoExitFullscreen) {
        controller.triggerFullScreen(status: false);
        if (controller.controlsLock.value) {
          controller.onLockControl(false);
        }
      } else {
        if (controller.controlsLock.value &&
            (!Platform.isAndroid || !AndroidHelper.isPipMode)) {
          controller.onLockControl(false);
        }
      }
    }
  }

  bool _persistCompletedProgressIfNeeded({required String reason}) {
    final controller = plPlayerController;
    final player = controller?.videoPlayerController;
    final remaining = player == null
        ? null
        : CompletedGate.remaining(
            total: player.state.duration,
            position: player.state.position,
          );
    if (controller == null ||
        player == null ||
        !controller.playerStatus.isCompleted ||
        remaining == null ||
        !CompletedGate.isReady(remaining)) {
      return false;
    }

    final completedDuration = player.state.duration > Duration.zero
        ? player.state.duration
        : Duration(milliseconds: videoDetailController.data.timeLength ?? 0);
    videoDetailController.playedTime = completedDuration;
    _syncCompletedProgress();
    if (kDebugMode) {
      debugPrint(
        '[VideoPage] persist completed progress before close: $reason',
      );
    }
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isResume = state == .resumed;
    final ctr = videoDetailController.plPlayerController..visible = isResume;
    _syncAndroidPredictiveBack();
    if (isResume) {
      if (Platform.isAndroid && !showSystemBar_) {
        SystemChrome.setEnabledSystemUIMode(.immersiveSticky);
      }
      if (!ctr.showDanmaku) {
        introController.startTimer();
        ctr.showDanmaku = true;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _tryRestoreAfterNativePip();
      });
    } else if (state == .paused) {
      introController.cancelTimer();
      ctr.showDanmaku = false;
    }
  }

  Future<void>? playCallBack() {
    if (!isShowing) {
      _bindPlayerListeners();
    }
    return plPlayerController?.play();
  }

  // 播放器状态监听
  Future<void> playerListener(PlayerStatus status) async {
    _tryRestoreAfterNativePip();
    _startPipReturnPosterFadeCheck();
    if (mounted && isShowing && videoDetailController.scrollRatio.value > 0) {
      videoDetailController.scrollRatio.refresh();
    }
    final isPlaying = status.isPlaying;
    if (isPlaying) {
      _completedProgressSynced = false;
    }
    videoDetailController.refreshPage();

    if (status.isCompleted) {
      try {
        if (videoDetailController
                .steinEdgeInfo
                ?.edges
                ?.questions
                ?.firstOrNull
                ?.choices
                ?.isNotEmpty ==
            true) {
          videoDetailController.showSteinEdgeInfo.value = true;
          return;
        }
      } catch (_) {}

      _scheduleCompletedConsume();
      return;
    }
  }

  // 继续播放或重新播放
  void continuePlay() {
    plPlayerController!.play();
  }

  /// 未开启自动播放时触发播放
  Future<void>? handlePlay() {
    if (!_allowPlayerMount) {
      return null;
    }
    final sourceBaseline = _captureInitialVideoSourceBaseline();
    // A user's play action takes precedence over the asynchronous first-load
    // Wi-Fi check, including while the initial source request is still active.
    videoDetailController.autoPlay = true;
    if (!videoDetailController.isFileSource) {
      if (videoDetailController.isQuerying) {
        if (kDebugMode) debugPrint('handlePlay: querying');
        _watchManualPlaybackVisual(
          videoDetailController.queryVideoUrl(),
          sourceBaseline,
        );
        return null;
      }
      if (videoDetailController.videoUrl == null ||
          videoDetailController.audioUrl == null) {
        if (kDebugMode) {
          debugPrint('handlePlay: videoUrl/audioUrl not initialized');
        }
        final query = videoDetailController.queryVideoUrl();
        _watchManualPlaybackVisual(query, sourceBaseline);
        return null;
      }
    }
    final plPlayerController = this.plPlayerController =
        videoDetailController.plPlayerController;
    _bindPlayerListeners();
    if (plPlayerController.preInitPlayer) {
      if (plPlayerController.autoEnterFullScreen) {
        plPlayerController.triggerFullScreen();
      }
      final playback = plPlayerController.play();
      _watchManualPlaybackVisual(playback, sourceBaseline);
      return playback;
    } else {
      final playback = videoDetailController.playerInit(
        autoplay: true,
        autoFullScreenFlag: true,
      );
      _watchManualPlaybackVisual(playback, sourceBaseline);
      return playback;
    }
  }

  _InitialVideoSourceBaseline _captureInitialVideoSourceBaseline() {
    final playerController = videoDetailController.plPlayerController;
    return _InitialVideoSourceBaseline(
      videoController: playerController.videoController,
      sourceGeneration: playerController.activeSourceGeneration,
    );
  }

  void _watchManualPlaybackVisual(
    Future<void>? playback,
    _InitialVideoSourceBaseline sourceBaseline,
  ) {
    if (widget.session?.arguments[videoDetailPipReplacementKey] != true ||
        widget.onInitialVisualReady == null ||
        _initialVisualReadyReported) {
      return;
    }
    _initialPlayerStarted = true;
    final generation = ++_initialVisualReadyGeneration;
    unawaited(() async {
      try {
        await playback;
        await _startInitialPlayerAndReportVisual(
          generation,
          initializePlayer: false,
          sourceBaseline: sourceBaseline,
        );
      } catch (_) {
        // Keep the poster visible if manual playback fails before a frame.
      }
    }());
  }

  @override
  void dispose() {
    _pipReturnPresentationGeneration++;
    _clearPipReturnPosterState();
    _pipRestoreFallbackTimer?.cancel();
    _pipRestoreFallbackTimer = null;
    _fullScreenExitSettleGeneration++;
    _fullScreenExitSettleTimer?.cancel();
    _fullScreenExitSettleTimer = null;
    _fullScreenExitSettling = false;
    _fullScreenExitAwaitingStateChange = false;
    _pendingPopAfterFullScreenExit = false;
    _didPopNextGeneration++;
    playerFocusNode.dispose();
    if (!_hasVideoDetailController) {
      VideoStackManager.decrement();
      _removeMobileObserver();
      super.dispose();
      return;
    }
    if (identical(videoDetailController.pageOwner, this)) {
      videoDetailController.pageOwner = null;
    }
    if (videoDetailController.onRequestInAppPip == _enterInAppPipManually) {
      videoDetailController.onRequestInAppPip = null;
    }
    _initialVisualReadyGeneration++;
    if (_videoArgs[videoDetailPlayerBoundsKey] == _exitBounds) {
      _videoArgs
        ..remove(videoDetailNeedsCoverKey)
        ..remove(videoDetailPlayerBoundsKey);
    }
    if (identical(
      _videoArgs[videoDetailPipExitIntentKey],
      _pipExitIntentProvider,
    )) {
      _videoArgs.remove(videoDetailPipExitIntentKey);
    }
    VideoStackManager.decrement(); // 减少视频页面层级追踪
    _runPendingPipStart();
    final isInAppPip = PipOverlayService.isInPipMode;
    // 如果 _pipRetryPending=true 但用户没有继续 pop（_onPopInvokedWithResult 未触发），
    // 说明用户通过其他方式离开（点导航栏、Get.offAll 等），需要主动暂停播放器。
    if (_pipRetryPending && !isInAppPip && !_isEnteringPipMode) {
      plPlayerController?.pause();
      _pipRetryPending = false;
    }

    final persistedCompleted = _persistCompletedProgressIfNeeded(
      reason: 'dispose',
    );
    _initialRouteAnimation?.removeStatusListener(
      _handleInitialRouteAnimationStatus,
    );
    _initialRouteAnimation = null;
    _completedGateScheduler.cancel();
    _disposeAndroidPredictiveBackWorkers();
    _unbindPlayerListeners();
    if (!isInAppPip && !_isEnteringPipMode) {
      _disposeTabControllers();
    }

    Get.delete<HorizontalMemberPageController>(
      tag: videoDetailController.heroTag,
    );

    if (!videoDetailController.isFileSource &&
        !isInAppPip &&
        !_isEnteringPipMode) {
      if (videoDetailController.isUgc) {
        ugcIntroController.cancelTimer();
      } else {
        pgcIntroController.cancelTimer();
      }
    }

    if (!videoDetailController.removeSafeArea) {
      showSystemBar();
    }

    if (!videoDetailController.plPlayerController.isCloseAll) {
      if (isInAppPip || _isEnteringPipMode) {
        videoDetailController.makeHeartBeat();
      } else {
        videoPlayerServiceHandler?.onVideoDetailDispose(heroTag);
        if (plPlayerController != null) {
          if (!persistedCompleted) {
            videoDetailController.makeHeartBeat();
          }
          plPlayerController!.dispose();
        } else {
          PlPlayerController.updatePlayCount();
        }
      }
    }
    _removeMobileObserver();

    super.dispose();
  }

  @override
  // 离开当前页面时
  void didPushNext() {
    _paneResizerKey.currentState?.cancelEditing();
    _cancelFullScreenExitSettle(clearPendingPop: true);
    _didPopNextGeneration++;
    super.didPushNext();
    isShowing = false;
    _pipReturnPresentationGeneration++;
    _clearPipReturnPosterState();

    _removeMobileObserver();
    if (!_hasVideoDetailController) {
      return;
    }

    if (Platform.isAndroid && !videoDetailController.setSystemBrightness) {
      ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
    }

    // 2. 计算小窗触发状态
    final playerStatusBeforePush = plPlayerController?.playerStatus.value;
    final bool willStartPip =
        plPlayerController != null &&
        playerStatusBeforePush?.isPlaying == true &&
        !plPlayerController!.isFullScreen.value &&
        _shouldStartInAppPip(manual: _manualPipRequested);

    // 确定是否需要释放/暂停资源
    final bool shouldKeepAlive =
        _isEnteringPipMode || PipOverlayService.isInPipMode || willStartPip;

    introController.cancelTimer();

    videoDetailController
      ..playerStatus = willStartPip
          ? PlayerStatus.playing
          : playerStatusBeforePush
      ..brightness = plPlayerController?.brightness.value;

    if (shouldKeepAlive) {
      _logSponsorBlock(
        'didPushNext() preserving blockListener (entering PiP or in PiP mode)',
      );
    } else {
      _logSponsorBlock('didPushNext() cancelling blockListener');
      videoDetailController.cancelBlockListener();
    }

    // 无论是否进入小窗，离开当前页面时都标记隐藏播放器 UI：
    // 1. 收起页面播放器副本，小窗使用不带页面 GlobalKey 的轻量副本；
    // 2. 确保下次 didPopNext 时 videoState.value = true 能触发 Obx 刷新。
    videoDetailController.videoState.value = false;

    // 4. 处理播放器实例
    if (plPlayerController != null) {
      videoDetailController.makeHeartBeat();
      _completedGateScheduler.cancel();
      _unbindPlayerListeners();

      if (willStartPip) {
        _startInAppPipIfNeeded(manual: _manualPipRequested);
      } else if (!shouldKeepAlive) {
        // 只有在确定不进入小窗时才暂停播放
        plPlayerController!.pause();
      }
    }
  }

  @override
  // 返回当前页面时
  void didPopNext() {
    super.didPopNext();

    if (_hasVideoDetailController) {
      videoDetailController.pageOwner = this;
    }

    final resumeGeneration = ++_didPopNextGeneration;
    if (!_hasVideoDetailController) {
      return;
    }
    unawaited(_handleDidPopNext(resumeGeneration));
  }

  bool _isCurrentDidPopNext(int resumeGeneration) =>
      mounted && resumeGeneration == _didPopNextGeneration;

  Future<void> _handleDidPopNext(int resumeGeneration) async {
    if (!_isCurrentDidPopNext(resumeGeneration)) {
      return;
    }

    if (videoDetailController.plPlayerController.isCloseAll) {
      return;
    }

    // 如果 local 的 plPlayerController 实例指向了已被销毁的单例，刷新它
    if (plPlayerController != videoDetailController.plPlayerController) {
      plPlayerController = videoDetailController.plPlayerController;
    }

    isShowing = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tryRestoreAfterNativePip();
    });

    _ensureMobileObserverRegistered();

    plPlayerController?.isLive = false;

    // 如果是从应用内小窗返回（例如从子页面 Pop 回来，或者手动点击展开）
    if (PipOverlayService.isInPipMode) {
      // 用视频上下文 key 比较（而非 controller 实例），因为 controller 可能已被
      // dispose 再重建，实例比较会失败
      final isSameVideo =
          PipOverlayService.savedVideoContextKey ==
          PipOverlayService.contextKeyFromArgs(videoDetailController.args);
      if (isSameVideo) {
        _logSponsorBlock(
          'Returning to video page with matching active PiP, closing PiP overlay',
        );
        // 小窗里的实际状态是用户最新的播放意图（可能在小窗中手动暂停过），
        // 先于 stopPip 记录，交由 didPopNext 末尾统一对账
        videoDetailController.playerStatus =
            plPlayerController?.playerStatus.value;
        if (PipOverlayService.transition.beginRestore()) {
          _pipRestoreInFlight = true;
          _schedulePipRestoreAttach();
        } else {
          PipOverlayService.stopPip(
            callOnClose: false,
            immediate: true,
            targetContextKey: PipOverlayService.contextKeyFromArgs(
              videoDetailController.args,
            ),
          );
          _resetEnteringPipFlags();
          plPlayerController?.controls = false;
        }
      } else {
        // 小窗里播放的是其他视频，返回到新的视频页面时必须关闭小窗，否则会同时播放两个视频
        _logSponsorBlock(
          'Returning to video page but PiP has different controller, closing PiP',
        );
        PipOverlayService.stopPip(callOnClose: true, immediate: true);
        // 当前页面之前可能曾尝试进入小窗（didPushNext 设置了 _isEnteringPipMode = true），
        // 但被其他视频抢占。需要重置该标志，否则 dispose 会跳过播放器清理，
        // 且 PopScope 不在 widget tree 中导致后续返回无法触发新的小窗
        _resetEnteringPipFlags();
        // 标记需要重试 PiP：关了别人的 PiP，恢复播放器后应尝试启动自己的 PiP
        _pipRetryPending = true;
      }
    } else if (_isEnteringPipMode || videoDetailController.isEnteringPip) {
      _resetEnteringPipFlags();
    }
    // 视频页返回时，若直播小窗仍在运行，也需关闭
    if (LivePipOverlayService.isInPipMode) {
      LivePipOverlayService.stopLivePip(callOnClose: true, immediate: true);
    }

    PlPlayerController.setPlayCallBack(playCallBack);

    introController.startTimer();

    // 重新恢复 SponsorBlock (针对常规导航返回)
    if (videoDetailController.shouldRestoreSkipListener) {
      videoDetailController.initSkip();
    }

    if (mounted &&
        Platform.isAndroid &&
        !videoDetailController.setSystemBrightness) {
      if (videoDetailController.brightness != null) {
        plPlayerController?.brightness.value =
            videoDetailController.brightness!;
        if (videoDetailController.brightness != -1.0) {
          ScreenBrightnessPlatform.instance.setApplicationScreenBrightness(
            videoDetailController.brightness!,
          );
        } else {
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      } else {
        ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
      }
    }

    // Only the audio page writes this handoff. Ordinary child-page returns
    // leave the current player position untouched.
    final audioSyncPosition = videoDetailController
        .consumePendingAudioSyncPosition();

    // 检查并恢复播放器实例
    // 场景：1. 播放器被销毁（小窗关闭） 2. 播放器被抢占（在其它页面播放了新的视频/直播）
    bool needsRecovery = false;
    if (plPlayerController?.videoPlayerController == null) {
      needsRecovery = true;
    } else if (plPlayerController!.isLive ||
        plPlayerController!.cid != videoDetailController.cid.value) {
      needsRecovery = true;
    }

    if (needsRecovery) {
      _logSponsorBlock('Player needs recovery (disposed or content mismatch)');
      await videoDetailController.playerInit(
        autoplay: videoDetailController.playerStatus?.isPlaying ?? false,
      );
      if (!_isCurrentDidPopNext(resumeGeneration)) {
        return;
      }
      plPlayerController = videoDetailController.plPlayerController;
      // Recovery can complete without the normal onInit callback (for
      // example when a controller is recreated after PiP). Reveal the page
      // once the current route owns the restored player so it cannot remain
      // permanently hidden behind SizedBox.shrink().
      videoDetailController.videoState
        ..value = true
        ..refresh();
    } else {
      // 场景 3：直接恢复关联的小窗/后台播放器，确保界面正常显示
      // 小窗可能刚刚被关闭（OverlayEntry 移除），延迟一帧再展开主页播放器，
      // 确保移除生效后两份播放器副本不会同帧共存
      _logSponsorBlock('Restoring current player (delayed refresh)');
      if (audioSyncPosition != null &&
          videoDetailController.isCurrentPlayerSource) {
        final controller = plPlayerController!;
        controller.position.value = audioSyncPosition.inSeconds;
        if (controller.playerStatus.isCompleted &&
            controller.durationInMilliseconds > 0 &&
            controller.durationInMilliseconds -
                    audioSyncPosition.inMilliseconds >
                1000) {
          controller.playerStatus.value = PlayerStatus.paused;
        }
        await controller.seekTo(audioSyncPosition, userInitiated: true);
        if (!_isCurrentDidPopNext(resumeGeneration) ||
            !isShowing ||
            !videoDetailController.isCurrentPlayerSource) {
          return;
        }
      }
      // 统一对账：以离开页面/小窗时记录的期望状态为准，对齐实际播放状态。
      // 期望播放但实际暂停（如 didPushNext 未进小窗时暂停、关小窗时暂停）→ 恢复播放；
      // 期望暂停但实际播放 → 暂停（原上游保底暂停的语义）
      final expected = videoDetailController.playerStatus;
      if (expected != null &&
          expected.isPlaying != plPlayerController!.playerStatus.isPlaying) {
        if (expected.isPlaying) {
          plPlayerController!.play();
        } else {
          plPlayerController!.pause();
        }
      }
      // 如果播放器（应）处于播放状态，临时启用 autoPlay 以确保 UI 正确显示
      if (expected?.isPlaying ?? plPlayerController!.playerStatus.isPlaying) {
        videoDetailController.autoPlay = true;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_isCurrentDidPopNext(resumeGeneration)) return;
        videoDetailController.videoState.value = true;
        videoDetailController.videoState.refresh();
        // 强制触发一次同步 UI 刷新，确保 sliver 和 layout 正确响应
        setState(() {});
      });
    }

    _syncCurrentMediaSessionOnResume();

    // 重注册全屏画质切换回调。
    // PlPlayerController 是单例，新视频页面 push 时会覆盖回调为其 controller 的闭包，
    // 返回本页后必须重新注册，否则进入全屏时会使用错误 controller 的数据。
    if (Platform.isAndroid || Platform.isIOS) {
      videoDetailController.setupFullScreenQualitySwitch();
    }

    _bindPlayerListeners();

    if (!videoDetailController.autoPlay &&
        videoDetailController.plPlayerController.preInitPlayer &&
        !videoDetailController.isQuerying &&
        videoDetailController.videoUrl != null) {
      videoDetailController.playerInit();
    }

    // 无论进入哪个分支，最后都刷新一下 UI
    if (_isCurrentDidPopNext(resumeGeneration)) setState(() {});

    // 不在此处重试 _startInAppPipIfNeeded。
    // didPopNext 是"返回到本页面"的回调，无法预知用户接下来是停留还是继续返回。
    // 若立即重试，会在用户停在本页时把视频错误地送入 PiP。
    // _pipRetryPending 留待 _onPopInvokedWithResult 消费——只有用户真正继续 pop 时才重试。
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (videoDetailController.removeSafeArea) {
      padding = .zero;
    } else {
      padding = MediaQuery.viewPaddingOf(context);
    }

    final size = MediaQuery.sizeOf(context);
    maxWidth = size.width;
    maxHeight = size.height;
    isWindowMode = MaxScreenSize.isWindowMode(
      width: maxWidth * videoDetailController.uiScale,
      height: maxHeight * videoDetailController.uiScale,
    );
    videoDetailController.plPlayerController.screenRatio = maxHeight / maxWidth;

    final minVideoHeight = videoDetailPlayerHeight(size, isVertical: false);
    final maxVideoHeight = videoDetailPlayerHeight(
      size,
      isVertical: true,
      ratio: videoDetailController.ratio,
    );
    videoDetailController
      ..isPortrait = isPortrait = maxHeight >= maxWidth
      ..minVideoHeight = minVideoHeight
      ..maxVideoHeight = maxVideoHeight
      ..videoHeight = videoDetailController.isVertical.value
          ? maxVideoHeight
          : minVideoHeight;
    _layoutReadyForRoutePop = true;
    _syncAndroidPredictiveBack();

    themeData = videoDetailController.plPlayerController.darkVideoPage
        ? ThemeUtils.darkTheme
        : Theme.of(context);
    _attachInitialRouteAnimation();
  }

  bool removeAppBar(bool isFullScreen) =>
      videoDetailController.removeSafeArea ||
      (isWindowMode && isFullScreen && !isPortrait);

  Widget _routeFadeTransition({required Widget child}) {
    return child;
  }

  Widget get childWhenDisabled {
    return Obx(() {
      final isFullScreen = this.isFullScreen;
      return Scaffold(
        backgroundColor: themeData.scaffoldBackgroundColor,
        resizeToAvoidBottomInset: false,
        appBar: removeAppBar(isFullScreen)
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(0),
                child: Obx(() {
                  final scrollRatio = videoDetailController.scrollRatio.value;
                  final useSurfaceStyle = isPortrait && scrollRatio >= 0.5;
                  final brightness = themeData.brightness;
                  return AppBar(
                    toolbarHeight: 0,
                    backgroundColor: isPortrait && scrollRatio > 0
                        ? Color.lerp(
                            Colors.black,
                            themeData.colorScheme.surface,
                            scrollRatio,
                          )
                        : Colors.black,
                    systemOverlayStyle: SystemUiOverlayStyle(
                      statusBarBrightness: useSurfaceStyle
                          ? brightness
                          : Brightness.dark,
                      statusBarColor: Colors.transparent,
                      statusBarIconBrightness: useSurfaceStyle
                          ? brightness.reverse
                          : Brightness.light,
                      systemStatusBarContrastEnforced: false,
                      systemNavigationBarIconBrightness: brightness.reverse,
                    ),
                  );
                }),
              ),
        body: ExtendedNestedScrollView(
          key: _ownedKey(videoDetailController.scrollKey),
          controller: _isPageOwner ? videoDetailController.scrollCtr : null,
          onlyOneScrollInBody: true,
          physics: platformClampingPhysics,
          scrollBehavior: const NoOverscrollIndicator(),
          pinnedHeaderSliverHeightBuilder: (_) {
            if (!isShowing && _lastPinnedHeight != null) {
              return _lastPinnedHeight!;
            }
            final pinnedHeight = this.isFullScreen || !isPortrait
                ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
                : (plPlayerController?.playerStatus.isPlaying ?? false)
                ? videoDetailController.minVideoHeight
                : kToolbarHeight;
            _lastPinnedHeight = pinnedHeight;
            return pinnedHeight;
          },
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              VideoHeader(
                padding: removeAppBar(isFullScreen)
                    ? EdgeInsets.zero
                    : EdgeInsets.only(top: padding.top),
                ratio: videoDetailController.ratio,
                isVertical: videoDetailController.isVertical.value,
                isFullScreen: isFullScreen || !isPortrait,
                callback: videoDetailController.onSetVideoConstraints,
                onScrollRatioChanged: videoDetailController.scrollRatio.call,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final height =
                        (constraints as VideoBoxConstraints).videoHeight;
                    final width = constraints.maxWidth;
                    return Stack(
                      clipBehavior: .none,
                      children: [
                        // 溢出垫层，解决预测性返回缩放动画时的亚像素白缝
                        const Positioned(
                          top: -1,
                          left: 0,
                          right: 0,
                          height: 2,
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: Colors.black),
                          ),
                        ),
                        SizedBox(
                          width: width,
                          height: height,
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              color: Colors.black,
                            ),
                            child: videoPlayer(width: width, height: height),
                          ),
                        ),
                        _buildHeaderOverlay(),
                      ],
                    );
                  },
                ),
              ),
            ];
          },
          body: _routeFadeTransition(
            child: Scaffold(
              key: _ownedKey(videoDetailController.childKey),
              resizeToAvoidBottomInset: false,
              backgroundColor: Colors.transparent,
              body: Column(
                children: [
                  buildTabBar(
                    onTap: videoDetailController.animToTop,
                    shouldShowSeasonPanel: _shouldShowSeasonPanel,
                  ),
                  Expanded(
                    child: tabBarView(
                      controller: videoDetailController.tabCtr,
                      children: [
                        videoIntro(
                          isHorizontal: false,
                          needCtr: false,
                          isNested: true,
                        ),
                        if (videoDetailController.showReply)
                          videoReplyPanel(isNested: true),
                        if (_shouldShowSeasonPanel) seasonPanel,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildOverlayToolBar(double scrollRatio) {
    final IconData icon;
    final String playStat;
    if (videoDetailController.playedTime == null) {
      icon = Icons.play_arrow_rounded;
      playStat = '立即';
    } else if (plPlayerController?.videoPlayerController != null &&
        plPlayerController!.isCompleted) {
      icon = CustomIcons.replay_rounded;
      playStat = '重新';
    } else {
      icon = Icons.play_arrow_rounded;
      playStat = '继续';
    }
    final playBtn = Row(
      spacing: 2,
      mainAxisSize: .min,
      children: [
        Icon(icon, color: themeData.colorScheme.primary),
        Text(
          '$playStat播放',
          style: TextStyle(color: themeData.colorScheme.primary),
        ),
      ],
    );
    return Opacity(
      opacity: scrollRatio,
      child: Container(
        color: themeData.colorScheme.surface,
        alignment: .topCenter,
        child: SizedBox(
          height: kToolbarHeight,
          child: Stack(
            clipBehavior: .none,
            children: [
              Align(
                alignment: .centerLeft,
                child: Row(
                  mainAxisSize: .min,
                  children: [
                    SizedBox(
                      width: 42,
                      height: 34,
                      child: IconButton(
                        tooltip: '返回',
                        icon: Icon(
                          FontAwesomeIcons.arrowLeft,
                          size: 15,
                          color: themeData.colorScheme.onSurface,
                        ),
                        onPressed: _popVideoRoute,
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      height: 34,
                      child: IconButton(
                        tooltip: '返回主页',
                        icon: Icon(
                          FontAwesomeIcons.house,
                          size: 15,
                          color: themeData.colorScheme.onSurface,
                        ),
                        onPressed:
                            videoDetailController.plPlayerController.onCloseAll,
                      ),
                    ),
                  ],
                ),
              ),
              Center(child: playBtn),
              Align(
                alignment: .centerRight,
                child: Obx(
                  () => !_showCoverToolbarMore
                      ? const SizedBox.shrink()
                      : videoDetailController.playedTime == null
                      ? _moreBtn(themeData.colorScheme.onSurface)
                      : SizedBox(
                          width: 42,
                          height: 34,
                          child: IconButton(
                            tooltip: "更多设置",
                            style: const ButtonStyle(
                              padding: WidgetStatePropertyAll(EdgeInsets.zero),
                            ),
                            onPressed: () =>
                                (videoDetailController.headerCtrKey.currentState
                                        as HeaderControlState?)
                                    ?.showSettingSheet(),
                            icon: Icon(
                              Icons.more_vert_outlined,
                              size: 19,
                              color: themeData.colorScheme.onSurface,
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderOverlay() {
    return Obx(() {
      final scrollRatio = videoDetailController.scrollRatio.value;
      if (scrollRatio == 0) {
        return const SizedBox.shrink();
      }
      return Positioned.fill(
        bottom: -1,
        child: _routeFadeTransition(
          child: GestureDetector(
            onTap: () {
              if (!videoDetailController.isFileSource) {
                if (videoDetailController.isQuerying) {
                  // Preserve a user's play intent while the initial source
                  // query is pending.
                  videoDetailController.autoPlay = true;
                  if (kDebugMode) {
                    debugPrint('handlePlay: querying');
                  }
                  return;
                }
                if (videoDetailController.videoUrl == null ||
                    videoDetailController.audioUrl == null) {
                  videoDetailController.autoPlay = true;
                  if (kDebugMode) {
                    debugPrint('handlePlay: videoUrl/audioUrl not initialized');
                  }
                  videoDetailController.queryVideoUrl();
                  return;
                }
              }
              videoDetailController.scrollRatio.value = 0;
              if (plPlayerController == null ||
                  videoDetailController.playedTime == null) {
                handlePlay();
              } else {
                plPlayerController!.onDoubleTapCenter();
              }
            },
            behavior: .opaque,
            child: _buildOverlayToolBar(scrollRatio),
          ),
        ),
      );
    });
  }

  Widget get childWhenDisabledLandscape => Obx(() {
    final isFullScreen = this.isFullScreen;
    return Scaffold(
      backgroundColor: themeData.scaffoldBackgroundColor,
      resizeToAvoidBottomInset: false,
      appBar: removeAppBar(isFullScreen)
          ? null
          : AppBar(backgroundColor: Colors.black, toolbarHeight: 0),
      body: Padding(
        padding: isFullScreen
            ? EdgeInsets.zero
            : padding.copyWith(top: 0, bottom: 0),
        child: childWhenDisabledLandscapeInner(isFullScreen),
      ),
    );
  });

  Widget childSplit(double ratio) {
    final double videoHeight = maxHeight - padding.vertical;
    final double width = videoHeight * ratio;
    final videoWidth = isFullScreen ? maxWidth : width;
    final introWidth = maxWidth - width - padding.horizontal;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: videoWidth,
          height: videoHeight,
          child: videoPlayer(width: videoWidth, height: videoHeight),
        ),
        Offstage(
          offstage: isFullScreen,
          child: _routeFadeTransition(
            child: SizedBox(
              width: introWidth,
              height: maxHeight - padding.top,
              child: Scaffold(
                key: _ownedKey(videoDetailController.childKey),
                resizeToAvoidBottomInset: false,
                backgroundColor: Colors.transparent,
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    buildTabBar(shouldShowSeasonPanel: _shouldShowSeasonPanel),
                    Expanded(
                      child: tabBarView(
                        controller: videoDetailController.tabCtr,
                        children: [
                          videoIntro(width: introWidth, height: maxHeight),
                          if (videoDetailController.showReply)
                            videoReplyPanel(),
                          if (_shouldShowSeasonPanel) seasonPanel,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget childWhenDisabledLandscapeInner(bool isFullScreen) {
    if (enableVerticalExpand) {
      return Obx(() {
        if (videoDetailController.isVertical.value && !isPortrait) {
          final double videoHeight = maxHeight - padding.vertical;
          final double width = videoHeight / Style.aspectRatio16x9;
          final videoWidth = isFullScreen ? maxWidth : width;
          final introWidth = (maxWidth - padding.horizontal - width) / 2;
          final introHeight = maxHeight - padding.top;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Offstage(
                offstage: isFullScreen,
                child: _routeFadeTransition(
                  child: SizedBox(
                    width: introWidth,
                    height: introHeight,
                    child: videoIntro(width: introWidth, height: introHeight),
                  ),
                ),
              ),
              SizedBox(
                width: videoWidth,
                height: videoHeight,
                child: videoPlayer(width: videoWidth, height: videoHeight),
              ),
              Offstage(
                offstage: isFullScreen,
                child: _routeFadeTransition(
                  child: SizedBox(
                    width: introWidth,
                    height: introHeight,
                    child: Scaffold(
                      key: _ownedKey(videoDetailController.childKey),
                      resizeToAvoidBottomInset: false,
                      backgroundColor: Colors.transparent,
                      body: Column(
                        children: [
                          buildTabBar(
                            showIntro: false,
                            shouldShowSeasonPanel: _shouldShowSeasonPanel,
                          ),
                          Expanded(
                            child: tabBarView(
                              controller: videoDetailController.tabCtr,
                              children: [
                                if (videoDetailController.showReply)
                                  videoReplyPanel(),
                                if (_shouldShowSeasonPanel) seasonPanel,
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        return _childWhenDisabledLandscapeInner(isFullScreen);
      });
    }
    return _childWhenDisabledLandscapeInner(isFullScreen);
  }

  Widget _childWhenDisabledLandscapeInner(bool isFullScreen) {
    double width =
        clampDouble(maxHeight / maxWidth * 1.08, 0.5, 0.7) * maxWidth;
    if (maxWidth >= 560) {
      width = maxWidth - clampDouble(maxWidth - width, 280, 425);
    }
    if (width / Style.aspectRatio16x9 > maxHeight) {
      return childSplit(Style.aspectRatio16x9);
    }
    final showIntro =
        videoDetailController.isUgc && videoDetailController.showRelatedVideo;
    final showSeason = _shouldShowSeasonPanel;
    final tabCount =
        (videoDetailController.isFileSource || showIntro ? 1 : 0) +
        (videoDetailController.showReply ? 1 : 0) +
        (showSeason ? 1 : 0);
    final textScale = max(1.0, MediaQuery.textScalerOf(context).scale(13) / 13);
    return VideoPaneResizer(
      key: _isPageOwner ? _paneResizerKey : null,
      enabled: _isPageRatioEnabled,
      automaticWidth: width,
      minRightWidth: max(320, tabCount * 96.0 + 116) * textScale,
      hasIntro: !videoDetailController.isFileSource,
      readRatio: () => Pref.videoPaneRatio,
      saveRatio: Pref.saveVideoPaneRatio,
      readShowDragHandle: () => Pref.videoPaneShowDragHandle,
      saveShowDragHandle: Pref.saveVideoPaneShowDragHandle,
      onSaveError: () => SmartDialog.showToast('页面比例保存失败，请重试'),
      builder: (width, size, highlightRightPane) => _buildLandscapePanes(
        isFullScreen: isFullScreen,
        width: width,
        size: size,
        showIntro: showIntro,
        showSeason: showSeason,
      ),
    );
  }

  Widget _buildLandscapePanes({
    required bool isFullScreen,
    required double width,
    required Size size,
    required bool showIntro,
    required bool showSeason,
  }) {
    final videoWidth = isFullScreen ? maxWidth : width;
    final height = width / Style.aspectRatio16x9;
    final videoHeight = isFullScreen
        ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
        : height;
    final introHeight = max(0.0, size.height - height);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: videoWidth,
              height: videoHeight,
              child: videoPlayer(width: videoWidth, height: videoHeight),
            ),
            if (!videoDetailController.isFileSource)
              Offstage(
                offstage: isFullScreen,
                child: _routeFadeTransition(
                  child: SizedBox(
                    width: width,
                    height: introHeight,
                    child: videoIntro(
                      width: width,
                      height: introHeight,
                      needRelated: false,
                      needCtr: false,
                    ),
                  ),
                ),
              ),
          ],
        ),
        Offstage(
          offstage: isFullScreen,
          child: _routeFadeTransition(
            child: SizedBox(
              width: max(0.0, size.width - width),
              height: size.height,
              child: Scaffold(
                key: _ownedKey(videoDetailController.childKey),
                resizeToAvoidBottomInset: false,
                backgroundColor: Colors.transparent,
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    buildTabBar(
                      introText: '相关视频',
                      showIntro: videoDetailController.isFileSource
                          ? true
                          : showIntro,
                      shouldShowSeasonPanel: showSeason,
                    ),
                    Expanded(
                      child: tabBarView(
                        controller: videoDetailController.tabCtr,
                        children: [
                          if (videoDetailController.isFileSource)
                            localIntroPanel()
                          else if (showIntro)
                            KeepAliveWrapper(
                              child: CustomScrollView(
                                key: const PageStorageKey(
                                  CommonIntroController,
                                ),
                                controller: videoDetailController
                                    .effectiveIntroScrollCtr,
                                slivers: [
                                  RelatedVideoPanel(
                                    key: videoRelatedKey,
                                    heroTag: heroTag,
                                  ),
                                ],
                              ),
                            ),
                          if (videoDetailController.showReply)
                            videoReplyPanel(),
                          if (showSeason) seasonPanel,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget get childWhenDisabledAlmostSquare => Obx(() {
    final isFullScreen = this.isFullScreen;
    return Scaffold(
      backgroundColor: themeData.scaffoldBackgroundColor,
      resizeToAvoidBottomInset: false,
      appBar: removeAppBar(isFullScreen)
          ? null
          : AppBar(backgroundColor: Colors.black, toolbarHeight: 0),
      body: Padding(
        padding: isFullScreen
            ? EdgeInsets.zero
            : padding.copyWith(top: 0, bottom: 0),
        child: childWhenDisabledAlmostSquareInner(isFullScreen),
      ),
    );
  });

  Widget childWhenDisabledAlmostSquareInner(bool isFullScreen) {
    if (enableVerticalExpand) {
      return Obx(() {
        if (videoDetailController.isVertical.value && !isPortrait) {
          return childSplit(9 / 16);
        }

        return _childWhenDisabledAlmostSquareInner(isFullScreen);
      });
    }

    return _childWhenDisabledAlmostSquareInner(isFullScreen);
  }

  Widget _childWhenDisabledAlmostSquareInner(bool isFullScreen) {
    final shouldShowSeasonPanel = _shouldShowSeasonPanel;
    final double height = maxHeight / 2.5;
    final videoHeight = isFullScreen
        ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
        : height;
    final bottomHeight = maxHeight - height - padding.top;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: maxWidth,
          height: videoHeight,
          child: videoPlayer(width: maxWidth, height: videoHeight),
        ),
        Offstage(
          offstage: isFullScreen,
          child: _routeFadeTransition(
            child: SizedBox(
              width: maxWidth - padding.horizontal,
              height: bottomHeight,
              child: Scaffold(
                key: _ownedKey(videoDetailController.childKey),
                resizeToAvoidBottomInset: false,
                backgroundColor: Colors.transparent,
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    buildTabBar(
                      needIndicator: false,
                      shouldShowSeasonPanel: shouldShowSeasonPanel,
                    ),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: videoIntro(
                              width: () {
                                double flex = 1;
                                if (videoDetailController.showReply) flex++;
                                if (shouldShowSeasonPanel) flex++;
                                return maxWidth / flex;
                              }(),
                              height: bottomHeight,
                            ),
                          ),
                          if (videoDetailController.showReply)
                            Expanded(child: videoReplyPanel()),
                          if (shouldShowSeasonPanel)
                            Expanded(child: seasonPanel),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  bool get _showCoverToolbarMore {
    final controller = videoDetailController.plPlayerController;
    // Keep an Rx dependency even when PiP retains the legacy toolbar.
    final preferences = controller.toolbarPreferences.value;
    return controller.isPipMode ||
        preferences.shows(ToolbarScene.videoNormal, ToolbarItem.more);
  }

  Widget get manualPlayerWidget => Obx(() {
    if (!videoDetailController.autoPlay) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AppBar(
              primary: false,
              elevation: 0,
              scrolledUnderElevation: 0,
              foregroundColor: Colors.white,
              backgroundColor: Colors.transparent,
              automaticallyImplyLeading: false,
              title: Row(
                children: [
                  SizedBox(
                    width: 42,
                    height: 34,
                    child: IconButton(
                      tooltip: '返回',
                      icon: const Icon(
                        FontAwesomeIcons.arrowLeft,
                        size: 15,
                        color: Colors.white,
                        shadows: [Shadow(blurRadius: 1.5, color: Colors.black)],
                      ),
                      onPressed: _popVideoRoute,
                    ),
                  ),
                  SizedBox(
                    width: 42,
                    height: 34,
                    child: IconButton(
                      tooltip: '返回主页',
                      icon: const Icon(
                        FontAwesomeIcons.house,
                        size: 15,
                        color: Colors.white,
                        shadows: [Shadow(blurRadius: 1.5, color: Colors.black)],
                      ),
                      onPressed:
                          videoDetailController.plPlayerController.onCloseAll,
                    ),
                  ),
                ],
              ),
              actions: [
                if (_showCoverToolbarMore)
                  _moreBtn(
                    Colors.white,
                    shadows: const [
                      Shadow(blurRadius: 1.5, color: Colors.black),
                    ],
                  ),
              ],
            ),
          ),
          Positioned(
            right: 12,
            bottom: 10,
            child: IconButton(
              tooltip: '播放',
              onPressed: handlePlay,
              icon: const PlayIcon(),
            ),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  });

  Widget _moreBtn(Color color, {List<Shadow>? shadows}) =>
      StaticPopupMenuButton(
        icon: Icon(size: 22, Icons.more_vert, color: color, shadows: shadows),
        itemBuilder: (BuildContext context) => <PopupMenuEntry>[
          PopupMenuItem(
            onTap: () => showToolbarSettings(
              this.context,
              initialScene: ToolbarScene.videoNormal,
            ),
            child: const Text('播放器顶部工具栏项目'),
          ),
          if (_canAdjustPageRatio)
            PopupMenuItem(
              onTap: _showPageRatio,
              child: const Text('页面比例'),
            ),
          PopupMenuItem(
            onTap: introController.viewLater,
            child: const Text('稍后再看'),
          ),
          if (videoDetailController.epId == null)
            PopupMenuItem(
              onTap: () => videoDetailController.showNoteList(context),
              child: const Text('查看笔记'),
            ),
          if (!videoDetailController.isFileSource)
            PopupMenuItem(
              onTap: () async {
                final pageContext = this.context;
                final confirmed = await showConfirmDialog(
                  context: pageContext,
                  title: const Text('确认缓存视频？'),
                  content: const Text('将打开离线缓存选择面板。'),
                );
                if (confirmed && pageContext.mounted) {
                  videoDetailController.onDownload(pageContext);
                }
              },
              child: const Text('缓存视频'),
            ),
          if (videoDetailController.cover.value.isNotEmpty)
            PopupMenuItem(
              onTap: () =>
                  ImageUtils.downloadImg([videoDetailController.cover.value]),
              child: const Text('保存封面'),
            ),
          if (!videoDetailController.isFileSource &&
              videoDetailController.isUgc)
            PopupMenuItem(
              onTap: videoDetailController.toAudioPage,
              child: const Text('听视频'),
            ),
          if (PlatformUtils.isMobile)
            PopupMenuItem(
              onTap: () => videoDetailController.plPlayerController
                  .setContinuePlayInBackground(
                    onEnable: _syncCurrentMediaSessionOnResume,
                  ),
              child: Obx(
                () => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('后台播放'),
                    IgnorePointer(
                      child: Switch(
                        value: videoDetailController
                            .plPlayerController
                            .continuePlayInBackground
                            .value,
                        onChanged: (_) {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
          PopupMenuItem(
            onTap: () => shutdownTimerService.showScheduleExitDialog(
              this.context,
              isFullScreen: false,
            ),
            child: const Text('定时关闭'),
          ),
          PopupMenuItem(
            onTap: () {
              if (!Accounts.main.isLogin) {
                SmartDialog.showToast('账号未登录');
              } else {
                PageUtils.reportVideo(videoDetailController.aid);
              }
            },
            child: const Text('举报'),
          ),
        ],
      );

  Widget plPlayer({
    required double width,
    required double height,
    bool isPipMode = false,
    bool isInAppPip = false,
  }) {
    if (!_isPageOwner) return const SizedBox.shrink();
    return Obx(() {
      final child =
          (!isPipMode && !_allowPlayerMount) ||
              (!isPipMode && !videoDetailController.videoState.value) ||
              !videoDetailController.autoPlay ||
              plPlayerController?.videoController == null
          ? const SizedBox.shrink()
          : PLVideoPlayer(
              maxWidth: width,
              maxHeight: height,
              isPipMode: isPipMode,
              isInAppPip: isInAppPip,
              plPlayerController: plPlayerController!,
              videoDetailController: videoDetailController,
              introController: introController,
              headerControl: HeaderControl(
                key: _ownedKey(videoDetailController.headerCtrKey),
                isPortrait: isPortrait,
                controller: videoDetailController.plPlayerController,
                videoDetailCtr: videoDetailController,
                introController: introController,
                heroTag: heroTag,
                onBack: _popVideoRoute,
              ),
              danmuWidget: isPipMode && pipNoDanmaku
                  ? null
                  : Obx(
                      () => PlDanmaku(
                        key: ValueKey(videoDetailController.cid.value),
                        isPipMode: isPipMode,
                        cid: videoDetailController.cid.value,
                        playerController: plPlayerController!,
                        isFullScreen: plPlayerController!.isFullScreen.value,
                        isFileSource: videoDetailController.isFileSource,
                        size: Size(width, height),
                      ),
                    ),
              showEpisodes: showEpisodes,
              showViewPoints: showViewPoints,
            );

      final player = StatefulBuilder(
        key: _ownedKey(videoDetailController.videoPlayerKey),
        builder: (_, _) => child,
      );
      return _pipRestoreInFlight
          ? IgnorePointer(child: Opacity(opacity: 0, child: player))
          : player;
    });
  }

  late ThemeData themeData;
  late bool isPortrait;
  late double maxWidth;
  late double maxHeight;
  bool isWindowMode = false;
  late EdgeInsets padding;

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    _onPopInvokedWithResult(didPop, result);
  }

  @override
  Widget build(BuildContext context) {
    _syncAndroidPredictiveBack();
    widget.session?.updateCurrentContent(
      videoType: videoDetailController.videoType,
      aid: videoDetailController.aid,
      bvid: videoDetailController.bvid,
      cid: videoDetailController.cid.value,
      seasonId: videoDetailController.seasonId,
      epId: videoDetailController.epId,
    );
    Widget child;
    if (videoDetailController.plPlayerController.isPipMode) {
      child = plPlayer(width: maxWidth, height: maxHeight, isPipMode: true);
    } else {
      final layoutType = defineVideoLayoutType(
        BoxConstraints.tightFor(width: maxWidth, height: maxHeight),
        horizontalScreen: videoDetailController.horizontalScreen,
        isVertical: videoDetailController.isVertical.value,
      );
      child = switch (layoutType) {
        .V => childWhenDisabled,
        .HLV || .HLH || .SH => childWhenDisabledLandscape,
        .HS || .SV => childWhenDisabledAlmostSquare,
      };
    }
    if (videoDetailController.plPlayerController.keyboardControl) {
      child = PlayerFocus(
        plPlayerController: videoDetailController.plPlayerController,
        introController: introController,
        onSendDanmaku: videoDetailController.showShootDanmakuSheet,
        focusNode: playerFocusNode,
        canPlay: () {
          if (videoDetailController.autoPlay) {
            return true;
          }
          handlePlay();
          return false;
        },
        onSkipSegment: videoDetailController.onSkipSegment,
        child: child,
      );
    }
    final page = videoDetailController.plPlayerController.darkVideoPage
        ? Theme(data: themeData, child: child)
        : child;
    return KeyedSubtree(key: _pageRootKey, child: page);
  }

  Widget buildTabBar({
    bool needIndicator = true,
    String? introText,
    bool showIntro = true,
    VoidCallback? onTap,
    required bool shouldShowSeasonPanel,
  }) {
    final tabs = [
      if (showIntro)
        videoDetailController.isFileSource ? '离线视频' : introText ?? '简介',
      if (videoDetailController.showReply) '评论',
      if (shouldShowSeasonPanel) '播放列表',
    ];
    final oldTabCtr = videoDetailController.tabCtr;
    final oldTabCtrDisposed = oldTabCtr.animation == null;
    if (oldTabCtr.length != tabs.length || oldTabCtrDisposed) {
      final initialIndex = tabs.isEmpty
          ? 0
          : oldTabCtr.index.clamp(0, tabs.length - 1);
      if (!oldTabCtrDisposed) {
        _disposeTabControllerAfterBuild(oldTabCtr);
      }
      videoDetailController.tabCtr = TabController(
        vsync: videoDetailController,
        length: tabs.length,
        initialIndex: initialIndex,
      );
    }

    final flag = !needIndicator || tabs.length == 1;
    Widget tabBar() => TabBar(
      labelColor: flag ? themeData.colorScheme.onSurface : null,
      indicator: flag ? const BoxDecoration() : null,
      padding: EdgeInsets.zero,
      controller: videoDetailController.tabCtr,
      labelStyle:
          TabBarTheme.of(context).labelStyle?.copyWith(fontSize: 13) ??
          const TextStyle(fontSize: 13),
      labelPadding: const EdgeInsets.symmetric(
        horizontal:
            VideoDetailLayoutMetrics.navigationTabLabelHorizontalPadding,
      ),
      dividerColor: Colors.transparent,
      dividerHeight: 0,
      onTap: (value) {
        // 切换 tab 归还键盘焦点给播放器（方向键恢复音量控制）
        if (value != videoDetailController.tabCtr.index) {
          playerFocusNode.requestFocus();
        }
        void animToTop() {
          if (onTap != null) {
            onTap();
            return;
          }
          String text = tabs[value];
          if (videoDetailController.isFileSource ||
              text == '简介' ||
              text == '相关视频') {
            videoDetailController.introScrollCtr?.animToTop();
          } else if (text.startsWith('评论')) {
            _videoReplyController.animateToTop();
          }
        }

        if (flag) {
          animToTop();
        } else if (!videoDetailController.tabCtr.indexIsChanging) {
          animToTop();
        }
      },
      tabs: tabs.map((text) {
        if (text == '评论') {
          return Obx(() {
            final count = _videoReplyController.count.value;
            return Tab(
              child: Text(
                '评论${count == -1 ? '' : ' ${NumUtils.numFormat(count)}'}',
                softWrap: false,
                overflow: .visible,
              ),
            );
          });
        } else {
          return Tab(child: Text(text, softWrap: false, overflow: .visible));
        }
      }).toList(),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: themeData.dividerColor.withValues(alpha: 0.1),
          ),
        ),
      ),
      child: SizedBox(
        height: VideoDetailLayoutMetrics.tabBarHeight,
        child: Row(
          children: [
            if (tabs.isEmpty)
              const Spacer()
            else
              Flexible(
                flex: VideoDetailLayoutMetrics.navigationTabRegionFlex(
                  tabs.length,
                ),
                child: tabBar(),
              ),
            Flexible(
              flex: 1,
              child: Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SizedBox(
                      width:
                          VideoDetailLayoutMetrics.navigationSendDanmakuWidth,
                      height:
                          VideoDetailLayoutMetrics.navigationSendDanmakuHeight,
                      child: TextButton(
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(EdgeInsets.zero),
                        ),
                        onPressed: videoDetailController.showShootDanmakuSheet,
                        child: Text(
                          '发弹幕',
                          style: TextStyle(
                            fontSize: 12,
                            color: themeData.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: VideoDetailLayoutMetrics
                          .navigationDanmakuToggleExtent,
                      height: VideoDetailLayoutMetrics
                          .navigationDanmakuToggleExtent,
                      child: Obx(() {
                        final ctr = videoDetailController.plPlayerController;
                        final enableShowDanmaku = ctr.enableShowDanmaku.value;
                        return IconButton(
                          onPressed: () {
                            final newVal = !enableShowDanmaku;
                            ctr.enableShowDanmaku.value = newVal;
                            if (!ctr.tempPlayerConf) {
                              GStorage.setting.put(
                                SettingBoxKey.enableShowDanmaku,
                                newVal,
                              );
                            }
                          },
                          icon: Icon(
                            size: 22,
                            enableShowDanmaku
                                ? CustomIcons.dm_on
                                : CustomIcons.dm_off,
                            color: enableShowDanmaku
                                ? themeData.colorScheme.secondary
                                : themeData.colorScheme.outline,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(
                      width: VideoDetailLayoutMetrics.navigationRightPadding,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget videoPlayer({required double width, required double height}) {
    final isFullScreen = this.isFullScreen;
    Widget coverImage(String source) => NetworkImgLayer(
      clip: false,
      src: source,
      width: width,
      height: height,
      cacheWidth: true,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      getPlaceHolder: () => Center(child: Image.asset(Assets.loading)),
    );
    Widget cover() => Obx(() => coverImage(videoDetailController.cover.value));
    return MouseRegion(
      onEnter: (_) => playerFocusNode.requestFocus(),
      child: Listener(
        onPointerDown: (_) => playerFocusNode.requestFocus(),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned.fill(child: ColoredBox(color: Colors.black)),

            plPlayer(width: width, height: height),
            Positioned.fill(
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  Obx(() {
                    final isManualPoster = !videoDetailController.autoPlay;
                    final currentCid = videoDetailController.cid.value;
                    final playerController =
                        videoDetailController.plPlayerController;
                    final sourceRevision =
                        playerController.sourceRevision.value;
                    final isCurrentPipReturnPoster = _isPipReturnPosterCurrent(
                      currentCid,
                      sourceRevision,
                    );
                    if (_pipReturnPosterVisible && !isCurrentPipReturnPoster) {
                      _schedulePipReturnPosterRetirement(
                        _pipReturnPresentationGeneration,
                        currentCid,
                        sourceRevision,
                      );
                    }
                    if (!isManualPoster && !isCurrentPipReturnPoster) {
                      return const SizedBox.shrink();
                    }
                    final canStartPlayback =
                        isManualPoster && !isCurrentPipReturnPoster;
                    final reducedMotion =
                        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
                    final presentationGeneration =
                        _pipReturnPresentationGeneration;
                    return Positioned.fill(
                      child: IgnorePointer(
                        ignoring: !canStartPlayback,
                        child: ExcludeSemantics(
                          excluding: !canStartPlayback,
                          child: AnimatedOpacity(
                            opacity:
                                isCurrentPipReturnPoster &&
                                    _pipReturnPosterFading
                                ? 0
                                : 1,
                            duration: isCurrentPipReturnPoster
                                ? reducedMotion
                                      ? const Duration(milliseconds: 100)
                                      : _pipReturnPosterFadeDuration
                                : Duration.zero,
                            curve: Curves.easeOutCubic,
                            onEnd: isCurrentPipReturnPoster
                                ? () => _finishPipReturnPosterFade(
                                    presentationGeneration,
                                    currentCid,
                                    sourceRevision,
                                  )
                                : null,
                            child: _routeFadeTransition(
                              child: GestureDetector(
                                onTap: canStartPlayback ? handlePlay : null,
                                behavior: .opaque,
                                child: ClipRect(
                                  child: isCurrentPipReturnPoster
                                      ? coverImage(_pipReturnPosterCover!)
                                      : cover(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                  _routeFadeTransition(child: manualPlayerWidget),

                  if (videoDetailController.plPlayerController.enableBlock ||
                      Pref.enableLocalAdDetection ||
                      videoDetailController.continuePlayingPart)
                    Positioned(
                      left: 16,
                      bottom: isFullScreen ? max(75, maxHeight * 0.25) : 75,
                      width: MediaQuery.textScalerOf(context).scale(120),
                      child: _routeFadeTransition(
                        child: ExcludeSemantics(
                          child: AnimatedList(
                            padding: EdgeInsets.zero,
                            key: _ownedKey(videoDetailController.listKey),
                            reverse: true,
                            shrinkWrap: true,
                            initialItemCount:
                                videoDetailController.listData.length,
                            itemBuilder: (context, index, animation) {
                              return videoDetailController.buildItem(
                                videoDetailController.listData[index],
                                animation,
                              );
                            },
                          ),
                        ),
                      ),
                    ),

                  // for debug
                  // Positioned(
                  //   right: 16,
                  //   bottom: 75,
                  //   child: FilledButton.tonal(
                  //     onPressed: () {
                  //       videoDetailController.onAddItem(
                  //         SegmentModel(
                  //           UUID: '',
                  //           segmentType:
                  //               SegmentType.values[Utils.random.nextInt(
                  //                 SegmentType.values.length,
                  //               )],
                  //           segment: Pair(first: 0, second: 0),
                  //           skipType: SkipType.alwaysSkip,
                  //         ),
                  //       );
                  //     },
                  //     child: const Text('skip'),
                  //   ),
                  // ),
                  // Positioned(
                  //   right: 16,
                  //   bottom: 120,
                  //   child: FilledButton.tonal(
                  //     onPressed: () {
                  //       videoDetailController.onAddItem(2);
                  //     },
                  //     child: const Text('index'),
                  //   ),
                  // ),
                  _routeFadeTransition(
                    child: Obx(() {
                      if (videoDetailController.showSteinEdgeInfo.value) {
                        try {
                          return Align(
                            alignment: Alignment.bottomCenter,
                            child: Padding(
                              padding: EdgeInsets.only(
                                left: 16,
                                right: 16,
                                bottom:
                                    plPlayerController?.showControls.value ==
                                        true
                                    ? 75
                                    : 16,
                              ),
                              child: Wrap(
                                spacing: 25,
                                runSpacing: 10,
                                children: videoDetailController
                                    .steinEdgeInfo!
                                    .edges!
                                    .questions!
                                    .first
                                    .choices!
                                    .map((item) {
                                      return FilledButton.tonal(
                                        style: FilledButton.styleFrom(
                                          shape: const RoundedRectangleBorder(
                                            borderRadius: .all(.circular(6)),
                                          ),
                                          backgroundColor: themeData
                                              .colorScheme
                                              .secondaryContainer
                                              .withValues(alpha: 0.8),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 15,
                                            vertical: 10,
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () async {
                                          final changed =
                                              await ugcIntroController
                                                  .onChangeEpisode(
                                                    item,
                                                    isStein: true,
                                                  );
                                          if (changed) {
                                            await videoDetailController
                                                .getSteinEdgeInfo(item.id);
                                          }
                                        },
                                        child: Text(item.option!),
                                      );
                                    })
                                    .toList(),
                              ),
                            ),
                          );
                        } catch (e) {
                          if (kDebugMode) debugPrint('build stein edges: $e');
                          return const SizedBox.shrink();
                        }
                      }
                      return const SizedBox.shrink();
                    }),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget localIntroPanel({bool needCtr = true}) {
    return KeyboardScrollable(
      controller: () => needCtr
          ? videoDetailController.effectiveIntroScrollCtr
          : videoDetailController.scrollCtr,
      child: CustomScrollView(
        controller: needCtr
            ? videoDetailController.effectiveIntroScrollCtr
            : null,
        physics: !needCtr ? platformAlwaysClampingPhysics : null,
        key: const PageStorageKey(CommonIntroController),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.only(top: 7, bottom: padding.bottom + 100),
            sliver: LocalIntroPanel(key: videoRelatedKey, heroTag: heroTag),
          ),
        ],
      ),
    );
  }

  Widget videoIntro({
    double? width,
    double? height,
    bool? isHorizontal,
    bool needRelated = true,
    bool needCtr = true,
    bool isNested = false,
  }) {
    if (videoDetailController.isFileSource) {
      return localIntroPanel(needCtr: needCtr);
    }
    Widget introPanel() {
      Widget child = CustomScrollView(
        key: const PageStorageKey(CommonIntroController),
        controller: needCtr
            ? videoDetailController.effectiveIntroScrollCtr
            : null,
        physics: !needCtr ? platformAlwaysClampingPhysics : null,
        slivers: [
          if (videoDetailController.isUgc) ...[
            UgcIntroPanel(
              key: videoIntroKey,
              heroTag: heroTag,
              showAiBottomSheet: showAiBottomSheet,
              showAiChatBottomSheet: showAiChatBottomSheet,
              showEpisodes: showEpisodes,
              onShowMemberPage: onShowMemberPage,
              isPortrait: isPortrait,
              isHorizontal: isHorizontal ?? width! / height! >= kScreenRatio,
            ),
            if (needRelated && videoDetailController.showRelatedVideo) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: Style.safeSpace),
                  child: Divider(
                    height: 1,
                    indent: 12,
                    endIndent: 12,
                    color: themeData.colorScheme.outline.withValues(
                      alpha: 0.08,
                    ),
                  ),
                ),
              ),
              RelatedVideoPanel(key: videoRelatedKey, heroTag: heroTag),
            ],
          ] else
            PgcIntroPage(
              key: videoIntroKey,
              heroTag: heroTag,
              cid: videoDetailController.cid.value,
              showEpisodes: showEpisodes,
              showIntroDetail: showIntroDetail,
              maxWidth: width ?? maxWidth,
              isLandscape: !isPortrait,
            ),
          SliverToBoxAdapter(
            child: SizedBox(
              height:
                  (videoDetailController.isPlayAll && !isPortrait
                      ? 80
                      : Style.safeSpace) +
                  padding.bottom,
            ),
          ),
        ],
      );
      if (isNested) {
        child = ExtendedVisibilityDetector(
          uniqueKey: const Key('intro-panel'),
          child: child,
        );
      }
      return KeepAliveWrapper(
        child: KeyboardScrollable(
          controller: () => needCtr
              ? videoDetailController.effectiveIntroScrollCtr
              : videoDetailController.scrollCtr,
          child: child,
        ),
      );
    }

    if (videoDetailController.isPlayAll) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          introPanel(),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12 + padding.bottom,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => videoDetailController.showMediaListPanel(context),
                borderRadius: const BorderRadius.all(Radius.circular(14)),
                child: Container(
                  height: 54,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: themeData.colorScheme.secondaryContainer.withValues(
                      alpha: 0.95,
                    ),
                    borderRadius: const BorderRadius.all(Radius.circular(14)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.playlist_play, size: 24),
                      const SizedBox(width: 10),
                      Text(
                        videoDetailController.watchLaterTitle,
                        style: TextStyle(
                          color: themeData.colorScheme.onSecondaryContainer,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const Spacer(),
                      const Icon(Icons.keyboard_arrow_up_rounded, size: 26),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return introPanel();
  }

  int _safeSeasonIndex(int index, int sectionLength) {
    if (sectionLength <= 0) {
      return 0;
    }
    return max(0, min(index, sectionLength - 1));
  }

  Widget get seasonPanel {
    if (videoDetailController.isUgc) return ugcSeasonPanel;
    return pgcSeasonPanel;
  }

  Widget get pgcSeasonPanel {
    if (!pgcIntroController.pgcItem.hasEpisodes) {
      return const SizedBox.shrink();
    }
    Widget child = EpisodePanel(
      enableSlide: false,
      type: EpisodeType.pgc,
      isSidePanel: true,
      introController: pgcIntroController,
    );
    final seasons = pgcIntroController.pgcItem.seasons;
    if (pgcIntroController.pgcItem.hasSeasons && seasons != null) {
      child = Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 8, right: 12),
            child: pgc.SeasonPanel(
              seasons: seasons,
              pgcController: pgcIntroController,
              onSeasonChanged: () {
                if (mounted) setState(() {});
              },
            ),
          ),
          Expanded(child: child),
        ],
      );
    }
    return KeepAliveWrapper(child: child);
  }

  Widget get ugcSeasonPanel {
    final videoDetail = ugcIntroController.videoDetail.value;
    return KeepAliveWrapper(
      child: Column(
        children: [
          if ((videoDetail.pages?.length ?? 0) > 1)
            if (videoDetail.ugcSeason != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: PagesPanel(
                  heroTag: heroTag,
                  ugcIntroController: ugcIntroController,
                  bvid: ugcIntroController.bvid,
                  showEpisodes: showEpisodes,
                ),
              )
            else
              Expanded(
                child: Obx(() {
                  final currentDetail = ugcIntroController.videoDetail.value;
                  return EpisodePanel(
                    key: ValueKey(
                      'part-${currentDetail.bvid}-'
                      '${currentDetail.pages?.map((item) => item.cid).join(',')}',
                    ),
                    enableSlide: false,
                    type: EpisodeType.part,
                    isSidePanel: true,
                    introController: ugcIntroController,
                    onReverse: () => onReversePlay(isSeason: false),
                  );
                }),
              ),
          if (videoDetail.ugcSeason != null) ...[
            if ((videoDetail.pages?.length ?? 0) > 1) ...[
              const SizedBox(height: 8),
              Divider(
                height: 1,
                color: themeData.colorScheme.outline.withValues(alpha: 0.1),
              ),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Obx(
                () => SeasonPanel(
                  key: ValueKey(introController.videoDetail.value),
                  heroTag: heroTag,
                  canTap: false,
                  showEpisodes: showEpisodes,
                  ugcIntroController: ugcIntroController,
                ),
              ),
            ),
            Expanded(
              child: Obx(() {
                final currentDetail = ugcIntroController.videoDetail.value;
                final sections = currentDetail.ugcSeason?.sections;
                if (sections == null || sections.isEmpty) {
                  return const SizedBox.shrink();
                }
                return EpisodePanel(
                  key: ValueKey(
                    'season-${videoDetailController.bvid}-'
                    '${currentDetail.ugcSeason?.id}-'
                    '${sections.map((item) => item.id).join(',')}',
                  ),
                  enableSlide: false,
                  type: EpisodeType.season,
                  isSidePanel: true,
                  introController: ugcIntroController,
                  onReverse: () => onReversePlay(isSeason: true),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }

  Widget videoReplyPanel({bool isNested = false}) => VideoReplyPanel(
    key: videoReplyPanelKey,
    isNested: isNested,
    heroTag: heroTag,
    pageScrollController: isNested ? videoDetailController.scrollCtr : null,
  );

  // ai总结
  void showAiBottomSheet() {
    videoDetailController.childKey.currentState?.showBottomSheet(
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(),
      (context) =>
          AiConclusionPanel(item: ugcIntroController.aiConclusionResult!),
    );
  }

  // ai字幕分析
  void showAiChatBottomSheet() {
    videoDetailController.childKey.currentState?.showBottomSheet(
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(),
      (context) => AiChatPage(heroTag: heroTag),
    );
  }

  void showIntroDetail(
    PgcInfoModel videoDetail,
    List<VideoTagItem>? videoTags,
  ) {
    videoDetailController.childKey.currentState?.showBottomSheet(
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(),
      (context) => PgcIntroPanel(item: videoDetail, videoTags: videoTags),
    );
  }

  void showEpisodes({EpisodeType? type, PgcEpisodeType? episodeType}) {
    final isFullScreen = this.isFullScreen;
    if (type == null) {
      videoDetailController.showMediaListPanel(context);
      return;
    }
    Widget listSheetContent({bool enableSlide = true}) {
      return EpisodePanel(
        type: type,
        episodeType: episodeType,
        isSidePanel: false,
        introController: introController,
        enableSlide: enableSlide,
        onReverse: () => onReversePlay(isSeason: type == EpisodeType.season),
      );
    }

    if (isFullScreen || videoDetailController.showVideoSheet) {
      final child = listSheetContent(enableSlide: false);
      PageUtils.showVideoBottomSheet(
        context,
        child: videoDetailController.plPlayerController.darkVideoPage
            ? Theme(data: themeData, child: child)
            : child,
      );
    } else {
      videoDetailController.childKey.currentState?.showBottomSheet(
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(),
        (context) => listSheetContent(),
      );
    }
  }

  void onReversePlay({required bool isSeason}) {
    if (isSeason && videoDetailController.isPlayAll) {
      SmartDialog.showToast('当前为播放全部，合集不支持倒序');
      return;
    }

    final videoDetail = ugcIntroController.videoDetail.value;
    if (isSeason) {
      final sections = videoDetail.ugcSeason?.sections;
      if (sections == null || sections.isEmpty) {
        return;
      }
      final safeSeasonIndex = _safeSeasonIndex(
        videoDetailController.seasonIndex.value,
        sections.length,
      );
      if (videoDetailController.seasonIndex.value != safeSeasonIndex) {
        videoDetailController.seasonIndex.value = safeSeasonIndex;
      }
      final item = sections[safeSeasonIndex];
      final itemEpisodes = item.episodes;
      if (itemEpisodes == null || itemEpisodes.isEmpty) {
        return;
      }
      final nextOrder = item.listOrder.next;
      _applyListOrder(
        nextOrder: nextOrder,
        list: itemEpisodes,
        getList: () => item.episodes,
        setList: (v) => item.episodes = v,
        backup: item.originalEpisodes,
        setBackup: (v) => item.originalEpisodes = v,
        setOrder: (v) => item.listOrder = v,
      );
      // refresh or switch episode
      if (!videoDetailController.plPlayerController.reverseFromFirst ||
          nextOrder.isShuffle) {
        videoDetailController
          ..seasonIndex.refresh()
          ..cid.refresh();
      } else {
        final episode = item.episodes!.first;
        if (episode.cid != videoDetailController.cid.value) {
          ugcIntroController.onChangeEpisode(episode);
          videoDetailController.seasonCid = episode.cid;
        } else {
          videoDetailController
            ..seasonIndex.refresh()
            ..cid.refresh();
        }
      }
    } else {
      final nextOrder = videoDetail.listOrder.next;
      _applyListOrder(
        nextOrder: nextOrder,
        list: videoDetail.pages!,
        getList: () => videoDetail.pages,
        setList: (v) => videoDetail.pages = v,
        backup: videoDetail.originalPages,
        setBackup: (v) => videoDetail.originalPages = v,
        setOrder: (v) => videoDetail.listOrder = v,
      );
      if (!videoDetailController.plPlayerController.reverseFromFirst ||
          nextOrder.isShuffle) {
        videoDetailController.cid.refresh();
      } else {
        final episode = videoDetail.pages!.first;
        if (episode.cid != videoDetailController.cid.value) {
          ugcIntroController.onChangeEpisode(episode);
        } else {
          videoDetailController.cid.refresh();
        }
      }
    }
    // Pass the mutated detail explicitly so the controller derives the
    // seasonIndex from the same ordering that the panel just displayed.
    ugcIntroController.updateIndex(data: videoDetail, force: true);
  }

  void _applyListOrder<T>({
    required ListOrder nextOrder,
    required List<T> list,
    required List<T>? Function() getList,
    required void Function(List<T>) setList,
    required List<T>? backup,
    required void Function(List<T>?) setBackup,
    required void Function(ListOrder) setOrder,
  }) {
    if (nextOrder.isShuffle) {
      // entering shuffle: backup then shuffle
      setBackup(List.of(list));
      list.shuffle();
    } else if (nextOrder.isDesc) {
      if (backup != null) {
        // shuffle → desc: restore backup then reverse
        setList(backup.reversed.toList());
        setBackup(null);
      } else {
        // asc → desc: reverse current
        setList(list.reversed.toList());
      }
    } else {
      // nextOrder == asc
      if (backup != null) {
        // shuffle → asc: restore backup
        setList(List.of(backup));
        setBackup(null);
      } else {
        // desc → asc: reverse current
        setList(list.reversed.toList());
      }
    }
    setOrder(nextOrder);
  }

  void showViewPoints() {
    if (isFullScreen || videoDetailController.showVideoSheet) {
      final child = ViewPointsPage(
        enableSlide: false,
        videoDetailController: videoDetailController,
        plPlayerController: plPlayerController,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: videoDetailController.plPlayerController.darkVideoPage
            ? Theme(data: themeData, child: child)
            : child,
      );
    } else {
      videoDetailController.childKey.currentState?.showBottomSheet(
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(),
        (context) => ViewPointsPage(
          videoDetailController: videoDetailController,
          plPlayerController: plPlayerController,
        ),
      );
    }
  }

  void _onPopInvokedWithResult(bool didPop, result) {
    if (!didPop && _fullScreenExitSettling) {
      _pendingPopAfterFullScreenExit = true;
      return;
    }
    final returningToVideoPage = _isReturningToVideoPageInStack();
    if (didPop && Platform.isAndroid) {
      // 参考上游逻辑：返回时立即强制清空 Auto-PiP 状态，切断系统自动进入的时机，防止误触
      plPlayerController?.disableAutoEnterPip();
    }
    if (didPop) {
      final manual = _manualPipRequested;
      _manualPipRequested = false;
      _startInAppPipIfNeeded(manual: manual);
      // 消费 didPopNext else 分支设的重试标志（用户真的继续 pop 了）。
      // 立即调用通常足够（didPopNext 已同步关闭其他 PiP，playerInit 多半已完成）；
      // 若立即失败（rapid back press 时 playerInit 还在 await，playerStatus 不是 playing），
      // 延迟到下一帧再试一次，那时 playerInit 已完成、playerStatus=playing。
      if (_pipRetryPending) {
        final needDeferredRetry = !_isEnteringPipMode;
        _pipRetryPending = false;
        if (needDeferredRetry) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) {
              return;
            }
            _startInAppPipIfNeeded();
          });
        }
      }
    } else {
      _manualPipRequested = false;
    }
    videoDetailController.plPlayerController.onPopInvokedWithResult(
      didPop,
      result,
      // 当前页被 pop 掉，但下层仍是另一个视频页时，播放器单例的 owner
      // 会在 didPopNext 中切回可见页面；这里不能再由旧页面去 pause 共享播放器。
      pauseOnPop: !_isEnteringPipMode && !returningToVideoPage,
    );
  }

  void _popVideoRoute() {
    if (_fullScreenExitSettling) {
      _pendingPopAfterFullScreenExit = true;
      return;
    }
    unawaited(Navigator.of(context).maybePop());
  }

  @override
  void didChangeMetrics() {
    _viewMetricsGeneration++;
    if (!_fullScreenExitSettling || _fullScreenExitAwaitingStateChange) {
      return;
    }
    _fullScreenExitSettleTracker.reset();
    _scheduleFullScreenExitSettleCheck(_fullScreenExitSettleGeneration);
  }

  bool _isReturningToVideoPageInStack() {
    final previousRoute = Get.previousRoute;
    return VideoStackManager.getCount() > 1 &&
        previousRoute.startsWith('/video');
  }

  bool _canUseInAppPipExit() {
    if (!Pref.enableInAppPip ||
        PageUtils.isOpeningVideoRoute ||
        PipOverlayService.isInPipMode ||
        LivePipOverlayService.isInPipMode ||
        Get.currentRoute == '/audio' ||
        !videoDetailController.autoPlay) {
      return false;
    }
    final controller =
        plPlayerController ?? videoDetailController.plPlayerController;
    if (controller.videoController == null ||
        controller.isDesktopPip ||
        controller.isPipMode ||
        controller.playerStatus.value != PlayerStatus.playing) {
      return false;
    }
    final previousRoute = Get.previousRoute;
    return !VideoStackManager.isReturningToVideo() ||
        (!previousRoute.startsWith('/video') &&
            !previousRoute.startsWith('/liveRoom'));
  }

  Future<void> _enterInAppPipManually() async {
    if (!mounted || _isEnteringPipMode || _manualPipRequested) {
      return;
    }
    plPlayerController ??= videoDetailController.plPlayerController;
    final controller = plPlayerController!;
    if (controller.isFullScreen.value) {
      await controller.triggerFullScreen(status: false);
      if (!mounted) return;
      await PipOverlayService.awaitLayoutSettled(() => _canPopPage);
      if (!mounted) return;
    }
    if (controller.videoController != null &&
        !controller.playerStatus.isPlaying) {
      await controller.play(
        repeat: controller.playerStatus.isCompleted,
        userInitiated: true,
      );
      if (!mounted) return;
    }
    if (!_canPopPage || !_shouldStartInAppPip(manual: true)) {
      SmartDialog.showToast('当前无法进入小窗');
      return;
    }
    if (PipOverlayService.removeNestedVideoLikeRoutesBelow(context) > 0) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    _manualPipRequested = true;
    unawaited(Navigator.of(context).maybePop());
  }

  bool _shouldStartInAppPip({bool manual = false}) {
    _logSponsorBlock(
      'Checking PiP: count=${VideoStackManager.getCount()}, previousRoute=${Get.previousRoute}',
    );
    if (!manual && !Pref.enableInAppPip) {
      _logSponsorBlock('Reject PiP: in-app PiP is disabled in settings');
      return false;
    }
    if (PageUtils.isOpeningVideoRoute) {
      _logSponsorBlock('Reject PiP: entering another video detail route');
      return false;
    }
    if (PipOverlayService.isInPipMode || LivePipOverlayService.isInPipMode) {
      _logSponsorBlock('Reject PiP: another PiP overlay is already active');
      return false;
    }
    plPlayerController ??= videoDetailController.plPlayerController;
    final controller = plPlayerController;
    if (controller == null || controller.videoController == null) {
      _logSponsorBlock('Reject PiP: controller or videoController is null');
      return false;
    }
    if (controller.isDesktopPip || controller.isPipMode) {
      _logSponsorBlock(
        'Reject PiP: isDesktopPip=${controller.isDesktopPip}, isPipMode=${controller.isPipMode}',
      );
      return false;
    }
    if (controller.playerStatus.value != PlayerStatus.playing) {
      _logSponsorBlock('Reject PiP: video is paused');
      return false;
    }
    if (!videoDetailController.autoPlay) {
      _logSponsorBlock('Reject PiP: autoPlay is false');
      return false;
    }

    // 如果即将进入听视频界面，不开启小窗
    if (Get.currentRoute == '/audio') {
      _logSponsorBlock('Reject PiP: Navigating to audio page');
      return false;
    }
    final prevRoute = Get.previousRoute;
    if (!manual && VideoStackManager.isReturningToVideo()) {
      // 如果返回的页面不是视频或直播详情页，允许开启小窗
      if (!prevRoute.startsWith('/video') &&
          !prevRoute.startsWith('/liveRoom')) {
        _logSponsorBlock(
          'Allowing PiP: Returning to non-video page ($prevRoute)',
        );
      } else {
        _logSponsorBlock(
          'Reject PiP: isReturningToVideo is true (Stack Count = ${VideoStackManager.getCount()}, Previous = $prevRoute)',
        );
        return false;
      }
    }
    return true;
  }

  void _startInAppPipIfNeeded({bool manual = false}) {
    if (_isEnteringPipMode || _pendingPipStart != null) {
      return;
    }
    if (!_shouldStartInAppPip(manual: manual)) {
      return;
    }

    // 设置标志，防止 didPushNext 清理 SponsorBlock 数据
    _isEnteringPipMode = true;
    _logSponsorBlock(
      'Starting PiP mode, segmentList.length: ${videoDetailController.segmentList.length}',
    );

    // 设置控制器标志，防止 onClose 清理资源
    videoDetailController.isEnteringPip = true;

    // 保存所有相关控制器
    final additionalControllers = <String, dynamic>{};
    if (videoDetailController.showReply) {
      try {
        final replyController = Get.find<VideoReplyController>(tag: heroTag)
          ..isEnteringPip = true;
        additionalControllers['reply'] = replyController;
      } catch (_) {}
    }
    if (videoDetailController.isFileSource) {
      try {
        final intro = Get.find<LocalIntroController>(tag: heroTag)
          ..isEnteringPip = true;
        additionalControllers['intro'] = intro;
      } catch (_) {}
    } else if (videoDetailController.isUgc) {
      try {
        final intro = Get.find<UgcIntroController>(tag: heroTag)
          ..isEnteringPip = true;
        additionalControllers['intro'] = intro;
      } catch (_) {}
    } else {
      try {
        final intro = Get.find<PgcIntroController>(tag: heroTag)
          ..isEnteringPip = true;
        additionalControllers['intro'] = intro;
      } catch (_) {}
    }
    _logSponsorBlock(
      'Saved ${additionalControllers.length} additional controllers',
    );

    // Capture before a predictive-back pop can remove the page player from
    // the render tree. A failed capture still falls back to an active PiP.
    final sourceRect = _playerRect();

    void handleStartFailure() {
      _logSponsorBlock('PiP overlay failed to start');
      _resetEnteringPipFlags();
      if (mounted) {
        videoDetailController.videoState.value = true;
      }
      if (!mounted) {
        _handleInAppPipCloseCleanup();
      }
    }

    void startPip() {
      final started = PipOverlayService.startPip(
        plPlayerController: plPlayerController!,
        controller: videoDetailController,
        additionalControllers: additionalControllers,
        context: context,
        sourceRect: sourceRect,
        videoPlayerBuilder: (_, w, h) => PipMiniVideoContent(
          plPlayerController: plPlayerController!,
          transition: PipOverlayService.transition,
          danmuWidget: pipNoDanmaku
              ? null
              : Obx(
                  () => PlDanmaku(
                    key: ValueKey(videoDetailController.cid.value),
                    isPipMode: true,
                    cid: videoDetailController.cid.value,
                    playerController: plPlayerController!,
                    isFullScreen: false,
                    isFileSource: videoDetailController.isFileSource,
                    size: Size(w, h),
                  ),
                ),
        ),
        onClose: () {
          _isEnteringPipMode = false;
          if (mounted) {
            videoDetailController.videoState.value = true;
          }
          _logSponsorBlock('PiP closed by user');
          _handleInAppPipCloseCleanup();
        },
        onTapToReturn: () {
          // 不取消 position subscription，让它在新页面继续工作
          _logSponsorBlock(
            'Returning from PiP, positionSubscription will be preserved',
          );
          final currentPosition = plPlayerController?.position.value;
          final args = Map<String, dynamic>.from(videoDetailController.args);
          final progress = currentPosition == null
              ? videoDetailController.playedTime?.inMilliseconds
              : currentPosition * 1000;
          if (progress != null) {
            args['progress'] = progress;
          }
          args['fromPip'] = true;

          // 重置标志
          _isEnteringPipMode = false;
          _logSponsorBlock(
            'Tap to return from PiP, args contains: bvid=${args['bvid']}, cid=${args['cid']}, heroTag=${args['heroTag']}, title=${args['title']}, segmentList.length: ${videoDetailController.segmentList.length}',
          );

          Get.toNamed('/videoV', arguments: args, preventDuplicates: false);
        },
        onStartFailed: handleStartFailure,
        onOverlayInserted: () {
          if (mounted) {
            // The overlay begins at the page player's current rect. Hide the
            // source only after that layer exists, avoiding a duplicate frame.
            videoDetailController.videoState.value = false;
          }
        },
      );

      if (!started) {
        handleStartFailure();
        return;
      }

      // 不需要重新初始化 SponsorBlock，因为 positionSubscription 已经存在并在工作
      // 重新调用 initSkip() 会取消并重新创建 subscription，可能导致失效
      _logSponsorBlock('PiP started, positionSubscription preserved');
    }

    startPip();
  }

  void _runPendingPipStart() {
    final animation = _pendingPipRouteAnimation;
    final listener = _pendingPipRouteListener;
    if (animation != null && listener != null) {
      animation.removeStatusListener(listener);
    }
    _pendingPipRouteAnimation = null;
    _pendingPipRouteListener = null;
    final start = _pendingPipStart;
    _pendingPipStart = null;
    start?.call();
  }

  void _handleInAppPipCloseCleanup() {
    if (videoDetailController.plPlayerController.isCloseAll) {
      return;
    }
    if (Platform.isAndroid && !videoDetailController.setSystemBrightness) {
      ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
    }
    if (videoDetailController.isCurrentPlayerSource) {
      PlPlayerController.setPlayCallBack(null);
    }
    videoPlayerServiceHandler?.onVideoDetailDispose(heroTag);
    plPlayerController ??= videoDetailController.plPlayerController;
    if (plPlayerController != null) {
      videoDetailController
        ..makeHeartBeat()
        ..syncCompletedProgressForCurrentVideo(
          fallbackDuration:
              plPlayerController!.videoPlayerController?.state.duration,
        );
      if (mounted) {
        if (videoDetailController.isCurrentPlayerSource) {
          plPlayerController!.pause();
          videoDetailController.playerStatus = PlayerStatus.paused;
        }
      } else {
        plPlayerController!.dispose();
      }
    } else {
      PlPlayerController.updatePlayCount();
    }
  }

  void _syncCurrentMediaSessionOnResume() {
    if (videoPlayerServiceHandler == null) {
      return;
    }

    if (videoDetailController.isFileSource) {
      localIntroController.onVideoDetailChange(videoDetailController.entry);
      return;
    }

    if (videoDetailController.isUgc) {
      videoPlayerServiceHandler?.onVideoDetailChange(
        ugcIntroController.videoDetail.value,
        videoDetailController.cid.value,
        heroTag,
      );
      return;
    }

    pgcIntroController.queryVideoIntro();
  }

  void onShowMemberPage(int? mid) {
    videoDetailController.childKey.currentState?.showBottomSheet(
      shape: const RoundedRectangleBorder(),
      constraints: const BoxConstraints(),
      (context) {
        return HorizontalMemberPage(
          mid: mid,
          videoDetailController: videoDetailController,
          ugcIntroController: ugcIntroController,
        );
      },
    );
  }
}
