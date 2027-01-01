import 'package:PiliMax/pilimax/services/playback/player_diagnostics.dart';
import 'package:PiliMax/pilimax/services/playback/parallel_media_proxy.dart';
import 'package:PiliMax/pilimax/http/system_proxy_config.dart';
import 'package:PiliMax/pilimax/services/crash/crash_reporter.dart';
import 'package:PiliMax/plugin/pl_player/utils/vod_saving.dart';
import 'package:PiliMax/plugin/pl_player/utils/vod_video_restore.dart';
import 'package:PiliMax/plugin/pl_player/utils/live_progress.dart';
import 'package:PiliMax/pilimax/services/crash/crash_breadcrumbs.dart';

import 'dart:async'
    show Completer, StreamSubscription, TimeoutException, Timer, unawaited;
import 'dart:convert' show ascii;
import 'dart:io' show Platform;
import 'dart:math' show max, min;
import 'dart:ui' as ui;

import 'package:PiliMax/common/assets.dart';
import 'package:PiliMax/http/browser_ua.dart';
import 'package:PiliMax/http/constants.dart';
import 'package:PiliMax/http/loading_state.dart' show LoadingState, Success;
import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/models/common/account_type.dart';
import 'package:PiliMax/models/common/audio_normalization.dart';
import 'package:PiliMax/pilimax/models/common/dm_chart_source.dart';
import 'package:PiliMax/models/common/super_resolution_type.dart';
import 'package:PiliMax/models/common/video/video_type.dart';
import 'package:PiliMax/models/user/danmaku_rule.dart';
import 'package:PiliMax/models/video/play/url.dart';
import 'package:PiliMax/models_new/video/video_shot/data.dart';
import 'package:PiliMax/pages/danmaku/danmaku_model.dart';
import 'package:PiliMax/pages/setting/models/play_settings.dart'
    show kMaxVolume;
import 'package:PiliMax/pages/sponsor_block/block_mixin.dart';
import 'package:PiliMax/plugin/pl_player/models/data_source.dart';
import 'package:PiliMax/plugin/pl_player/models/data_status.dart';
import 'package:PiliMax/plugin/pl_player/models/double_tap_type.dart';
import 'package:PiliMax/plugin/pl_player/models/duration.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_layout.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:PiliMax/plugin/pl_player/models/heart_beat_type.dart';
import 'package:PiliMax/plugin/pl_player/models/playback_resume.dart';
import 'package:PiliMax/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliMax/plugin/pl_player/models/play_status.dart';
import 'package:PiliMax/plugin/pl_player/models/speed_lock_hint.dart';
import 'package:PiliMax/plugin/pl_player/models/speed_lock_state.dart';
import 'package:PiliMax/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliMax/plugin/pl_player/widgets/screenshot_layout.dart';
import 'package:PiliMax/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliMax/pilimax/plugin/pl_player/pl_player_source_coordinator.dart';
import 'package:PiliMax/pilimax/plugin/pl_player/pl_player_source_error_policy.dart';
import 'package:PiliMax/pilimax/plugin/pl_player/preview_request_coordinator.dart';
import 'package:PiliMax/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliMax/pilimax/services/live_pip_overlay_service.dart';
import 'package:PiliMax/pilimax/services/pip_overlay_service.dart';
import 'package:PiliMax/pilimax/services/playback/trial_quality_policy.dart';
import 'package:PiliMax/services/service_locator.dart';
import 'package:PiliMax/services/shutdown_timer_service.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/utils/android/android_helper.dart';
import 'package:PiliMax/utils/android/bindings.g.dart';
import 'package:PiliMax/utils/asset_utils.dart';
import 'package:PiliMax/utils/device_utils.dart';
import 'package:PiliMax/utils/duration_utils.dart';
import 'package:PiliMax/utils/desktop/window_controller.dart';
import 'package:PiliMax/utils/extension/native_geometry_ext.dart';
import 'package:PiliMax/utils/extension/box_ext.dart';
import 'package:PiliMax/utils/extension/num_ext.dart';
import 'package:PiliMax/utils/feed_back.dart';
import 'package:PiliMax/utils/image_utils.dart';
import 'package:PiliMax/utils/ios/pip_helper.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/path_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:PiliMax/utils/video_utils.dart';
import 'package:archive/archive.dart' show getCrc32;
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show
        DeviceOrientation,
        HapticFeedback,
        KeyDownEvent,
        LogicalKeyboardKey,
        PlatformException;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi show Rectangle, Size;
import 'package:native_device_orientation/native_device_orientation.dart';
import 'package:path/path.dart' as path;
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:window_manager/window_manager.dart';

typedef PlayCallback = Future<void>? Function();
typedef PlayOwner = ({String tag, Type? type});

class PlPlayerController with BlockConfigMixin, AudioNormalizationMixin {
  Player? _videoPlayerController;
  VideoController? _videoController;

  static PlPlayerController? _instance;

  final playerStatus = PlPlayerStatus(.playing);

  final Rx<DataStatus> dataStatus = Rx(.none);

  /// Monotonically changes whenever the active source is invalidated or
  /// committed.  Views use this observable to discard source-scoped native
  /// texture state even when the same Player/VideoController is reused.
  final RxInt sourceRevision = 0.obs;

  /// Monotonically identifies a PiP media handoff. The frame is captured
  /// before the source coordinator invalidates the old source, so the PiP
  /// surface can cover the native texture while the replacement starts.
  final RxInt pipTransitionToken = 0.obs;

  /// The source token whose replacement has reported enough playback state
  /// to begin fading the retained frame. This is intentionally separate from
  /// [sourceRevision]: a source handoff invalidates and commits the same
  /// native controller at two different points.
  final RxInt pipTransitionReadyToken = 0.obs;

  ui.Image? _pipTransitionFrame;
  final Map<int, ui.Image> _pipTransitionFrames = {};
  final Map<int, int> _pipTransitionFrameReferences = {};
  int _pipTransitionFrameToken = 0;
  int _pipCaptureRequest = 0;
  int _pipReadyRequest = 0;
  int? _pipReadyCheckToken;
  int? _pendingPipTransitionToken;
  int? _pipTransitionTargetGeneration;
  Duration _pipTransitionExpectedPosition = Duration.zero;
  Future<void> _pipSourceRequestQueue = Future<void>.value();

  ui.Image? get pipTransitionFrame =>
      _pipTransitionFrames[_pipTransitionFrameToken];
  int get pipTransitionFrameToken => _pipTransitionFrameToken;
  ui.Image? pipTransitionFrameForToken(int token) =>
      _pipTransitionFrames[token];

  Duration? seekToPos;
  bool hasToasted = false;
  final RxBool isSeeking = false.obs;

  final RxInt position = RxInt(0);
  final RxInt seekPosition = RxInt(0);
  int get progress =>
      isSeeking.value && hoverDx == null ? seekPosition.value : position.value;

  int get positionInMilliseconds =>
      videoPlayerController?.state.position.inMilliseconds ?? 0;

  final RxInt buffered = RxInt(0);

  final RxInt duration = RxInt(0);

  int durationInMilliseconds = 0;

  void updateDuration(Duration value) {
    duration.value = value.inSeconds;
    durationInMilliseconds = value.inMilliseconds;
  }

  int _playerCount = 0;

  late double lastPlaybackSpeed = 1.0;
  final RxDouble _playbackSpeed = Pref.playSpeedDefault.obs;
  late final RxDouble _longPressSpeed = Pref.longPressSpeedDefault.obs;

  final RxDouble volume = RxDouble(
    PlatformUtils.isDesktop ? Pref.desktopVolume : 1.0,
  );
  final setSystemBrightness = Pref.setSystemBrightness;

  /// 系统音量（仅在应用内音量模式下用于追踪当前系统音量）
  final RxDouble systemVolume = RxDouble(1.0);

  /// duck 相关状态
  bool _isDucked = false;
  double _preDuckVolume = 1.0;

  /// 亮度控制条

  final RxDouble brightness = (-1.0).obs;

  final RxBool showControls = false.obs;

  final RxBool showBrightnessStatus = false.obs;

  final RxBool longPressStatus = false.obs;
  final SpeedLockState _speedLock = SpeedLockState();
  final Rx<SpeedLockHint> speedLockHint = SpeedLockHint.none.obs;
  bool get speedLocked => _speedLock.locked;
  Timer? _speedLockHintTimer;

  final RxBool controlsLock = false.obs;

  final RxBool isFullScreen = false.obs;
  late final Rx<FullscreenLayout> fullscreenLayout = Pref.fullscreenLayout.obs;
  late final Rx<ToolbarPreferences> toolbarPreferences =
      Pref.toolbarPreferences.obs;
  StreamSubscription<BoxEvent>? _toolbarSettingsSubscription;
  bool editingFullscreenLayout = false;

  bool get usesFullscreenLayout => isFullScreen.value && !isLive && !isPipMode;

  Future<void> saveFullscreenLayout(FullscreenLayout layout) async {
    await Pref.saveFullscreenLayout(layout);
    reloadToolbarPreferences();
  }

  ToolbarScene get toolbarScene => isLive
      ? (isFullScreen.value ? .liveFullscreen : .liveNormal)
      : (isFullScreen.value ? .videoFullscreen : .videoNormal);

  bool showToolbarItem(ToolbarItem item, {bool defaultVisible = true}) =>
      isPipMode
      ? defaultVisible
      : toolbarPreferences.value.shows(
          toolbarScene,
          item,
          defaultVisible: defaultVisible,
        );

  void reloadToolbarPreferences() {
    toolbarPreferences.value = Pref.toolbarPreferences;
    fullscreenLayout.value = Pref.fullscreenLayout;
  }

  Future<void> saveToolbarPreferences(ToolbarPreferences toolbar) async {
    await Pref.saveToolbarPreferences(toolbar);
    reloadToolbarPreferences();
  }

  Future<void> saveFullscreenLayoutAndToolbar(
    FullscreenLayout layout,
    ToolbarPreferences toolbar,
  ) async {
    await Pref.saveFullscreenLayoutAndToolbar(layout, toolbar);
    reloadToolbarPreferences();
  }

  final RxBool isEnteringFullScreen = false.obs;
  final RxBool isExitingFullScreen = false.obs;

  bool _fullScreenExitRequiresPortrait = false;
  bool get fullScreenExitRequiresPortrait => _fullScreenExitRequiresPortrait;

  void Function(bool isFullScreen)? onFullScreenChanged;
  // 系统原生 PiP 状态
  final RxBool isNativePip = false.obs;
  // 默认投稿视频格式

  bool isLive = false;

  bool _isVertical = false;

  final Rx<VideoFitType> videoFit = Rx(.contain);

  late final RxBool continuePlayInBackground =
      Pref.continuePlayInBackground.obs;

  // 记录历史记录
  int? _aid;
  String? _bvid;
  int? cid;
  int? roomId;
  int? _epid;
  int? _seasonId;
  int? _pgcType;
  VideoType _videoType = VideoType.ugc;
  int _heartDuration = 0;
  PlaybackResume? _playbackResume;
  int _seekRequestRevision = 0;
  int? width;
  int? height;

  bool get tryLook => TrialQualityPolicy.shouldRequestWebTryLook(
    isLoggedIn: Accounts.get(AccountType.video).isLogin,
    allowAnonymous1080: Pref.p1080,
  );

  late DataSource dataSource;

  Timer? _timer;
  Timer? _liveStallTimer;
  DateTime? _lastLiveActivityAt;
  Duration? _lastLivePosition;
  String? _lastLivePlaybackProbe;
  String? _lastLiveAudioProbe;
  bool? _liveSourceOnlyAudio;
  bool? _liveMonitorOnlyAudio;
  DateTime? _liveCacheUnderrunSince;
  DateTime? _liveAudioProbeUnavailableSince;
  bool _liveRecoveryInFlight = false;
  int _liveMonitorEpoch = 0;
  bool _livePlaybackRequested = false;
  bool _livePausedForInterruption = false;
  bool _livePausedForLifecycle = false;
  int _liveRecoveryFailureCount = 0;
  DateTime? _nextLiveRecoveryAt;
  Future<bool> Function(bool Function()? recoveryIsCurrent)?
  _liveSourceRefreshCallback;
  Object? _liveSourceRefreshOwner;
  Object? _liveRecoveryAttempt;
  Object? _liveMediaSessionOwner;
  VoidCallback? _syncLiveMediaSessionCallback;
  // Cancelled by the source coordinator and by [_cancelSubForSeek].
  // ignore: cancel_subscriptions
  StreamSubscription? _subForSeek;

  Box setting = GStorage.setting;

  String get bvid => _bvid!;

  bool get _hasPlaybackProgress =>
      position.value > 0 || buffered.value > 0 || positionInMilliseconds > 0;

  bool get _hasUsableBuffer => buffered.value > position.value;

  bool _shouldSilenceRecoverableError(String event) {
    if (!PlPlayerSourceErrorPolicy.isTransientNetworkError(event)) {
      return false;
    }
    return (playerStatus.isPlaying && _hasPlaybackProgress) ||
        (!isBuffering.value && _hasPlaybackProgress) ||
        (isBuffering.value && _hasUsableBuffer);
  }

  void bindLiveSourceRefresh(
    Object owner,
    Future<bool> Function(bool Function()? recoveryIsCurrent) callback,
  ) {
    if (!identical(_liveSourceRefreshOwner, owner)) {
      _cancelLiveMediaRecovery();
    }
    _liveSourceRefreshOwner = owner;
    _liveSourceRefreshCallback = callback;
  }

  void unbindLiveSourceRefresh(Object owner) {
    if (!identical(_liveSourceRefreshOwner, owner)) return;
    _cancelLiveMediaRecovery();
    _liveSourceRefreshOwner = null;
    _liveSourceRefreshCallback = null;
  }

  void bindLiveMediaSession(Object owner, VoidCallback sync) {
    _liveMediaSessionOwner = owner;
    _syncLiveMediaSessionCallback = sync;
  }

  bool ownsLiveMediaSession(Object owner) =>
      identical(_liveMediaSessionOwner, owner);

  void unbindLiveMediaSession(Object owner) {
    if (!identical(_liveMediaSessionOwner, owner)) return;
    _liveMediaSessionOwner = null;
    _syncLiveMediaSessionCallback = null;
  }

  void _syncLiveMediaSession() {
    final owner = _liveMediaSessionOwner;
    if (isLive && owner != null && isSourceOwnerActive(owner)) {
      _syncLiveMediaSessionCallback?.call();
    }
  }

  void _cancelLiveMediaRecovery() {
    _liveRecoveryAttempt = null;
    videoPlayerServiceHandler?.endLiveRecovery();
  }

  /// Rebuilds the native live player without disposing this shared controller.
  /// A live audio/video mode switch can leave mpv's audio pipeline wedged even
  /// after the same media is reopened, so a fresh native instance is required.
  Future<void> recreateLivePlayer({bool Function()? recoveryIsCurrent}) async {
    if (!isLive || _sourceCoordinator.isDisposed) return;
    if (recoveryIsCurrent == null) _cancelLiveMediaRecovery();
    await _capturePipTransitionFrame(force: true);
    if (_sourceCoordinator.isDisposed || recoveryIsCurrent?.call() == false) {
      return;
    }
    if (_pendingPipTransitionToken != null) {
      _pipTransitionTargetGeneration = _sourceCoordinator.currentGeneration;
    }
    await _recreateLivePlayerNow(recoveryIsCurrent);
  }

  Future<void> _recreateLivePlayerNow(
    bool Function()? recoveryIsCurrent,
  ) async {
    final player = _videoPlayerController;
    _livePlaybackRequested = false;
    _livePausedForInterruption = false;
    _livePausedForLifecycle = false;
    _stopLiveStallMonitor();

    if (player != null) {
      try {
        await player.pause();
      } catch (_) {}
    }
    try {
      await audioSessionHandler?.setActive(false);
    } catch (_) {}

    if (_sourceCoordinator.isDisposed || recoveryIsCurrent?.call() == false) {
      return;
    }
    _sourceCoordinator.invalidate();
    _videoPlayerController = null;
    _videoController = null;
    if (player != null) {
      try {
        await player.dispose();
      } catch (_) {}
    }
    playerStatus.value = PlayerStatus.paused;
    isBuffering.value = true;
    unawaited(WakelockPlus.disable());
  }

  String? _buildSourceContextKey({
    required bool isLive,
    Object? videoType,
    Object? bvid,
    Object? cid,
    Object? epId,
    Object? seasonId,
    Object? roomId,
  }) {
    if (isLive) return 'live|${roomId ?? ''}';
    return PipOverlayService.buildVideoContextKey(
      videoType: videoType ?? VideoType.ugc,
      bvid: bvid,
      cid: cid,
      epId: epId,
      seasonId: seasonId,
    );
  }

  bool isCurrentVideoSource({
    required String bvid,
    required int cid,
    Object? sourceOwner,
  }) =>
      _activeSourceGeneration != null &&
      (sourceOwner == null || isSourceOwnerActive(sourceOwner)) &&
      dataStatus.value == DataStatus.loaded &&
      _bvid == bvid &&
      this.cid == cid;

  /// 是否仍指向指定视频源（不要求 DataStatus.loaded，用于停播/抢占守卫，
  /// 避免加载或缓冲切换期间漏暂停旧视频）。
  bool matchesVideoSource({
    required String bvid,
    required int cid,
  }) => !isLive && _bvid == bvid && this.cid == cid;

  /// 视频播放速度
  double get playbackSpeed => _playbackSpeed.value;

  // 长按倍速
  double get longPressSpeed => _longPressSpeed.value;

  /// [videoPlayerController] instance of Player
  Player? get videoPlayerController => _videoPlayerController;

  /// [videoController] instance of Player
  VideoController? get videoController => _videoController;

  bool isMuted = false;

  /// 听视频
  late final RxBool onlyPlayAudio = false.obs;

  /// 镜像
  late final RxBool flipX = false.obs;

  late final RxBool flipY = false.obs;

  final RxBool isBuffering = true.obs;

  /// 全屏方向
  // ignore: unnecessary_getters_setters
  bool get isVertical => _isVertical;

  void updateVerticalState(bool isVertical) {
    _isVertical = isVertical;
  }

  set isVertical(bool value) {
    _isVertical = value;
  }

  /// 弹幕开关
  late final RxBool enableShowDanmaku = Pref.enableShowDanmaku.obs;
  late final RxBool enableShowLiveDanmaku = Pref.enableShowLiveDanmaku.obs;
  RxBool get enableShowDanmakuAdaptive =>
      isLive ? enableShowLiveDanmaku : enableShowDanmaku;

  late final bool autoPiP = Pref.autoPiP;
  bool get isPipMode =>
      isNativePip.value ||
      (Platform.isAndroid && AndroidHelper.isPipMode) ||
      (PlatformUtils.isDesktop && isDesktopPip);
  late bool isDesktopPip = false;
  late nativeapi.Rectangle _lastWindowBounds;
  static nativeapi.Rectangle? _lastPipBounds;

  nativeapi.Rectangle _adjustPipBounds(
    nativeapi.Rectangle lastRect,
    nativeapi.Size size,
    double aspectRatio,
  ) {
    final lastSize = lastRect.size;
    final lastOrientation = lastSize.orientation;
    final orientation = size.orientation;

    if (lastOrientation != orientation) {
      final double width, height;
      switch (orientation) {
        case .portrait:
          if (lastSize.width > size.height) {
            height = min(lastSize.width, _lastWindowBounds.size.height);
            width = height * aspectRatio;
          } else {
            height = size.height;
            width = size.width;
          }
        case .landscape:
          if (lastSize.height > size.width) {
            width = lastSize.height;
            height = width / aspectRatio;
          } else {
            height = size.height;
            width = size.width;
          }
      }

      return _lastPipBounds = nativeapi.Rectangle(
        x: lastRect.x,
        y: lastRect.y,
        width: width,
        height: height,
      );
    }
    return _lastPipBounds = nativeapi.Rectangle(
      x: lastRect.x,
      y: lastRect.y,
      width: lastSize.width,
      height: lastSize.width / aspectRatio,
    );
  }

  bool updatePipBounds(Window window) {
    if (isDesktopPip) {
      _lastPipBounds = window.bounds;
      return true;
    }
    return false;
  }

  late final showWindowTitleBar = Pref.showWindowTitleBar;
  late final RxBool isAlwaysOnTop = false.obs;
  void setAlwaysOnTop(bool value, {Window? window}) {
    window ??= WindowController.instance.window;
    if (window == null) return;
    isAlwaysOnTop.value = value;
    window.isAlwaysOnTop = value;
  }

  void exitDesktopPip() {
    clearHoverPreview(restartControls: true);
    final window = WindowController.instance.window;
    if (window == null) return;

    isDesktopPip = false;
    if (showWindowTitleBar) window.titleBarStyle = .normal;
    window
      ..aspectRatio = 0
      ..minimumSize = DeviceUtils.desktopMinSize
      ..bounds = _lastWindowBounds;
    setAlwaysOnTop(false, window: window);
  }

  void enterDesktopPip() {
    clearHoverPreview();
    if (isFullScreen.value) return;
    final window = WindowController.instance.window;
    if (window == null) return;

    isDesktopPip = true;

    _lastWindowBounds = window.bounds;

    if (showWindowTitleBar) window.titleBarStyle = .hidden;

    const shortSide = 280.0;
    const minShortSide = 160.0;
    final nativeapi.Size size;
    final nativeapi.Size minimumSize;
    final state = videoPlayerController!.state;
    int width = state.width;
    int height = state.height;
    if (width == 0) width = this.width ?? 16;
    if (height == 0) height = this.height ?? 9;
    final aspectRatio = width / height;
    if (height > width) {
      size = nativeapi.Size(width: shortSide, height: shortSide / aspectRatio);
      minimumSize = nativeapi.Size(
        width: minShortSide,
        height: minShortSide / aspectRatio,
      );
    } else {
      size = nativeapi.Size(width: shortSide * aspectRatio, height: shortSide);
      minimumSize = nativeapi.Size(
        width: minShortSide * aspectRatio,
        height: minShortSide,
      );
    }

    window.minimumSize = minimumSize;
    setAlwaysOnTop(true, window: window);
    if (_lastPipBounds != null) {
      window.bounds = _adjustPipBounds(_lastPipBounds!, size, aspectRatio);
    } else {
      window.contentSize = size;
    }
    window.aspectRatio = aspectRatio;
  }

  void toggleDesktopPip() {
    if (isDesktopPip) {
      exitDesktopPip();
    } else {
      enterDesktopPip();
    }
  }

  late bool _isAutoEnterPip = false;
  bool get isAutoEnterPip => _isAutoEnterPip;

  static bool get _isCurrVideoPage {
    final routing = Get.routing;
    if (routing.route is! GetPageRoute) {
      return false;
    }
    return _isVideoPage(routing.current);
  }

  static bool _isVideoPage(String routeName) {
    return routeName == '/videoV' || routeName == '/liveRoom';
  }

  bool get _isInInAppPip {
    return PipOverlayService.isInPipMode || LivePipOverlayService.isInPipMode;
  }

  void enterPip({bool autoEnter = false}) {
    clearHoverPreview();
    if (videoPlayerController case NativePlayer(:final state)) {
      if (Platform.isIOS) {
        if (videoController?.id.value case final textureId?) {
          IOSPipHelper.enter(
            textureId,
            width: state.width == 0 ? width : state.width,
            height: state.height == 0 ? height : state.height,
            autoEnter: autoEnter,
            state: _iosPipState(state),
          );
        }
        return;
      }
      PageUtils.enterPip(
        autoEnter: autoEnter,
        width: state.width == 0 ? width : state.width,
        height: state.height == 0 ? height : state.height,
        isLive: isLive,
        isPlaying: playerStatus.isPlaying,
      );
    }
  }

  // void _disableAutoEnterPipIfNeeded() {
  //   // 对齐上游逻辑，如果是从视频页返回到非视频页，则切断 Auto-Enter PiP
  //   if (!_isPreviousVideoPage) {
  //     _disableAutoEnterPip();
  //   }
  // }

  void disableAutoEnterPip() => _disableAutoEnterPip();

  void _disableAutoEnterPip() {
    if (_isAutoEnterPip) {
      if (Platform.isIOS) {
        IOSPipHelper.disableAutoEnter();
      } else {
        PiliAndroidHelper.disableAutoEnterPip();
      }
    }
  }

  Map<String, Object> _iosPipState(PlayerState state, [Duration? position]) => {
    'isPlaying': playerStatus.isPlaying,
    'isBuffering': isBuffering.value,
    'isLive': isLive,
    'position': (position ?? state.position).inMilliseconds,
    'duration': durationInMilliseconds,
    'speed': state.rate,
  };

  void _updateIOSPip([Duration? position]) {
    if (!Platform.isIOS || !IOSPipHelper.needsUpdate) return;
    final player = _videoPlayerController;
    if (player != null) {
      IOSPipHelper.update(_iosPipState(player.state, position));
    }
  }

  // 弹幕相关配置
  late final enableTapDm = PlatformUtils.isMobile && Pref.enableTapDm;
  late final enableTwoFingerDoubleTapDm =
      PlatformUtils.isMobile && Pref.enableTwoFingerDoubleTapDm;
  late RuleFilter filters = Pref.danmakuFilterRule;
  // 关联弹幕控制器
  DanmakuController<DanmakuExtra>? danmakuController;
  bool showDanmaku = true;
  Set<int> dmState = <int>{};
  late final mergeDanmaku = Pref.mergeDanmaku;
  late final String midHash = getCrc32(
    ascii.encode(Accounts.main.mid.toString()),
    0,
  ).toRadixString(16);
  late final RxDouble danmakuOpacity = Pref.danmakuOpacity.obs;

  late List<double> speedList = Pref.speedList;
  late bool enableAutoLongPressSpeed = Pref.enableAutoLongPressSpeed;
  late final showControlDuration = Pref.enableLongShowControl
      ? const Duration(seconds: 30)
      : const Duration(seconds: 3);
  // 字幕
  late double subtitleFontScale = Pref.subtitleFontScale;
  late double subtitleFontScaleFS = Pref.subtitleFontScaleFS;
  late int subtitlePaddingH = Pref.subtitlePaddingH;
  late int subtitlePaddingB = Pref.subtitlePaddingB;
  late double subtitleBgOpacity = Pref.subtitleBgOpacity;
  final bool showVipDanmaku = Pref.showVipDanmaku; // loop unswitching
  late double subtitleStrokeWidth = Pref.subtitleStrokeWidth;
  late int subtitleFontWeight = Pref.subtitleFontWeight;
  // Secondary subtitles share positioning with primary subtitles.
  late double subtitleSecondaryFontScale = Pref.subtitleSecondaryFontScale;
  late double subtitleSecondaryFontScaleFS = Pref.subtitleSecondaryFontScaleFS;
  late double subtitleSecondaryBgOpacity = Pref.subtitleSecondaryBgOpacity;
  late double subtitleSecondaryStrokeWidth = Pref.subtitleSecondaryStrokeWidth;
  late int subtitleSecondaryFontWeight = Pref.subtitleSecondaryFontWeight;
  late double subtitleSecondarySpacing = Pref.subtitleSecondarySpacing;

  // settings
  late final showFSActionItem = Pref.showFSActionItem;
  late final enableShrinkVideoSize = Pref.enableShrinkVideoSize;
  late final enablePinchRotate = Pref.enablePinchRotate;
  late final darkVideoPage = Pref.darkVideoPage;
  late final enableSlideVolumeBrightness = Pref.enableSlideVolumeBrightness;
  late final enableSlideFS = Pref.enableSlideFS;
  late final enableScrollVolume = Pref.enableScrollVolume;
  late final enableDragSubtitle = Pref.enableDragSubtitle;
  late final fastForBackwardInSeconds = Pref.fastForBackwardDuration;
  late final fastForBackwardDuration = Duration(
    seconds: fastForBackwardInSeconds,
  );

  late final horizontalSeasonPanel = Pref.horizontalSeasonPanel;
  late final preInitPlayer = Pref.preInitPlayer;
  late final showRelatedVideo = Pref.showRelatedVideo;
  late final showVideoReply = Pref.showVideoReply;
  late final showBangumiReply = Pref.showBangumiReply;
  late final reverseFromFirst = Pref.reverseFromFirst;
  late final horizontalPreview = Pref.horizontalPreview;
  DmChartSource get dmChartSource => Pref.dmChartSource;
  bool get showDmChart => dmChartSource.isEnabled;
  late final showViewPoints = Pref.showViewPoints;
  late final showFsScreenshotBtn = Pref.showFsScreenshotBtn;
  late final showFsLockBtn = Pref.showFsLockBtn;
  late final showFsLockBtnRight = Pref.showFsLockBtnRight;
  late final lockFsRotation = Pref.lockFsRotation;
  late final keyboardControl = Pref.keyboardControl;
  late final uiScale = Pref.uiScale;

  late final bool autoEnterFullScreen = Pref.autoEnterFullScreen;
  late final bool autoExitFullscreen = Pref.autoExitFullscreen;
  late final bool autoPlayEnable = Pref.autoPlayEnable;
  late final bool enableVerticalExpand = Pref.enableVerticalExpand;
  late final bool pipNoDanmaku = Pref.pipNoDanmaku;

  late final bool tempPlayerConf = Pref.tempPlayerConf;

  static const int videoPictureParameterMin = -100;
  static const int videoPictureParameterMax = 100;
  static const int audioDelayMin = -1000;
  static const int audioDelayMax = 1000;
  static const int audioDelayStep = 10;
  static const Duration _videoPictureSaveDelay = Duration(milliseconds: 300);

  late final RxInt videoBrightness =
      (tempPlayerConf ? 0 : Pref.videoBrightness).obs;
  late final RxInt videoContrast =
      (tempPlayerConf ? 0 : Pref.videoContrast).obs;
  late final RxInt videoSaturation =
      (tempPlayerConf ? 0 : Pref.videoSaturation).obs;
  late final RxInt videoGamma = (tempPlayerConf ? 0 : Pref.videoGamma).obs;
  late final RxInt videoHue = (tempPlayerConf ? 0 : Pref.videoHue).obs;
  late final RxInt audioDelayMs = (tempPlayerConf ? 0 : Pref.audioDelayMs).obs;
  Timer? _videoPictureSaveTimer;

  late int? cacheVideoQa = PlatformUtils.isMobile ? null : Pref.defaultVideoQa;
  late int cacheAudioQa = Pref.defaultAudioQa;
  bool enableHeart = true;
  late final String? hwdec = Pref.enableHA ? Pref.hardwareDecoding : null;

  late final progressType = Pref.btmProgressBehavior;
  late final enableQuickDouble = Pref.enableQuickDouble;
  late final fullScreenGestureReverse = Pref.fullScreenGestureReverse;

  late final isRelative = Pref.useRelativeSlide;
  late final offset = isRelative
      ? Pref.sliderDuration / 100
      : Pref.sliderDuration * 1000;

  num get sliderScale => isRelative ? durationInMilliseconds * offset : offset;

  // 播放顺序相关
  late PlayRepeat playRepeat = Pref.playRepeat;

  TextStyle _buildSubtitleStyle({
    required double fontScale,
    required double fontScaleFS,
    required int fontWeight,
    required double bgOpacity,
  }) => TextStyle(
    height: 1.5,
    fontSize: 16 * (isFullScreen.value ? fontScaleFS : fontScale),
    letterSpacing: 0.1,
    wordSpacing: 0.1,
    color: Colors.white,
    fontWeight: FontWeight.values[fontWeight],
    backgroundColor: bgOpacity == 0
        ? null
        : Colors.black.withValues(alpha: bgOpacity),
  );

  TextStyle get subTitleStyle => _buildSubtitleStyle(
    fontScale: subtitleFontScale,
    fontScaleFS: subtitleFontScaleFS,
    fontWeight: subtitleFontWeight,
    bgOpacity: subtitleBgOpacity,
  );

  TextStyle get subTitleSecondaryStyle => _buildSubtitleStyle(
    fontScale: subtitleSecondaryFontScale,
    fontScaleFS: subtitleSecondaryFontScaleFS,
    fontWeight: subtitleSecondaryFontWeight,
    bgOpacity: subtitleSecondaryBgOpacity,
  );

  late final Rx<SubtitleViewConfiguration> subtitleConfig = getSubConfig.obs;
  String? _activeVideoContextKey;

  SubtitleViewConfiguration get getSubConfig {
    final subTitleStyle = this.subTitleStyle;
    final secondaryStyle = subTitleSecondaryStyle;

    TextStyle? strokeOf(TextStyle base, double bgOpacity, double strokeWidth) =>
        bgOpacity == 0
        ? base.copyWith(
            color: null,
            background: null,
            backgroundColor: null,
            foreground: Paint()
              ..color = Colors.black
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeWidth,
          )
        : null;

    return SubtitleViewConfiguration(
      style: subTitleStyle,
      strokeStyle: strokeOf(
        subTitleStyle,
        subtitleBgOpacity,
        subtitleStrokeWidth,
      ),
      secondaryStyle: secondaryStyle,
      secondaryStrokeStyle: strokeOf(
        secondaryStyle,
        subtitleSecondaryBgOpacity,
        subtitleSecondaryStrokeWidth,
      ),
      spacing: subtitleSecondarySpacing,
      padding: EdgeInsets.only(
        left: subtitlePaddingH.toDouble(),
        right: subtitlePaddingH.toDouble(),
        bottom: subtitlePaddingB.toDouble(),
      ),
      textScaleFactor: 1,
    );
  }

  void updateSubtitleStyle() {
    subtitleConfig.value = getSubConfig;
  }

  void onUpdatePadding(EdgeInsets padding) {
    subtitlePaddingB = padding.bottom.round().clamp(0, 200);
    putSubtitleSettings();
  }

  static PlPlayerController? get instance => _instance;

  static bool instanceExists() {
    return _instance != null;
  }

  static void setPlayCallBack(
    PlayCallback? playCallBack, {
    PlayOwner? playOwner,
  }) {
    _playCallBack = playCallBack;
    _playOwner = playOwner;
  }

  // Snapshot only the requesting page's callback. A modal route can hide
  // didPopNext when a nested player clears the singleton on its way out.
  static PlayCallback? playCallbackFor(PlayOwner owner) =>
      _playOwner == owner ? _playCallBack : null;

  static void clearPlayCallbackFor(PlayOwner owner) {
    if (_playOwner == owner) setPlayCallBack(null);
  }

  static PlayOwner? _playOwner;
  static PlayOwner? get playOwner => _playOwner;

  static PlayCallback? _playCallBack;

  static Future<void>? playIfExists() {
    final controller = _instance;
    if (controller != null) {
      final nativePlaying = controller.videoPlayerController?.state.playing;
      if (!controller.playerStatus.isPlaying || nativePlaying != true) {
        return controller.play();
      }
    }

    return _playCallBack?.call();
  }

  // try to get PlayerStatus
  static PlayerStatus? getPlayerStatusIfExists() {
    return _instance?.playerStatus.value;
  }

  static Future<void> pauseIfExists({
    bool notify = true,
    bool isInterrupt = false,
  }) async {
    final controller = _instance;
    if (controller != null && controller.hasPlaybackIntent) {
      await controller.pause(notify: notify, isInterrupt: isInterrupt);
    }
  }

  static Future<void> seekToIfExists(
    Duration position, {
    bool isSeek = true,
  }) async {
    await _instance?.seekTo(position, isSeek: isSeek);
  }

  static double? getVolumeIfExists() {
    return _instance?.volume.value;
  }

  static Future<void>? setVolumeIfExists(
    double volumeNew, {
    bool showIndicator = true,
  }) {
    return _instance?.setVolume(volumeNew, showIndicator: showIndicator);
  }

  Box video = GStorage.video;

  bool visible = true;

  /// Whether playback should continue when a native pause event is observed.
  /// This includes a live source whose native player has lost output while
  /// the user still expects it to recover.
  bool get hasPlaybackIntent =>
      playerStatus.isPlaying ||
      (isLive &&
          (_livePlaybackRequested || _liveRecoveryAttempt != null) &&
          !_livePausedForLifecycle);

  /// Records an automatic lifecycle pause without clearing the user's live
  /// playback intent. The view layer calls this immediately before pausing
  /// the native player so the asynchronous `playing` event is classified
  /// correctly.
  void markLifecyclePause() {
    unawaited(releaseSpeedLock());
    if (isLive && hasPlaybackIntent) {
      _cancelLiveMediaRecovery();
      _livePausedForLifecycle = true;
    }
  }

  /// Clears the lifecycle pause marker before the view layer resumes native
  /// playback after returning to the foreground.
  void markLifecycleResume() {
    if (isLive) {
      _livePausedForLifecycle = false;
    }
  }

  DeviceOrientation? _orientation;
  late final checkIsAutoRotate = Platform.isAndroid && mode != .gravity;
  StreamSubscription<OrientationParams>? _orientationListener;
  OrientationParams? _pendingLayoutOrientation;

  void finishFullscreenLayoutEditing({required bool applyOrientation}) {
    editingFullscreenLayout = false;
    final pending = _pendingLayoutOrientation;
    _pendingLayoutOrientation = null;
    if (applyOrientation && pending != null) _onOrientationChanged(pending);
  }

  void _stopOrientationListener() {
    _orientationListener?.cancel();
    _orientationListener = null;
  }

  void _onOrientationChanged(OrientationParams param) {
    _orientation = param.orientation;
    if (editingFullscreenLayout) {
      _pendingLayoutOrientation = param;
      return;
    }
    if (Platform.isIOS && !visible) return;
    final orientation = param.orientation;
    final isFullScreen = this.isFullScreen.value;
    if (checkIsAutoRotate &&
        param.isAutoRotate != true &&
        (!isFullScreen ||
            _isVertical ||
            orientation == .portraitUp ||
            orientation == .portraitDown)) {
      return;
    }
    switch (orientation) {
      case .portraitUp:
        if (!_isVertical && controlsLock.value) return;
        if (!horizontalScreen && !_isVertical && isFullScreen) {
          if (!isManualFS) {
            triggerFullScreen(status: false, orientation: orientation);
          }
        } else {
          portraitUpMode();
        }
      case .portraitDown:
        if (!horizontalScreen) return;
        if (!_isVertical && controlsLock.value) return;
        portraitDownMode();
      case .landscapeLeft:
        if (controlsLock.value && (lockFsRotation || _isVertical)) return;
        if (!horizontalScreen && !isFullScreen) {
          triggerFullScreen(orientation: orientation, isManualFS: false);
        } else {
          landscapeLeftMode();
        }
      case .landscapeRight:
        if (controlsLock.value && (lockFsRotation || _isVertical)) return;
        if (!horizontalScreen && !isFullScreen) {
          triggerFullScreen(orientation: orientation, isManualFS: false);
        } else {
          landscapeRightMode();
        }
    }
  }

  String diagnosticSnapshot() {
    final p = _videoPlayerController;
    if (p == null) return 'No native player';
    final s = p.state;
    return 'generation=$activeSourceGeneration live=$isLive file=$isFileSource '
        'onlyAudio=${onlyPlayAudio.value} range=${Pref.enableHttpRange} '
        'backgroundMode=${Pref.backgroundAudioMode.name} '
        'temporaryAudio=${_backgroundAudio?.active} restoring=${_videoRestore?.active == true} '
        'lifecycle=${WidgetsBinding.instance.lifecycleState} '
        'playing=${s.playing} buffering=${s.buffering} '
        'position=${s.position.inMilliseconds} duration=${s.duration.inMilliseconds} '
        'buffer=${s.buffer.inMilliseconds} volume=${s.volume} '
        'size=${s.width}x${s.height} '
        'video=${s.track.video.id} audio=${s.track.audio.id} '
        'videoTracks=${s.tracks.video.map((t) => t.id).take(12).join(",")} '
        'audioTracks=${s.tracks.audio.map((t) => t.id).take(12).join(",")} '
        'texture=${_videoController?.id.value} rect=${_videoController?.rect.value}';
  }

  AppLifecycleListener? _audioLifecycle;
  BackgroundAudio? _backgroundAudio;
  Stopwatch? _backgroundTrip;
  ({int generation, String id})? _disabledVideo;
  final _restoreGrace = false.obs;
  VodVideoRestore? _videoRestore;

  bool get deferRestoreSpinner =>
      _restoreGrace.value && !isSeeking.value && !isPipMode && !_isInInAppPip;

  void _cancelVideoRestore(String reason) {
    _videoRestore?.cancel(reason);
    _videoRestore = null;
  }

  void _leaveBackground() {
    final trip = _backgroundTrip;
    _backgroundTrip = null;
    if (trip != null) {
      PlayerDiagnostics.record(
        'vod foreground backgroundMs=${trip.elapsedMilliseconds} '
        'temporaryAudio=${_backgroundAudio?.active} '
        'disabled=${_disabledVideo != null} generation=$activeSourceGeneration',
      );
    }
    _backgroundAudio?.leave();
  }

  void _beginVideoRestore(Player player, int generation, String previousId) {
    _cancelVideoRestore('replaced');
    final revision = sourceRevision.value;
    bool sameSource() =>
        identical(player, _videoPlayerController) &&
        activeSourceGeneration == generation &&
        sourceRevision.value == revision;
    _videoRestore =
        VodVideoRestore(
          read: player.getProperty,
          write: (property, value) {
            if (sameSource()) player.setProperty(property, value);
          },
          current: () =>
              sameSource() &&
              player.state.playing &&
              !player.state.completed &&
              !onlyPlayAudio.value &&
              !isSeeking.value &&
              !isPipMode &&
              !_isInInAppPip &&
              _disabledVideo == null,
          buffering: () => player.state.buffering,
          grace: (defer) => _restoreGrace.value = defer,
          log: (event) {
            final s = player.state;
            final message =
                'vod restore $event generation=$generation revision=$revision '
                'positionMs=${s.position.inMilliseconds} bufferMs=${s.buffer.inMilliseconds} '
                'playing=${s.playing} buffering=${s.buffering} '
                'video=${s.track.video.id} audio=${s.track.audio.id}';
            CrashBreadcrumbs.record(message);
            PlayerDiagnostics.record(message);
          },
        )..start(
          previousId: previousId,
          independentAudio:
              player.current.isNotEmpty &&
              hasIndependentAudio(player.current.last),
        );
  }

  void _syncBackgroundTrack() {
    final player = _videoPlayerController;
    final generation = activeSourceGeneration;
    if (!Platform.isAndroid ||
        player == null ||
        generation == null ||
        isLive ||
        isFileSource) {
      return;
    }
    if (onlyPlayAudio.value) {
      _cancelVideoRestore('manual audio');
      _disabledVideo = null;
      return;
    }
    final pip = isPipMode || _isInInAppPip;
    final disable =
        _backgroundAudio?.active == true &&
        continuePlayInBackground.value &&
        !pip &&
        dataSource.audioSource?.isNotEmpty == true;
    final previous = _disabledVideo;
    try {
      if (disable) {
        if (previous?.generation == generation) return;
        // A separate URL does not guarantee that the audio track opened.
        // Never disable the only playable track.
        if (!player.state.playing ||
            player.state.completed ||
            isSeeking.value) {
          return;
        }
        final vid = player.getProperty('vid');
        if (!selectedTrack(vid) || !selectedTrack(player.getProperty('aid'))) {
          return;
        }
        _cancelVideoRestore('background');
        _disabledVideo = (generation: generation, id: vid);
        player.setProperty('file-local-options/vid', 'no');
      } else {
        if (previous == null || previous.generation != generation) return;
        _disabledVideo = null;
        if (pip || !player.state.playing || isSeeking.value) {
          player.setProperty('file-local-options/vid', 'auto');
        } else {
          _beginVideoRestore(player, generation, previous.id);
        }
      }
      final message = 'vod temporary audio=$disable generation=$generation';
      CrashBreadcrumbs.record(message);
      PlayerDiagnostics.record(message);
    } catch (_) {
      _disabledVideo = previous;
      PlayerDiagnostics.record('vod track switch failed disable=$disable');
    }
  }

  PlPlayerController._() {
    PlayerDiagnostics.persistFailure = (text) {
      CrashReporter.recordErrorSync(
        StateError(text),
        StackTrace.current,
        module: 'player',
        operation: 'open_or_surface',
        reason: 'playback_unavailable',
      );
    };
    PlayerDiagnostics.snapshot = () =>
        _instance?.diagnosticSnapshot() ?? 'No active player';
    if (Platform.isAndroid) {
      final audio = _backgroundAudio = BackgroundAudio(_syncBackgroundTrack);
      _audioLifecycle = AppLifecycleListener(
        onPause: () {
          _cancelVideoRestore('background');
          if (continuePlayInBackground.value &&
              !isPipMode &&
              !_isInInAppPip &&
              !isLive) {
            _backgroundTrip = Stopwatch()..start();
            audio.enter(Pref.backgroundAudioMode);
          }
        },
        onShow: _leaveBackground,
        onResume: _leaveBackground,
        onDetach: audio.leave,
      );
    }
    _toolbarSettingsSubscription = GStorage.setting
        .watch()
        .where(
          (event) =>
              event.key == SettingBoxKey.playerToolbar ||
              event.key == SettingBoxKey.fullscreenLayout ||
              event.key == SettingBoxKey.showFSActionItem ||
              event.key == SettingBoxKey.showFsLockBtn ||
              event.key == SettingBoxKey.showFsLockBtnRight ||
              event.key == SettingBoxKey.showFsScreenshotBtn ||
              event.key == SettingBoxKey.showBatteryLevel ||
              event.key == SettingBoxKey.enableOnlineTotal ||
              event.key == SettingBoxKey.enableDmCount,
        )
        .listen((_) => reloadToolbarPreferences());
    _sourceCoordinator = PlPlayerSourceCoordinator<Player>(
      currentPlayer: () => _videoPlayerController,
      onSourceInvalidated: _handleSourceInvalidated,
    );
    if (PlatformUtils.isMobile) {
      _orientationListener = NativeDeviceOrientationPlatform.instance
          .onOrientationChanged(
            checkIsAutoRotate: checkIsAutoRotate,
            angleDegrees: Platform.isAndroid ? Pref.angleDegrees : null,
          )
          .listen(_onOrientationChanged);
    }

    if (!Accounts.heartbeat.isLogin || Pref.historyPause) {
      enableHeart = false;
    }

    if (Platform.isAndroid) {
      Utils.channel.setMethodCallHandler((call) async {
        if (call.method == 'onPipChanged') {
          final bool isInPip = call.arguments as bool;
          isNativePip.value = isInPip;
          if (isInPip) {
            _cancelVideoRestore('pip');
            _backgroundAudio?.leave();
          }
          clearHoverPreview(restartControls: !isInPip);
          PipOverlayService.isNativePip = isInPip;
          LivePipOverlayService.isNativePip = isInPip;
        }
      });

      if (autoPiP) {
        if (DeviceUtils.sdkInt < 31) {
          final callback = Runnable.implement($Runnable(run: _onUserLeaveHint));
          AndroidHelper$ToDart.onUserLeaveHint = callback;
          callback.release();
        } else {
          _isAutoEnterPip = true;
        }
      }
    } else if (Platform.isIOS && autoPiP && IOSPipHelper.isAvailable) {
      _isAutoEnterPip = true;
    }
  }

  void _onUserLeaveHint() {
    if (_isInInAppPip) {
      enterPip();
      return;
    }
    if (playerStatus.isPlaying && _isCurrVideoPage) {
      enterPip();
    }
  }

  // 获取实例 传参
  static PlPlayerController getInstance({bool isLive = false}) {
    // 如果实例尚未创建，则创建一个新实例
    return (_instance ??= PlPlayerController._())
      ..isLive = isLive
      .._playerCount += 1;
  }

  static PlPlayerController ensureInstance({bool isLive = false}) {
    return (_instance ??= PlPlayerController._())..isLive = isLive;
  }

  static bool _isAnimPgcType(int? pgcType) => pgcType == 1 || pgcType == 4;

  void resetTempSettings({
    int? nextPgcType,
    required int sourceGeneration,
  }) {
    if (!tempPlayerConf) {
      return;
    }

    if (kDebugMode) {
      debugPrint(
        '[PlPlayer] resetTempSettings (currentContext: $_activeVideoContextKey, nextPgcType: $nextPgcType)',
      );
    }

    enableShowDanmaku.value = Pref.enableShowDanmaku;
    enableShowLiveDanmaku.value = Pref.enableShowLiveDanmaku;
    videoPlayerServiceHandler?.enableBackgroundPlay = Pref.enableBackgroundPlay;
    continuePlayInBackground.value = Pref.continuePlayInBackground;
    playRepeat = Pref.playRepeat;
    cacheVideoQa = PlatformUtils.isMobile ? null : Pref.defaultVideoQa;
    cacheAudioQa = Pref.defaultAudioQa;
    if (_playbackSpeed.value != playSpeedDefault &&
        _sourceCoordinator.isCurrent(sourceGeneration)) {
      _publishPlaybackSpeed(
        speed: playSpeedDefault,
        previousSpeed: _playbackSpeed.value,
      );
    }

    final defaultSuperResolutionType = _isAnimPgcType(nextPgcType)
        ? Pref.superResolutionType
        : SuperResolutionType.disable;
    superResolutionType.value = defaultSuperResolutionType;
    if (_videoPlayerController != null) {
      unawaited(setShader(defaultSuperResolutionType, _videoPlayerController!));
    }

    resetAllVideoPictureParameters(persist: false);
  }

  int _normalizeVideoPictureParameter(num value) => value
      .round()
      .clamp(
        videoPictureParameterMin,
        videoPictureParameterMax,
      )
      .toInt();

  RxInt? _videoPictureParameterState(String property) => switch (property) {
    'brightness' => videoBrightness,
    'contrast' => videoContrast,
    'saturation' => videoSaturation,
    'gamma' => videoGamma,
    'hue' => videoHue,
    _ => null,
  };

  void setVideoPictureParameter(String property, num value) {
    final state = _videoPictureParameterState(property);
    if (state == null) return;

    final normalized = _normalizeVideoPictureParameter(value);
    state.value = normalized;
    _applyVideoPictureProperty(property, normalized);
    _scheduleVideoPictureSettingsSave();
  }

  void resetVideoPictureParameter(String property) {
    setVideoPictureParameter(property, 0);
  }

  void setAudioDelay(int value) {
    audioDelayMs.value = value.clamp(audioDelayMin, audioDelayMax).toInt();
    _applyAudioDelay();
    _scheduleVideoPictureSettingsSave();
  }

  void resetAudioDelay() => setAudioDelay(0);

  void _applyAudioDelay() {
    final player = _videoPlayerController;
    if (player == null || onlyPlayAudio.value) return;
    try {
      player.setProperty('audio-delay', (audioDelayMs.value / 1000).toString());
    } catch (_) {}
  }

  void resetAllVideoPictureParameters({bool persist = true}) {
    videoBrightness.value = 0;
    videoContrast.value = 0;
    videoSaturation.value = 0;
    videoGamma.value = 0;
    videoHue.value = 0;
    audioDelayMs.value = 0;
    applyVideoPictureParameters();
    if (persist) {
      _scheduleVideoPictureSettingsSave();
    }
  }

  void _applyVideoPictureProperty(String property, int value) {
    final player = _videoPlayerController;
    if (player == null || onlyPlayAudio.value) return;
    try {
      player.setProperty(property, value.toString());
    } catch (_) {}
  }

  void applyVideoPictureParameters([
    Player? target,
    bool? onlyPlayAudioForSource,
  ]) {
    final player = target ?? _videoPlayerController;
    if (player == null || (onlyPlayAudioForSource ?? onlyPlayAudio.value)) {
      return;
    }
    final parameters = {
      'brightness': videoBrightness.value,
      'contrast': videoContrast.value,
      'saturation': videoSaturation.value,
      'gamma': videoGamma.value,
      'hue': videoHue.value,
    };
    for (final entry in parameters.entries) {
      try {
        player.setProperty(entry.key, entry.value.toString());
      } catch (_) {}
    }
    try {
      player.setProperty('audio-delay', (audioDelayMs.value / 1000).toString());
    } catch (_) {}
  }

  void _scheduleVideoPictureSettingsSave() {
    if (tempPlayerConf) return;
    _videoPictureSaveTimer?.cancel();
    _videoPictureSaveTimer = Timer(
      _videoPictureSaveDelay,
      persistVideoPictureSettings,
    );
  }

  void persistVideoPictureSettings() {
    _videoPictureSaveTimer?.cancel();
    _videoPictureSaveTimer = null;
    if (tempPlayerConf) return;
    setting.putAllNE({
      SettingBoxKey.videoBrightness: videoBrightness.value,
      SettingBoxKey.videoContrast: videoContrast.value,
      SettingBoxKey.videoSaturation: videoSaturation.value,
      SettingBoxKey.videoGamma: videoGamma.value,
      SettingBoxKey.videoHue: videoHue.value,
      SettingBoxKey.audioDelayMs: audioDelayMs.value,
    });
  }

  late final PlPlayerSourceCoordinator<Player> _sourceCoordinator;
  bool get processing => _sourceCoordinator.processing;

  int? get _activeSourceGeneration {
    final generation = _sourceCoordinator.activeGeneration;
    return generation != null && _sourceCoordinator.isActive(generation)
        ? generation
        : null;
  }

  int? get activeSourceGeneration => _activeSourceGeneration;

  bool get _pipTransitionActive =>
      _isInInAppPip ||
      (Platform.isAndroid && isPipMode) ||
      (PlatformUtils.isDesktop && isDesktopPip);

  /// Captures one old native frame before a source handoff. media-kit exposes
  /// the frame through the native player, which is more reliable for an
  /// external Texture than asking Flutter to rasterize that Texture again.
  /// The short timeout keeps a slow screenshot from delaying playback.
  Future<bool> _capturePipTransitionFrame({
    String? nextContextKey,
    Duration expectedPosition = Duration.zero,
    bool force = false,
  }) async {
    final request = ++_pipCaptureRequest;
    if (!_pipTransitionActive) {
      _clearPipTransitionFrame();
      return true;
    }
    final pendingToken = _pendingPipTransitionToken;
    if (pendingToken != null &&
        pipTransitionFrameForToken(pendingToken) != null) {
      return true;
    }
    if (!force &&
        nextContextKey != null &&
        nextContextKey == _activeVideoContextKey) {
      _clearPipTransitionFrame();
      return true;
    }
    final player = _videoPlayerController;
    final generation = _activeSourceGeneration;
    if (player == null || generation == null) {
      if (_pendingPipTransitionToken == null) {
        _clearPipTransitionFrame();
      }
      return true;
    }

    ui.Image? image;
    try {
      final raw = await _screenshotWithTimeout(player);
      if (raw != null) {
        image = await _downsamplePipTransitionFrame(raw);
      }
    } catch (_) {
      image?.dispose();
      image = null;
    }
    if (request != _pipCaptureRequest) {
      image?.dispose();
      return false;
    }
    if (image == null ||
        !identical(player, _videoPlayerController) ||
        !_sourceCoordinator.isActive(generation) ||
        !_pipTransitionActive) {
      image?.dispose();
      _clearPipTransitionFrame();
      return true;
    }

    _publishPipTransitionFrame(image, expectedPosition);
    return true;
  }

  Future<T> _runAfterPipSourceCapture<T>(
    Future<T> Function() operation, {
    String? nextContextKey,
    Duration expectedPosition = Duration.zero,
    bool forceCapture = false,
  }) {
    final started = Completer<Future<T>>();
    final queued = _pipSourceRequestQueue
        .catchError((Object _, StackTrace _) {})
        .then<void>((_) async {
          try {
            await _capturePipTransitionFrame(
              nextContextKey: nextContextKey,
              expectedPosition: expectedPosition,
              force: forceCapture,
            );
          } catch (_) {
            // A failed snapshot must never prevent source playback.
            _clearPipTransitionFrame();
          }
          try {
            final resultFuture = operation();
            if (_pendingPipTransitionToken != null) {
              _pipTransitionTargetGeneration =
                  _sourceCoordinator.currentGeneration;
            }
            started.complete(resultFuture);
          } catch (error, stackTrace) {
            started.completeError(error, stackTrace);
          }
        });
    _pipSourceRequestQueue = queued.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return started.future.then<T>((result) => result);
  }

  Future<ui.Image?> _screenshotWithTimeout(Player player) async {
    final screenshot = player.screenshot();
    var timedOut = false;
    unawaited(
      screenshot.then<void>(
        (image) {
          if (timedOut) {
            image?.dispose();
          }
        },
        onError: (Object _, StackTrace _) {},
      ),
    );
    try {
      return await screenshot.timeout(const Duration(milliseconds: 120));
    } on TimeoutException {
      timedOut = true;
      return null;
    }
  }

  /// Captures a bounded-size frame before an active PiP window is replaced by
  /// another detail route. A failed or slow capture is intentionally treated
  /// as optional; route navigation must keep its normal fallback transition.
  Future<ui.Image?> capturePipFrameForHandoff() async {
    final player = _videoPlayerController;
    final generation = _activeSourceGeneration;
    if (player == null || generation == null) return null;
    ui.Image? frame;
    try {
      final raw = await _screenshotWithTimeout(player);
      if (raw == null) return null;
      frame = await _downsamplePipTransitionFrame(raw);
    } catch (_) {
      frame?.dispose();
      return null;
    }
    if (frame == null) return null;
    if (!identical(player, _videoPlayerController) ||
        !_sourceCoordinator.isActive(generation)) {
      frame.dispose();
      return null;
    }
    return frame;
  }

  Future<ui.Image?> _downsamplePipTransitionFrame(ui.Image raw) async {
    const maximumEdge = 640;
    if (raw.width <= 0 || raw.height <= 0) {
      raw.dispose();
      return null;
    }
    if (raw.width <= maximumEdge && raw.height <= maximumEdge) {
      return raw;
    }
    try {
      final scale = maximumEdge / max(raw.width, raw.height);
      final width = max(1, (raw.width * scale).round());
      final height = max(1, (raw.height * scale).round());
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final paint = ui.Paint()..filterQuality = ui.FilterQuality.low;
      canvas.drawImageRect(
        raw,
        ui.Rect.fromLTWH(0, 0, raw.width.toDouble(), raw.height.toDouble()),
        ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        paint,
      );
      final picture = recorder.endRecording();
      return await _renderPipTransitionFrame(picture, raw, width, height);
    } catch (_) {
      raw.dispose();
      return null;
    }
  }

  Future<ui.Image?> _renderPipTransitionFrame(
    ui.Picture picture,
    ui.Image raw,
    int width,
    int height,
  ) {
    final result = Completer<ui.Image?>();
    var settled = false;
    final timer = Timer(const Duration(milliseconds: 80), () {
      if (settled) return;
      settled = true;
      result.complete(null);
    });
    late final Future<ui.Image> imageFuture;
    try {
      imageFuture = picture.toImage(width, height);
    } catch (_) {
      picture.dispose();
      raw.dispose();
      if (!settled) {
        settled = true;
        timer.cancel();
        result.complete(null);
      }
      return result.future;
    }
    imageFuture.then<void>(
      (image) {
        picture.dispose();
        raw.dispose();
        if (settled) {
          image.dispose();
          return;
        }
        settled = true;
        timer.cancel();
        result.complete(image);
      },
      onError: (Object _, StackTrace _) {
        picture.dispose();
        raw.dispose();
        if (settled) return;
        settled = true;
        timer.cancel();
        result.complete(null);
      },
    );
    return result.future;
  }

  void _disposePipTransitionImage(ui.Image? image) {
    if (image == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
    WidgetsBinding.instance.scheduleFrame();
  }

  void _publishPipTransitionFrame(
    ui.Image? image,
    Duration expectedPosition,
  ) {
    final token = pipTransitionToken.value + 1;
    _pipTransitionFrame = image;
    if (image != null) _pipTransitionFrames[token] = image;
    _pipTransitionFrameToken = token;
    _pendingPipTransitionToken = token;
    _pipTransitionTargetGeneration = null;
    _pipTransitionExpectedPosition = expectedPosition;
    _pipReadyCheckToken = null;
    _pipReadyRequest++;
    pipTransitionReadyToken.value = 0;
    pipTransitionToken.value = token;
    final staleTokens = _pipTransitionFrames.keys
        .where(
          (value) =>
              value != token &&
              (_pipTransitionFrameReferences[value] ?? 0) == 0,
        )
        .toList(growable: false);
    for (final staleToken in staleTokens) {
      _disposePipTransitionImage(_pipTransitionFrames.remove(staleToken));
    }
  }

  void _clearPipTransitionFrame() {
    if (_pipTransitionFrame == null &&
        _pendingPipTransitionToken == null &&
        _pipTransitionFrames.isEmpty) {
      return;
    }
    for (final image in _pipTransitionFrames.values) {
      _disposePipTransitionImage(image);
    }
    _pipTransitionFrames.clear();
    _pipTransitionFrameReferences.clear();
    _pipTransitionFrame = null;
    _pendingPipTransitionToken = null;
    _pipTransitionTargetGeneration = null;
    _pipReadyCheckToken = null;
    _pipReadyRequest++;
    final token = pipTransitionToken.value + 1;
    _pipTransitionFrameToken = token;
    pipTransitionReadyToken.value = token;
    pipTransitionToken.value = token;
  }

  bool hasPipTransitionFrame(int token) => _pipTransitionFrames[token] != null;

  void retainPipTransitionFrame(int token) {
    if (!_pipTransitionFrames.containsKey(token)) return;
    _pipTransitionFrameReferences.update(
      token,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
  }

  void releasePipTransitionFrame(int token) {
    final references = _pipTransitionFrameReferences[token] ?? 0;
    if (references > 1) {
      _pipTransitionFrameReferences[token] = references - 1;
      return;
    }
    _pipTransitionFrameReferences.remove(token);
    final frame = _pipTransitionFrames.remove(token);
    if (frame == null) return;
    _disposePipTransitionImage(frame);
    if (_pipTransitionFrameToken != token) return;
    _pipTransitionFrame = null;
    _pendingPipTransitionToken = null;
    _pipTransitionTargetGeneration = null;
    _pipReadyCheckToken = null;
    _pipReadyRequest++;
    pipTransitionReadyToken.value = token;
  }

  void _maybeMarkPipTransitionReady(
    PlPlayerSourceLease<Player> lease,
  ) {
    final token = _pendingPipTransitionToken;
    if (token == null || pipTransitionReadyToken.value == token) return;
    if (!_pipTransitionActive ||
        _pipTransitionTargetGeneration != lease.generation ||
        !lease.isCurrent(_videoPlayerController, requireActive: true)) {
      return;
    }
    final state = lease.player.state;
    if (state.width <= 0 ||
        state.height <= 0 ||
        state.buffering ||
        !state.playing ||
        state.position <= _pipTransitionExpectedPosition ||
        _pipReadyCheckToken == token) {
      return;
    }
    final request = ++_pipReadyRequest;
    _pipReadyCheckToken = token;
    unawaited(
      _confirmPipTransitionReady(lease, token, request),
    );
  }

  Future<void> _confirmPipTransitionReady(
    PlPlayerSourceLease<Player> lease,
    int token,
    int request,
  ) async {
    ui.Image? frame;
    try {
      frame = await _screenshotWithTimeout(lease.player);
    } catch (_) {
      // A source-scoped timeout below releases the retained image if capture
      // cannot confirm that a decoded frame is available.
    }
    try {
      if (frame == null) return;
      if (request != _pipReadyRequest ||
          _pendingPipTransitionToken != token ||
          _pipTransitionTargetGeneration != lease.generation ||
          !_pipTransitionActive ||
          !lease.isCurrent(_videoPlayerController, requireActive: true)) {
        return;
      }
      final state = lease.player.state;
      if (state.width <= 0 ||
          state.height <= 0 ||
          state.buffering ||
          !state.playing) {
        return;
      }
      pipTransitionReadyToken.value = token;
      _pendingPipTransitionToken = null;
    } finally {
      frame?.dispose();
      if (_pipReadyCheckToken == token) _pipReadyCheckToken = null;
    }
  }

  /// Drop the texture geometry published by the previous source before a
  /// replacement is opened. Keep the native texture id: Android reuses the
  /// same controller across source changes and does not republish the id when
  /// only the source parameters change.
  void _clearVideoSurfaceBinding() {
    final controller = _videoController;
    if (controller == null) return;
    controller.rect.value = null;
  }

  bool isSourceOwnerActive(Object sourceOwner) =>
      _sourceCoordinator.isOwnerActive(sourceOwner);

  bool _isPlayerOperationCurrent(
    int generation,
    Player player, {
    bool requireActive = false,
  }) => _sourceCoordinator.isPlayerCurrent(
    generation,
    player,
    requireActive: requireActive,
  );

  // offline
  bool get isFileSource => dataSource is FileSource;

  // 初始化资源
  Future<bool> setDataSource(
    DataSource dataSource, {
    required Object sourceOwner,
    bool isLive = false,
    bool autoplay = true,
    bool Function()? shouldAutoplay,
    // 初始化播放位置
    Duration? seekTo,
    PlaybackResume? playbackResume,
    // 初始化播放速度
    double speed = 1.0,
    int? width,
    int? height,
    Duration? duration,
    // 方向
    bool? isVertical,
    // 记录历史记录
    int? aid,
    String? bvid,
    int? cid,
    int? roomId,
    int? epid,
    int? seasonId,
    int? pgcType,
    VideoType? videoType,
    void Function(bool Function() stillCurrent)? onSourceRejected,
    VoidCallback? onInit,
    Volume? volume,
    bool autoFullScreenFlag = false,
    int? rotate,
  }) async {
    if (shouldAutoplay == null) _cancelLiveMediaRecovery();
    final resumeState = playbackResume ?? PlaybackResume();
    final nextContextKey = _buildSourceContextKey(
      isLive: isLive,
      videoType: videoType,
      bvid: bvid,
      cid: cid,
      epId: epid,
      seasonId: seasonId,
      roomId: roomId,
    );
    await _releaseLongPressForSourceSwitch();
    return _runAfterPipSourceCapture(
      () async {
        if (shouldAutoplay?.call() == false) return Future.value(false);
        _playbackResume = resumeState;
        final opened = await _sourceCoordinator.openSource(
          owner: sourceOwner,
          prepare: (attempt) => _prepareSource(
            attempt: attempt,
            dataSource: dataSource,
            isLive: isLive,
            autoplay: autoplay,
            shouldAutoplay: shouldAutoplay,
            seekTo: seekTo,
            playbackResume: resumeState,
            speed: speed,
            width: width,
            height: height,
            duration: duration,
            isVertical: isVertical,
            aid: aid,
            bvid: bvid,
            cid: cid,
            roomId: roomId,
            epid: epid,
            seasonId: seasonId,
            pgcType: pgcType,
            videoType: videoType,
            onInit: onInit,
            volume: volume,
            autoFullScreenFlag: autoFullScreenFlag,
            rotate: rotate,
            sourceOwner: sourceOwner,
          ),
          onError: (err, stackTrace, attempt) {
            if (attempt.isCurrent) {
              // On failure the coordinator deactivates this attempt and advances
              // once. A subsequent open/invalidation must cancel the fallback.
              final failedGeneration = attempt.generation + 1;
              onSourceRejected?.call(
                () =>
                    _sourceCoordinator.isCurrent(failedGeneration) &&
                    !_sourceCoordinator.processing &&
                    _sourceCoordinator.activeGeneration == null,
              );
              dataStatus.value = DataStatus.error;
            }
            if (kDebugMode) {
              debugPrint(stackTrace.toString());
              debugPrint(
                'PlPlayer source setup failed (${err.runtimeType})',
              );
            }
          },
        );
        if (opened && identical(_playbackResume, resumeState)) {
          await _updatePlaybackResume();
        }
        return opened;
      },
      nextContextKey: nextContextKey,
      expectedPosition: resumeState.pendingTarget ?? seekTo ?? Duration.zero,
    );
  }

  Future<PlPlayerPreparedSource<Player>?> _prepareSource({
    required PlPlayerSourceAttempt<Player> attempt,
    required DataSource dataSource,
    required bool isLive,
    required bool autoplay,
    required bool Function()? shouldAutoplay,
    required Duration? seekTo,
    required PlaybackResume? playbackResume,
    required double speed,
    required int? width,
    required int? height,
    required Duration? duration,
    required bool? isVertical,
    required int? aid,
    required String? bvid,
    required int? cid,
    required int? roomId,
    required int? epid,
    required int? seasonId,
    required int? pgcType,
    required VideoType? videoType,
    required VoidCallback? onInit,
    required Volume? volume,
    required bool autoFullScreenFlag,
    required int? rotate,
    required Object sourceOwner,
  }) async {
    bool isCurrent() => attempt.isCurrent && shouldAutoplay?.call() != false;
    attempt.registerAbort(_abortUncommittedSourcePlayer);
    if (!isCurrent()) return null;
    PlayerDiagnostics.beginSource();
    final prepareStopwatch = Stopwatch()..start();
    final nextVideoContextKey = _buildSourceContextKey(
      isLive: isLive,
      videoType: videoType,
      bvid: bvid,
      cid: cid,
      epId: epid,
      seasonId: seasonId,
      roomId: roomId,
    );
    final shouldResetTempSettings =
        tempPlayerConf &&
        _activeVideoContextKey != null &&
        nextVideoContextKey != null &&
        nextVideoContextKey != _activeVideoContextKey;
    if (shouldResetTempSettings) {
      resetTempSettings(
        nextPgcType: pgcType,
        sourceGeneration: attempt.generation,
      );
      if (!isCurrent()) return null;
    }
    _activeVideoContextKey = nextVideoContextKey;
    _playbackResume = playbackResume;
    if (duration != null) _playbackResume?.constrainToDuration(duration);
    // `getInstance(isLive: false)` may already have changed the public mode.
    // Keep the previous room id until this point to detect a live-to-VOD handoff.
    if (roomId == null && this.roomId != null) {
      onlyPlayAudio.value = false;
    }
    if (dataSource is FileSource && dataSource.audioOnly) {
      onlyPlayAudio.value = true;
    }
    this.isLive = isLive;
    _videoType = videoType ?? VideoType.ugc;
    this.width = width;
    this.height = height;
    this.dataSource = dataSource;
    final sourceOnlyPlayAudio = onlyPlayAudio.value;
    // 初始化视频倍速
    // _playbackSpeed.value = speed;
    // 初始化数据加载状态
    dataStatus.value = DataStatus.loading;
    // 初始化全屏方向
    _isVertical = isVertical ?? false;
    _aid = aid;
    _bvid = bvid;
    this.cid = cid;
    this.roomId = roomId;
    _epid = epid;
    _seasonId = seasonId;
    _pgcType = pgcType;

    if (showSeekPreview) {
      _clearPreview();
    }
    if (_videoPlayerController != null &&
        _videoPlayerController!.state.playing) {
      await _pauseForSourceSwitch(attempt);
      if (!isCurrent()) return null;
    }

    if (_playerCount == 0 || !isCurrent()) return null;
    // 配置Player 音轨、字幕等等
    final preparedMedia = await _prepareVideoSource(
      dataSource,
      seekTo,
      volume,
      rotate: rotate,
      attempt: attempt,
    );
    if (preparedMedia == null) return null;
    PlayerDiagnostics.record(
      'source media prepared after ${prepareStopwatch.elapsedMilliseconds}ms live=$isLive',
    );
    final (:player, :media, :primarySource) = preparedMedia;

    if (_playerCount == 0 || !isCurrent()) {
      if (_playerCount == 0 && identical(_videoPlayerController, player)) {
        _videoPlayerController = null;
        _videoController = null;
        await player.dispose();
      }
      return null;
    }

    final sourceErrorContext = PlPlayerSourceErrorContext(
      primarySource: primarySource,
      isFileSource: dataSource is FileSource,
      isLive: isLive,
      onlyPlayAudio: sourceOnlyPlayAudio,
    );
    var openingErrors = PlPlayerOpeningErrorAccumulator();

    void captureOpeningError(String event) {
      if (event.contains('No video or audio streams selected') ||
          (_pendingAudioFallback != null &&
              event.startsWith('Can not open external file '))) {
        openingErrors.add(PlPlayerSourceErrorAction.fatalOpen, event);
        return;
      }
      openingErrors.add(
        PlPlayerSourceErrorPolicy.classify(
          event: event,
          context: sourceErrorContext,
          phase: PlPlayerSourceErrorPhase.opening,
        ),
        event,
      );
    }

    void ensureOpeningSucceeded() {
      if (openingErrors.hasFatalPrimaryError) {
        throw StateError('Player reported an error while opening source');
      }
    }

    return PlPlayerPreparedSource<Player>(
      player: player,
      subscribe: (lease) => _createSourceListeners(
        player,
        lease,
        sourceErrorContext: sourceErrorContext,
        sourceDataSource: dataSource,
        onOpeningError: captureOpeningError,
      ),
      open: (lease) async {
        assert(!isLive || seekTo == null);
        final openStopwatch = Stopwatch()..start();
        PlayerDiagnostics.record('open start ${diagnosticSnapshot()}');
        PlayerDiagnostics.record(
          'source kind=${hasIndependentAudio(media)
              ? "external-audio"
              : media.uri.startsWith("edl://")
              ? "edl"
              : "direct"} '
          'host=${Uri.tryParse(primarySource)?.host} '
          'separateAudio=${dataSource.audioSource?.isNotEmpty == true}',
        );
        Timer(const Duration(seconds: 10), () {
          if (lease.isCurrent(_videoPlayerController)) {
            PlayerDiagnostics.record('open +10s ${diagnosticSnapshot()}');
          }
        });
        try {
          await openVod(
            player,
            media,
            ranged:
                dataSource is! FileSource &&
                _parallelProxy == null &&
                supportsRange(
                  primarySource,
                  enabled: Pref.enableHttpRange,
                  live: isLive,
                ),
            current: () => lease.isCurrent(_videoPlayerController),
            beforeRetry: () {
              openingErrors = PlPlayerOpeningErrorAccumulator();
            },
          );
          await Future<void>.delayed(Duration.zero);
          ensureOpeningSucceeded();
        } catch (_) {
          final direct = _parallelDirectMedia ?? _nextFallbackMedia();
          if (direct == null || !lease.isCurrent(_videoPlayerController)) {
            rethrow;
          }
          final proxy = _parallelProxy;
          _parallelProxy = null;
          _parallelDirectMedia = null;
          _pendingAudioFallback = null;
          await proxy?.close();
          if (!lease.isCurrent(_videoPlayerController)) return;
          openingErrors = PlPlayerOpeningErrorAccumulator();
          await player.open(direct, play: false);
        }
        if (lease.isCurrent(_videoPlayerController)) {
          applyVideoPictureParameters(player, sourceOnlyPlayAudio);
        }
        PlayerDiagnostics.record(
          'open returned after ${openStopwatch.elapsedMilliseconds}ms ${diagnosticSnapshot()}',
        );
        // media-kit reports some native open failures only through its
        // asynchronous error stream instead of completing open with an
        // error. Give queued error delivery a turn before committing.
        await Future<void>.delayed(Duration.zero);
        ensureOpeningSucceeded();
      },
      didOpen: (lease) {
        // Close the synchronous handoff between the open-stage check and the
        // coordinator's active-source commit.
        ensureOpeningSucceeded();
        // The coordinator invalidates the old source before opening this one;
        // advance again when the new source is committed so a reused native
        // controller gets a fresh surface gate at both boundaries.
        sourceRevision.value++;
        if (isLive) {
          _liveSourceOnlyAudio = sourceOnlyPlayAudio;
        }
        _syncPlayerStateAfterOpen(lease);
        updateDuration(duration ?? player.state.duration);
        position.value = buffered.value = seekTo?.inSeconds ?? 0;
        seekPosition.value = position.value;
        isSeeking.value = false;
        for (final error in openingErrors.deferredErrors) {
          if (!lease.isCurrent(
            _videoPlayerController,
            requireActive: true,
          )) {
            return;
          }
          final keepSource = _handleSourceError(
            error.event,
            lease,
            sourceErrorContext,
            dataSource,
            disposition: error.action,
            fromOpening: true,
          );
          if (!keepSource) {
            _sourceCoordinator.invalidate();
            return;
          }
        }
        if (!lease.isCurrent(
          _videoPlayerController,
          requireActive: true,
        )) {
          return;
        }
        _maybeMarkPipTransitionReady(lease);
        dataStatus.value = .loaded;
        if (autoFullScreenFlag && autoEnterFullScreen) {
          triggerFullScreen(status: true);
        }
      },
      initialize: (lease) async {
        final initializeStopwatch = Stopwatch()..start();
        await _initializePlayer(
          lease,
          autoplay: autoplay,
          onlyPlayAudioForSource: sourceOnlyPlayAudio,
          shouldAutoplay: shouldAutoplay,
        );
        PlayerDiagnostics.record(
          'source initialized after ${initializeStopwatch.elapsedMilliseconds}ms playing=${lease.player.state.playing}',
        );
        if (lease.isCurrent(_videoPlayerController, requireActive: true) &&
            isSourceOwnerActive(sourceOwner)) {
          onInit?.call();
        }
      },
      discard: attempt.abort,
    );
  }

  Future<void> _abortUncommittedSourcePlayer() async {
    final proxy = _parallelProxy;
    _parallelProxy = null;
    _parallelDirectMedia = null;
    _pendingAudioFallback = null;
    await proxy?.close();
    final player = _videoPlayerController;
    _videoPlayerController = null;
    _videoController = null;
    if (player != null) {
      await player.dispose();
    }
  }

  ParallelMediaProxy? _parallelProxy;
  Media? _parallelDirectMedia;
  Media? _pendingAudioFallback;
  final _cdnFallbackMedia = <Media>[];
  bool _useCdnFallback = false;

  Media? _nextFallbackMedia() => _cdnFallbackMedia.isEmpty
      ? _pendingAudioFallback
      : _cdnFallbackMedia.removeAt(0);

  void _handleSourceInvalidated() {
    _pendingAudioFallback = null;
    _cdnFallbackMedia.clear();
    _useCdnFallback = false;
    final proxy = _parallelProxy;
    _parallelProxy = null;
    _parallelDirectMedia = null;
    unawaited(proxy?.close());
    _cancelVideoRestore('source invalidated');
    _disabledVideo = null;
    _pipTransitionTargetGeneration = null;
    _pipReadyCheckToken = null;
    _pipReadyRequest++;
    _clearVideoSurfaceBinding();
    sourceRevision.value++;
    _livePlaybackRequested = false;
    _livePausedForInterruption = false;
    _livePausedForLifecycle = false;
    _liveSourceOnlyAudio = null;
    _stopLiveStallMonitor();
    unawaited(WakelockPlus.disable());
    _sourceCoordinator.releaseSourceTimer(_timer, cancel: true);
    _timer = null;
    volumeTimer?.cancel();
    volumeTimer = null;
    volumeIndicator.value = false;
    volumeInterceptEventStream = false;
    cancelLongPressTimer();
    _cancelSubForSeek();
    _dismissSourceScopedScreenshot();
    seekToPos = null;
    isSeeking.value = false;
    clearHoverPreview();
    _previewSeconds = null;
    seekPosition.value = position.value;
  }

  void _startLiveStallMonitor(PlPlayerSourceLease<Player> lease) {
    _stopLiveStallMonitor();
    if (!isLive) return;
    final epoch = _liveMonitorEpoch;
    _lastLiveActivityAt = DateTime.now();
    _lastLivePosition = lease.player.state.position;
    _lastLivePlaybackProbe = _readLivePlaybackProbe(lease.player);
    _lastLiveAudioProbe = _readLiveAudioProbe(lease.player);
    _liveMonitorOnlyAudio = _liveSourceOnlyAudio ?? onlyPlayAudio.value;
    _liveCacheUnderrunSince = null;
    _liveAudioProbeUnavailableSince = _lastLiveAudioProbe == null
        ? DateTime.now()
        : null;
    _liveStallTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_checkLiveStall(lease, epoch)),
    );
  }

  void _stopLiveStallMonitor() {
    _liveMonitorEpoch++;
    _liveStallTimer?.cancel();
    _liveStallTimer = null;
    _lastLiveActivityAt = null;
    _lastLivePosition = null;
    _lastLivePlaybackProbe = null;
    _lastLiveAudioProbe = null;
    _liveMonitorOnlyAudio = null;
    _liveCacheUnderrunSince = null;
    _liveAudioProbeUnavailableSince = null;
    _liveRecoveryInFlight = false;
    _liveRecoveryFailureCount = 0;
    _nextLiveRecoveryAt = null;
  }

  String? _readLivePlaybackProbe(Player player) {
    try {
      final values =
          <String>[
            player.getProperty('time-pos').trim(),
            player.getProperty('audio-pts').trim(),
          ].where((value) {
            final lower = value.toLowerCase();
            return value.isNotEmpty && lower != 'nan' && lower != 'none';
          });
      return values.isEmpty ? null : values.join('|');
    } catch (_) {
      return null;
    }
  }

  String? _readLiveAudioProbe(Player player) {
    try {
      final value = player.getProperty('audio-pts').trim();
      final lower = value.toLowerCase();
      if (value.isEmpty || lower == 'nan' || lower == 'none') return null;
      return value;
    } catch (_) {
      return null;
    }
  }

  bool _readLiveCacheUnderrun(Player player) {
    try {
      final pausedForCache = player
          .getProperty('paused-for-cache')
          .trim()
          .toLowerCase();
      if (pausedForCache == 'yes' ||
          pausedForCache == 'true' ||
          pausedForCache == '1') {
        return true;
      }
      // mpv reports cache-buffering-state=0 during normal playback. Treat
      // only its explicit paused-for-cache state as cache exhaustion; PTS
      // and the real player state provide the separate stall signal.
      return false;
    } catch (_) {
      return false;
    }
  }

  void _markLiveActivity(Player player, Duration position) {
    if (!isLive || !identical(player, _videoPlayerController)) return;
    // The media clock can continue to advance after Android audio output has
    // stopped. Audio-only live playback is therefore monitored via audio PTS
    // in [_checkLiveStall], rather than via the video position stream.
    if (onlyPlayAudio.value) return;
    if (_lastLivePosition == null || position != _lastLivePosition) {
      _lastLivePosition = position;
      _lastLiveActivityAt = DateTime.now();
      _liveRecoveryFailureCount = 0;
      _nextLiveRecoveryAt = null;
    }
  }

  Future<void> _checkLiveStall(
    PlPlayerSourceLease<Player> lease,
    int epoch,
  ) async {
    if (!isLive ||
        epoch != _liveMonitorEpoch ||
        _liveRecoveryInFlight ||
        _liveRecoveryAttempt != null ||
        _sourceCoordinator.processing ||
        !lease.isCurrent(_videoPlayerController, requireActive: true)) {
      return;
    }

    if (!_livePlaybackRequested ||
        _livePausedForInterruption ||
        _livePausedForLifecycle ||
        (!visible && !continuePlayInBackground.value)) {
      return;
    }

    final monitorOnlyAudio = _liveMonitorOnlyAudio;
    if (monitorOnlyAudio == null || monitorOnlyAudio != onlyPlayAudio.value) {
      // The room switches mode optimistically. Keep this lease alive until
      // replacement invalidates it, so failed switches can resume monitoring.
      _lastLiveActivityAt = DateTime.now();
      _liveCacheUnderrunSince = null;
      return;
    }

    final player = lease.player;
    final probe = _readLivePlaybackProbe(player);
    final audioProbe = _readLiveAudioProbe(player);
    final position = player.state.position;
    final audioProgressed =
        audioProbe != null && audioProbe != _lastLiveAudioProbe;
    final mediaProgressed =
        (probe != null && probe != _lastLivePlaybackProbe) ||
        position != _lastLivePosition;
    final hasReliableAudioProbe = audioProbe != null;
    final now = DateTime.now();
    final cacheUnderrun = _readLiveCacheUnderrun(player);
    if (cacheUnderrun) {
      _liveCacheUnderrunSince ??= now;
    } else {
      _liveCacheUnderrunSince = null;
    }
    final cacheSince = _liveCacheUnderrunSince;
    final cacheStalled =
        cacheSince != null &&
        now.difference(cacheSince) >= const Duration(seconds: 10);
    if (monitorOnlyAudio) {
      if (hasReliableAudioProbe) {
        _liveAudioProbeUnavailableSince = null;
      } else {
        _liveAudioProbeUnavailableSince ??= now;
      }
    }
    if (liveStreamAdvancing(
      audioOnly: monitorOnlyAudio,
      playing: player.state.playing,
      cacheStalled: cacheStalled,
      mediaAdvanced: mediaProgressed,
      hasAudioClock: hasReliableAudioProbe,
      audioAdvanced: audioProgressed,
    )) {
      _lastLivePlaybackProbe = probe;
      _lastLiveAudioProbe = audioProbe;
      _lastLivePosition = position;
      _lastLiveActivityAt = DateTime.now();
      _liveRecoveryFailureCount = 0;
      _nextLiveRecoveryAt = null;
      return;
    }

    // Do not refresh a healthy audio-only stream merely because an mpv
    // property is unavailable. Keep a bounded fallback so a platform build
    // without audio-pts support can still recover from a genuine native stall.
    if (monitorOnlyAudio &&
        !cacheStalled &&
        !hasReliableAudioProbe &&
        player.state.playing) {
      final unavailableSince = _liveAudioProbeUnavailableSince;
      if (unavailableSince == null ||
          now.difference(unavailableSince) < const Duration(seconds: 60)) {
        return;
      }
    }

    final nextRecovery = _nextLiveRecoveryAt;
    if (nextRecovery != null && now.isBefore(nextRecovery)) {
      return;
    }

    final lastActivity = _lastLiveActivityAt;
    if (lastActivity == null ||
        now.difference(lastActivity) < const Duration(seconds: 15)) {
      return;
    }

    final owner = _liveSourceRefreshOwner;
    final refresh = _liveSourceRefreshCallback;
    if (owner != null && !identical(owner, lease.owner)) return;
    final recoveryAttempt = Object();
    _liveRecoveryAttempt = recoveryAttempt;
    bool recoveryIsCurrent() =>
        identical(_liveRecoveryAttempt, recoveryAttempt) &&
        identical(_instance, this) &&
        identical(_liveSourceRefreshOwner, owner) &&
        !_livePausedForInterruption &&
        !_livePausedForLifecycle &&
        (visible || continuePlayInBackground.value);

    _liveRecoveryInFlight = true;
    CrashBreadcrumbs.record(
      'live stall audioOnly=$monitorOnlyAudio audioClock=$hasReliableAudioProbe cacheStalled=$cacheStalled epoch=$epoch',
    );
    _lastLiveActivityAt = now;
    isBuffering.value = true;
    _publishPlaybackState();
    var recovered = false;
    try {
      recovered = refresh != null
          ? await refresh(recoveryIsCurrent)
          : await _refreshPlayerNow(generation: lease.generation);
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('Live stall recovery failed: $error');
        debugPrint(stackTrace.toString());
      }
    } finally {
      if (identical(_liveRecoveryAttempt, recoveryAttempt)) {
        CrashBreadcrumbs.record(
          'live recovery success=$recovered epoch=$epoch',
        );
        _liveRecoveryAttempt = null;
        if (!recovered) videoPlayerServiceHandler?.endLiveRecovery();
      }
      if (epoch == _liveMonitorEpoch) {
        if (recovered) {
          _liveRecoveryFailureCount = 0;
          _nextLiveRecoveryAt = null;
          final generation = _activeSourceGeneration;
          final currentPlayer = _videoPlayerController;
          if (generation != null &&
              currentPlayer != null &&
              _sourceCoordinator.isActive(generation) &&
              playerStatus.isPlaying &&
              currentPlayer.state.playing) {
            await audioSessionHandler?.setActive(true);
          }
        } else {
          _liveRecoveryFailureCount = min(_liveRecoveryFailureCount + 1, 4);
          _nextLiveRecoveryAt = DateTime.now().add(
            Duration(seconds: min(60, 15 * _liveRecoveryFailureCount)),
          );
          if (lease.isCurrent(_videoPlayerController, requireActive: true)) {
            isBuffering.value = false;
            _publishPlaybackState(allowLiveRecovery: false);
          }
        }
        _liveRecoveryInFlight = false;
      }
    }
  }

  Future<void> _pauseForSourceSwitch(
    PlPlayerSourceAttempt<Player> attempt,
  ) async {
    final player = _videoPlayerController;
    if (player == null || !player.state.playing) return;
    final lease = attempt.bind(player);

    await player.pause();
    unawaited(WakelockPlus.disable());
    try {
      await audioSessionHandler?.setActive(false);
    } catch (_) {}
    if (!lease.isCurrent(_videoPlayerController)) return;

    playerStatus.value = PlayerStatus.paused;
    _publishPlaybackState();
  }

  String? shadersDirPath;
  Future<String> get copyShadersToExternalDirectory async {
    if (shadersDirPath != null) {
      return shadersDirPath!;
    }

    return shadersDirPath = await AssetUtils.getOrCopy(
      'assets/shaders',
      Assets.mpvAnime4KShaders.followedBy(Assets.mpvAnime4KShadersLite),
      path.join(appSupportDirPath, 'anime_shaders'),
    );
  }

  late final isAnim = _pgcType == 1 || _pgcType == 4;
  late final Rx<SuperResolutionType> superResolutionType =
      (isAnim ? Pref.superResolutionType : SuperResolutionType.disable).obs;
  Future<void> setShader([SuperResolutionType? type, NativePlayer? pp]) async {
    if (type == null) {
      type = superResolutionType.value;
    } else {
      superResolutionType.value = type;
      if (isAnim && !tempPlayerConf) {
        setting.put(SettingBoxKey.superResolutionType, type.index);
      }
    }
    pp ??= _videoPlayerController!;
    switch (type) {
      case SuperResolutionType.disable:
        return pp.command(const ['change-list', 'glsl-shaders', 'clr', '']);
      case SuperResolutionType.efficiency:
        return pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvAnime4KShadersLite,
          ),
        ]);
      case SuperResolutionType.quality:
        return pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvAnime4KShaders,
          ),
        ]);
    }
  }

  Future<(Player, VideoController)> _initPlayer() async {
    assert(_videoPlayerController == null);
    if (PlatformUtils.isMobile && Pref.enableAppVolume) {
      // 移动平台应用内音量模式：初始化系统音量
      systemVolume.value = (await FlutterVolumeController.getVolume()) ?? 1.0;
      // 从持久化存储读取应用内音量
      volume.value = Pref.appVolume;
    }
    final opt = {
      'video-sync': Pref.videoSync,
      if (Platform.isAndroid) 'ao': Pref.audioOutput,
      'volume':
          (PlatformUtils.isMobile
                  ? (Pref.enableAppVolume
                        ? volume.value * 100
                        : Pref.playerVolume)
                  : volume.value * 100)
              .clamp(0.0, 100.0)
              .toString(),
      'volume-max': kMaxVolume.toString(),
    };
    final autosync = Pref.autosync;
    if (autosync != '0') {
      opt['autosync'] = autosync;
    }

    final player = await Player.create(
      configuration: PlayerConfiguration(
        logLevel: .warn,
        options: opt,
      ),
    );

    assert(_videoController == null);

    try {
      final videoController = await VideoController.create(
        player,
        configuration: VideoControllerConfiguration(
          enableHardwareAcceleration: hwdec != null,
          androidAttachSurfaceAfterVideoParameters: false,
          hwdec: hwdec,
        ),
      );

      if (Platform.isAndroid) {
        // Avoid sizing the Android surface using mpv's idle window between media loads.
        player.setProperty('force-window', 'no');
      }

      player.setMediaHeader(
        userAgent: BrowserUa.pc,
        referer: HttpString.baseUrl,
      );
      return (player, videoController);
    } catch (error, stackTrace) {
      try {
        await player.dispose();
      } catch (_) {}
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  late final buffer = Pref.initBuffer(_playbackSpeed.value);
  late final liveBuffer = Pref.initLiveBuffer();

  // 配置播放器
  Future<({Player player, Media media, String primarySource})?>
  _prepareVideoSource(
    DataSource dataSource,
    Duration? seekTo,
    Volume? volume, {
    int? rotate,
    required PlPlayerSourceAttempt<Player> attempt,
  }) async {
    bool isCurrent() => attempt.isCurrent;
    if (!isCurrent()) return null;
    isBuffering.value = false;
    _heartDuration = 0;

    danmakuController?.clear();

    var player = _videoPlayerController;

    if (player == null) {
      final created = await _initPlayer();
      player = created.$1;
      if (_playerCount == 0 || !isCurrent()) {
        await player.dispose();
        return null;
      }
      _videoController = created.$2;
      _videoPlayerController = player;
      if (isAnim && superResolutionType.value != .disable) {
        await setShader();
        if (!isCurrent()) return null;
      }
    }

    final Map<String, String> extras = {
      if (rotate != null) 'video-rotate': rotate.toString(),
      if (dataSource is FileSource)
        'cache': 'no'
      else if (isLive)
        ...liveBuffer
      else
        ...buffer,
      if (isLive) 'vid': onlyPlayAudio.value ? 'no' : 'auto',
    };
    if (!isLive) audioFilterExtras(volume, map: extras);

    Map<String, String>? mediaExtras(String video, String? audio) {
      if (!isLive &&
          dataSource is NetworkSource &&
          VideoUtils.needsAkamaiBoundedRange(
            video,
            audio,
            onlyAudio: onlyPlayAudio.value,
          )) {
        final options = extras['stream-lavf-o'];
        return {
          ...extras,
          'stream-lavf-o': [
            if (options != null && options.isNotEmpty) options,
            'request_size=4194304',
          ].join(','),
        };
      }
      return extras.isEmpty ? null : extras;
    }

    Media mediaFor(
      String video,
      String? audio, {
      bool independentAudio = false,
    }) => buildPlaybackMedia(
      video: video,
      audio: audio,
      onlyAudio: onlyPlayAudio.value,
      start: _playbackResume?.pendingTarget ?? seekTo,
      extras: mediaExtras(video, audio),
      independentAudio: independentAudio,
    );

    var primarySource = dataSource.videoSource;
    String video = primarySource;
    String? preparedAudio = dataSource.audioSource;
    _cdnFallbackMedia.clear();
    if (!isLive && dataSource is NetworkSource) {
      final videos = dataSource.videoFallbacks;
      final audios = dataSource.audioFallbacks;
      for (var i = 0; i < max(videos.length, audios.length) && i < 3; i++) {
        final fallbackVideo = i < videos.length ? videos[i] : video;
        final fallbackAudio = i < audios.length ? audios[i] : preparedAudio;
        if (fallbackVideo == video && fallbackAudio == preparedAudio) continue;
        _cdnFallbackMedia.add(mediaFor(fallbackVideo, fallbackAudio));
      }
    }
    if (!isLive && dataSource is NetworkSource && Pref.parallelPlayback) {
      final systemProxy = SystemProxyConfig.resolve(
        enabled: Pref.enableSystemProxy,
        host: Pref.systemProxyHost,
        port: Pref.systemProxyPort,
      );
      final proxy = ParallelMediaProxy(
        proxyDirective: systemProxy.isValid
            ? systemProxy.httpProxyDirective
            : null,
      );
      _parallelProxy = proxy;
      _parallelDirectMedia = mediaFor(
        dataSource.videoSource,
        dataSource.audioSource,
      );
      try {
        if (systemProxy.isInvalid) {
          throw StateError('Invalid proxy configuration');
        }
        final source = dataSource;
        final headers = {
          'user-agent': source.userAgent ?? BrowserUa.pc,
          'referer': source.referer ?? HttpString.baseUrl,
        };
        final audio = preparedAudio;
        final prepared = await Future.wait<String?>([
          if (!onlyPlayAudio.value || audio == null || audio.isEmpty)
            proxy.register(video, headers: headers)
          else
            Future.value(video),
          if (audio != null && audio.isNotEmpty)
            proxy.register(audio, headers: headers)
          else
            Future.value(audio),
        ]).timeout(const Duration(seconds: 6));
        // Keep the original URL if a mixed Future.wait inference produces a
        // nullable video result. The video branch always supplies a URL.
        video = prepared[0] ?? video;
        preparedAudio = prepared[1];
        if (!isCurrent()) {
          await proxy.close();
          return null;
        }
      } catch (_) {
        await proxy.close();
        if (identical(_parallelProxy, proxy)) _parallelProxy = null;
        _parallelDirectMedia = null;
        video = dataSource.videoSource;
        preparedAudio = dataSource.audioSource;
      }
    }
    if (!isCurrent()) return null;
    final media = mediaFor(
      video,
      preparedAudio,
      independentAudio:
          Platform.isAndroid &&
          !isLive &&
          dataSource is NetworkSource &&
          continuePlayInBackground.value &&
          Pref.backgroundAudioMode != BackgroundAudioMode.off,
    );
    if (onlyPlayAudio.value && preparedAudio?.isNotEmpty == true) {
      primarySource = dataSource.audioSource!;
    }
    // Keep a conventional EDL only until mpv confirms the audio track.
    // It must not turn a later rebuffer into a full source reload.
    _pendingAudioFallback = hasIndependentAudio(media)
        ? _parallelDirectMedia ?? mediaFor(video, preparedAudio)
        : null;
    if (dataSource case final NetworkSource source) {
      final userAgent = source.userAgent ?? BrowserUa.pc;
      final referer = source.referer ?? HttpString.baseUrl;
      player
        ..setMediaHeader(userAgent: userAgent, referer: referer)
        ..setProperty('user-agent', userAgent)
        ..setProperty('referrer', referer);
    }
    return (
      player: player,
      // Classify failures against the source that Media opens as primary.
      // Combined EDL keeps video primary; audio-only uses the audio source.
      primarySource: primarySource,
      media: media,
    );
  }

  void _syncPlayerStateAfterOpen(PlPlayerSourceLease<Player> lease) {
    final player = lease.player;
    if (!lease.isCurrent(_videoPlayerController, requireActive: true)) {
      return;
    }
    final state = player.state;
    position.value = state.position.inSeconds;
    seekPosition.value = position.value;
    updateDuration(state.duration);
    playerStatus.value = state.completed
        ? PlayerStatus.completed
        : state.playing
        ? PlayerStatus.playing
        : PlayerStatus.paused;
    unawaited(WakelockPlus.toggle(enable: state.playing));
    _syncLiveMediaSession();
    _publishPlaybackState();
  }

  Future<bool> refreshPlayer({int? generation}) {
    if (dataSource is FileSource) {
      return Future<bool>.value(false);
    }
    if (isLive && _liveSourceRefreshCallback != null) {
      return _refreshLiveSourceWithPipCapture();
    }
    final expectedPosition = isLive
        ? Duration.zero
        : _videoPlayerController?.state.position ?? Duration.zero;
    return _runAfterPipSourceCapture(
      () => _refreshPlayerNow(generation: generation),
      expectedPosition: expectedPosition,
      forceCapture: true,
    );
  }

  Future<bool> _refreshLiveSourceWithPipCapture() async {
    await _capturePipTransitionFrame(force: true);
    if (_pendingPipTransitionToken != null) {
      _pipTransitionTargetGeneration = _sourceCoordinator.currentGeneration;
    }
    final refresh = _liveSourceRefreshCallback;
    if (refresh == null) return false;
    _cancelLiveMediaRecovery();
    return refresh(null);
  }

  Future<bool> _refreshPlayerNow({int? generation}) {
    if (isLive) {
      final refresh = _liveSourceRefreshCallback;
      if (refresh != null) {
        _cancelLiveMediaRecovery();
        return refresh(null);
      }
    }
    // Refresh reopens the current native player without invalidating the
    // coordinator generation. Invalidate the Flutter surface gate before the
    // request enters the serialized queue so the old frame cannot remain
    // visible while an earlier operation is draining.
    _cancelVideoRestore('refresh');
    _disabledVideo = null;
    _clearVideoSurfaceBinding();
    sourceRevision.value++;
    return _sourceCoordinator.refresh(
      generation: generation,
      open: (lease) async {
        final ctr = lease.player;
        if (ctr.current.isEmpty) return false;
        final proxy = _parallelProxy;
        final direct = proxy?.hasFailed == true
            ? _parallelDirectMedia
            : (!isLive && _useCdnFallback ? _nextFallbackMedia() : null);
        _useCdnFallback = false;
        final media = isLive
            ? ctr.current.last
            : (direct ?? ctr.current.last).copyWith(
                start: _playbackResume?.pendingTarget ?? ctr.state.position,
              );
        if (direct != null) {
          _pendingAudioFallback = null;
          _parallelProxy = null;
          _parallelDirectMedia = null;
          await proxy?.close();
        }
        if (isLive &&
            _livePlaybackRequested &&
            !_livePausedForInterruption &&
            !_livePausedForLifecycle) {
          try {
            await audioSessionHandler?.setActive(true);
          } catch (_) {}
        }
        PlayerDiagnostics.record(
          'source reopen generation=${lease.generation} revision=${sourceRevision.value} '
          'fallback=${direct != null} positionMs=${ctr.state.position.inMilliseconds}',
        );
        await ctr.open(media, play: false);
        if (!lease.isCurrent(_videoPlayerController, requireActive: true)) {
          return false;
        }
        applyVideoPictureParameters(ctr);
        await setVolumeCapped(
          ctr,
          PlatformUtils.isMobile && !Pref.enableAppVolume
              ? Pref.playerVolume / 100
              : volume.value,
          newSource: true,
        );
        if (!lease.isCurrent(_videoPlayerController, requireActive: true)) {
          return false;
        }
        if (!isLive ||
            (_livePlaybackRequested &&
                !_livePausedForInterruption &&
                !_livePausedForLifecycle)) {
          await ctr.play();
        }
        return true;
      },
      didOpen: (lease) {
        _syncPlayerStateAfterOpen(lease);
        if (!lease.isCurrent(_videoPlayerController, requireActive: true)) {
          return;
        }
        _maybeMarkPipTransitionReady(lease);
        isBuffering.value = false;
        if (isLive && lease.player.state.playing) {
          _livePlaybackRequested = true;
          _livePausedForInterruption = false;
          _startLiveStallMonitor(lease);
        }
        if (isLive &&
            _livePlaybackRequested &&
            !_livePausedForInterruption &&
            !_livePausedForLifecycle &&
            lease.player.state.playing) {
          unawaited(audioSessionHandler?.setActive(true));
        }
      },
    );
  }

  // 开始播放
  Future<void> _applyLiveAudioTrack(
    PlPlayerSourceLease<Player> sourceLease,
    bool onlyAudio,
  ) async {
    final player = sourceLease.player;
    for (var attempt = 0; attempt < 20; attempt++) {
      if (!sourceLease.isCurrent(_videoPlayerController, requireActive: true)) {
        return;
      }
      final videoTracks = player.state.tracks.video;
      final hasRealVideoTrack = videoTracks.any(
        (track) => track.id != 'auto' && track.id != 'no',
      );
      if (hasRealVideoTrack || attempt == 19) {
        if (onlyAudio && !hasRealVideoTrack) {
          return;
        }
        await player.setVideoTrack(
          onlyAudio ? VideoTrack.no() : VideoTrack.auto(),
        );
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> _initializePlayer(
    PlPlayerSourceLease<Player> sourceLease, {
    required bool autoplay,
    bool? onlyPlayAudioForSource,
    bool Function()? shouldAutoplay,
  }) async {
    final player = sourceLease.player;
    bool isCurrent() =>
        _instance != null &&
        sourceLease.isCurrent(_videoPlayerController, requireActive: true);
    if (!isCurrent()) return;
    // 设置倍速
    if (isLive) {
      await _setPlaybackSpeedForSource(1.0, sourceLease);
      if (!isCurrent()) return;
    } else {
      if (player.state.rate != _playbackSpeed.value) {
        await _setPlaybackSpeedForSource(_playbackSpeed.value, sourceLease);
        if (!isCurrent()) return;
      }
    }
    await setVolumeCapped(
      player,
      PlatformUtils.isMobile && !Pref.enableAppVolume
          ? Pref.playerVolume / 100
          : volume.value,
      newSource: true,
    );
    if (!isCurrent()) return;
    _initVideoFit();
    if (isLive) {
      await _applyLiveAudioTrack(
        sourceLease,
        onlyPlayAudioForSource ?? onlyPlayAudio.value,
      );
    } else {
      await applyOnlyPlayAudioTrack();
    }
    if (!isCurrent()) return;
    // 自动播放
    if (autoplay && shouldAutoplay?.call() != false) {
      await playIfExists();
    }
  }

  final Set<ValueChanged<Duration>> _positionListeners = {};
  final Set<ValueChanged<Duration>> _seekListeners = {};
  final Set<ValueChanged<PlayerStatus>> _statusListeners = {};

  /// 播放事件监听
  Iterable<StreamSubscription<dynamic>> _createSourceListeners(
    Player player,
    PlPlayerSourceLease<Player> sourceLease, {
    required PlPlayerSourceErrorContext sourceErrorContext,
    required DataSource sourceDataSource,
    void Function(String event)? onOpeningError,
  }) {
    final stream = player.stream;
    bool isCurrent() => sourceLease.isCurrent(
      _videoPlayerController,
      requireActive: true,
    );
    return [
      if (Platform.isAndroid && !isLive)
        stream.track.listen((_) {
          if (isCurrent()) _syncBackgroundTrack();
        }),

      /// playing
      stream.playing.listen((bool playing) {
        if (!isCurrent()) return;
        if (playing) {
          _syncBackgroundTrack();
          _maybeMarkPipTransitionReady(sourceLease);
        }
        WakelockPlus.toggle(enable: playing);
        if (playing) {
          if (isLive) {
            _livePlaybackRequested = true;
            _livePausedForInterruption = false;
            _livePausedForLifecycle = false;
          }
          if (_isAutoEnterPip) {
            if (_isCurrVideoPage || _isInInAppPip) {
              enterPip(autoEnter: true);
            } else {
              _disableAutoEnterPip();
            }
          }
          playerStatus.value = .playing;
          if (isLive) {
            _startLiveStallMonitor(sourceLease);
          }
        } else {
          if (isLive) {
            final pausedByLifecycle =
                !visible && !continuePlayInBackground.value;
            if (pausedByLifecycle && _livePlaybackRequested) {
              _livePausedForLifecycle = true;
            }
            final expectedPause =
                !_livePlaybackRequested ||
                _livePausedForInterruption ||
                _livePausedForLifecycle;
            if (expectedPause) {
              isBuffering.value = false;
              _stopLiveStallMonitor();
              playerStatus.value = .paused;
            } else {
              // Native output stopped while the user still expects a live
              // stream. Keep the intent for recovery, but expose the actual
              // paused state instead of reporting a false playing status.
              isBuffering.value = true;
              playerStatus.value = .paused;
              if (_liveStallTimer == null) {
                _startLiveStallMonitor(sourceLease);
              }
            }
          } else {
            _cancelVideoRestore('paused');
            playerStatus.value = .paused;
          }
          _disableAutoEnterPip();
        }

        _publishPlaybackState();

        for (final element in _statusListeners) {
          element(playing ? .playing : .paused);
        }

        final seconds = player.state.position.inSeconds;
        if (seconds != 0) {
          makeHeartBeat(seconds, type: .status);
        }
        _updateIOSPip();
      }),

      ///completed
      stream.completed.listen((bool completed) {
        if (!isCurrent()) return;
        if (completed) {
          _cancelVideoRestore('completed');
          playerStatus.value = .completed;

          for (final element in _statusListeners) {
            element(.completed);
          }

          makeHeartBeat(-1, type: .completed);
        }
      }),

      /// position
      stream.position.listen((Duration position) {
        if (!isCurrent()) return;
        if (_pendingAudioFallback != null && position > Duration.zero) {
          _checkInitialAudio(sourceLease);
        }
        _maybeMarkPipTransitionReady(sourceLease);
        _markLiveActivity(player, position);
        final posInSeconds = position.inSeconds;

        unawaited(_updatePlaybackResume());
        if (posInSeconds != this.position.value) {
          if (posInSeconds == 0 && playerStatus.isPlaying) {}

          this.position.value = posInSeconds;

          makeHeartBeat(posInSeconds);
        }

        // Keep the system media session on the native, sub-second position
        // instead of waiting for a page rebuild or a whole-second tick.
        videoPlayerServiceHandler?.onPositionChange(
          position,
          speed: player.state.rate,
        );
        _updateIOSPip(position);

        for (final element in _positionListeners) {
          element(position);
        }
      }),
      stream.duration.listen((duration) {
        if (!isCurrent()) return;
        updateDuration(duration);
        _updateIOSPip();
      }),
      stream.buffer.listen((Duration buffer) {
        if (!isCurrent()) return;
        buffered.value = buffer.inSeconds;
      }),
      stream.buffering.listen((bool buffering) {
        if (!isCurrent()) return;
        _videoRestore?.record('buffering=$buffering');
        if (!buffering) {
          _maybeMarkPipTransitionReady(sourceLease);
        }
        isBuffering.value = buffering;
        _publishPlaybackState();
      }),
      stream.log.listen((PlayerLog log) {
        if (!sourceLease.isCurrent(_videoPlayerController)) return;
        if (log.level == 'error' ||
            log.level == 'fatal' ||
            log.level == 'warn') {
          PlayerDiagnostics.record(
            'native ${log.level} '
            '${PlPlayerSourceErrorPolicy.sanitize(log.prefix)} '
            '${PlPlayerSourceErrorPolicy.sanitize(log.text)}',
            native: true,
          );
        }
      }),
      stream.error.listen((String event) {
        if (!sourceLease.isCurrent(_videoPlayerController)) return;
        PlayerDiagnostics.record(
          'error ${PlPlayerSourceErrorPolicy.sanitize(event)} ${diagnosticSnapshot()}',
        );
        if (!isCurrent()) {
          onOpeningError?.call(event);
          return;
        }
        if (!isLive &&
            _parallelProxy == null &&
            _pendingAudioFallback == null &&
            _cdnFallbackMedia.isEmpty &&
            event.contains('No video or audio streams selected')) {
          unawaited(_failOpeningRetry(sourceLease));
          return;
        }
        _handleSourceError(
          event,
          sourceLease,
          sourceErrorContext,
          sourceDataSource,
        );
      }),
    ];
  }

  void _checkInitialAudio(PlPlayerSourceLease<Player> lease) {
    final player = lease.player;
    if (!player.state.playing || player.state.completed || isSeeking.value) {
      return;
    }
    switch (initialAudioState(player.getProperty)) {
      case InitialAudioState.ready:
        _pendingAudioFallback = null;
      case InitialAudioState.pending:
        return;
      case InitialAudioState.missing:
        PlayerDiagnostics.record('vod audio missing after first video output');
        _scheduleSourceFallback(lease);
    }
  }

  void _scheduleSourceFallback(PlPlayerSourceLease<Player> lease) {
    final pending = _pendingAudioFallback;
    if (pending != null) {
      _pendingAudioFallback = null;
      if (_parallelProxy?.hasFailed != true && _cdnFallbackMedia.isEmpty) {
        _cdnFallbackMedia.add(pending);
      }
    }
    _sourceCoordinator.scheduleRetry(
      lease,
      Duration.zero,
      (lease) => _refreshSourceForRetry(lease, fromOpening: false),
      onError: _reportSourceOperationError,
    );
  }

  bool _handleSourceError(
    String event,
    PlPlayerSourceLease<Player> sourceLease,
    PlPlayerSourceErrorContext sourceErrorContext,
    DataSource sourceDataSource, {
    PlPlayerSourceErrorAction? disposition,
    bool fromOpening = false,
  }) {
    final noStreams = event.contains('No video or audio streams selected');
    final audioFailed =
        _pendingAudioFallback != null &&
        (noStreams || event.startsWith('Can not open external file '));
    final cdnFailed =
        _cdnFallbackMedia.isNotEmpty &&
        (noStreams || PlPlayerSourceErrorPolicy.isSourceOpenRetryError(event));
    final restore = _videoRestore;
    if (!fromOpening &&
        cdnFailed &&
        _parallelProxy?.hasFailed != true &&
        restore != null &&
        restore.active &&
        event.startsWith('tcp: ffurl_read returned ')) {
      restore.deferReadRetry(() => _scheduleSourceFallback(sourceLease));
      return true;
    }
    if (!fromOpening &&
        (_parallelProxy?.hasFailed == true || audioFailed || cdnFailed)) {
      _scheduleSourceFallback(sourceLease);
      return true;
    }
    final resolvedDisposition =
        disposition ??
        PlPlayerSourceErrorPolicy.classify(
          event: event,
          context: sourceErrorContext,
          phase: PlPlayerSourceErrorPhase.active,
          silenceRecoverable: _shouldSilenceRecoverableError(event),
          hasPlaybackProgress: _hasPlaybackProgress,
        );
    final safeEvent = PlPlayerSourceErrorPolicy.sanitize(event);
    switch (resolvedDisposition) {
      case PlPlayerSourceErrorAction.ignore:
        return true;
      case PlPlayerSourceErrorAction.fatalOpen:
        Utils.reportError(safeEvent);
        return false;
      case PlPlayerSourceErrorAction.retryLive:
        _sourceCoordinator.scheduleRetry(
          sourceLease,
          const Duration(seconds: 3),
          (lease) async {
            await _refreshSourceForRetry(
              lease,
              fromOpening: fromOpening,
            );
          },
          onError: _reportSourceOperationError,
        );
        return true;
      case PlPlayerSourceErrorAction.retryVod:
        _sourceCoordinator.scheduleRetry(
          sourceLease,
          const Duration(seconds: 3),
          (lease) async {
            if (lease.isCurrent(
                  _videoPlayerController,
                  requireActive: true,
                ) &&
                PlPlayerSourceErrorPolicy.shouldRunVodRetry(
                  phase: fromOpening
                      ? PlPlayerSourceErrorPhase.opening
                      : PlPlayerSourceErrorPhase.active,
                  isBuffering: isBuffering.value,
                  bufferedSeconds: buffered.value,
                )) {
              final customHost = VideoUtils.customCDNUrl;
              SmartDialog.showToast(
                customHost == null
                    ? '视频链接打开失败，重试中'
                    : '视频链接打开失败，重试中\n当前自定义CDN节点：$customHost，持续失败可尝试更换或清除',
                displayTime: customHost == null
                    ? const Duration(milliseconds: 500)
                    : const Duration(milliseconds: 3000),
              );
              await _refreshSourceForRetry(
                lease,
                fromOpening: fromOpening,
              );
            }
          },
          onError: _reportSourceOperationError,
        );
        return true;
      case PlPlayerSourceErrorAction.codecFallback:
        if (Platform.isAndroid) {
          try {
            if (sourceDataSource.onCodecOpenError?.call(safeEvent) == true) {
              return false;
            }
          } catch (err, stackTrace) {
            if (kDebugMode) {
              debugPrint(stackTrace.toString());
              debugPrint(
                'Codec open error handler failed (${err.runtimeType})',
              );
            }
          }
        }
        SmartDialog.showToast(
          '无法加载解码器, $safeEvent，可能会切换至软解',
        );
        return true;
      case PlPlayerSourceErrorAction.report:
        Utils.reportError(safeEvent);
        return true;
    }
  }

  Future<void> _refreshSourceForRetry(
    PlPlayerSourceLease<Player> lease, {
    required bool fromOpening,
  }) async {
    _useCdnFallback = true;
    var refreshed = false;
    try {
      refreshed = await refreshPlayer(generation: lease.generation);
    } finally {
      if (fromOpening && !refreshed) {
        await _failOpeningRetry(lease);
      }
    }
  }

  Future<void> _failOpeningRetry(
    PlPlayerSourceLease<Player> lease,
  ) async {
    if (!lease.isCurrent(
      _videoPlayerController,
      requireActive: true,
    )) {
      return;
    }
    final player = lease.player;
    if (!identical(_videoPlayerController, player)) return;
    _videoPlayerController = null;
    _videoController = null;
    final failedGeneration = lease.generation + 1;
    _sourceCoordinator.invalidate();
    if (_sourceCoordinator.currentGeneration == failedGeneration &&
        _videoPlayerController == null) {
      dataStatus.value = DataStatus.error;
    }
    try {
      await player.dispose().timeout(_sourceCoordinator.timeouts.abort);
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint(stackTrace.toString());
        debugPrint(
          'PlPlayer opening retry cleanup failed (${error.runtimeType})',
        );
      }
    }
  }

  void _reportSourceOperationError(Object error, StackTrace stackTrace) {
    Utils.reportError(
      PlPlayerSourceErrorPolicy.sanitize(error.toString()),
      stackTrace,
    );
  }

  /// 移除事件监听
  void _cancelSubForSeek() {
    if (_subForSeek != null) {
      _sourceCoordinator.releaseSourceSubscription(
        _subForSeek,
        cancel: true,
      );
      _subForSeek = null;
    }
  }

  Future<void> seek(Duration position, {bool isSeek = false}) async {
    if (isSeek) {
      /// 拖动进度条调节时，不等待第一帧，防止抖动
      await _videoPlayerController?.stream.buffer.first;
    }
    danmakuController?.clear();
    try {
      await _videoPlayerController?.seek(position);
    } catch (e) {
      if (kDebugMode) debugPrint('seek failed: $e');
    }
  }

  /// 跳转至指定位置
  Future<void> seekTo(
    Duration position, {
    bool isSeek = true,
    bool userInitiated = true,
  }) async {
    if (_playerCount == 0) return;
    _cancelVideoRestore('seek');
    if (position < Duration.zero) position = Duration.zero;
    var resume = _playbackResume;
    if (userInitiated &&
        (_sourceCoordinator.processing || _nativePosition() == null)) {
      _seekRequestRevision++;
      (resume ??= PlaybackResume()).selectByUser(position);
      _playbackResume = resume;
      return;
    }
    if (userInitiated) {
      resume?.cancel();
    } else if (_sourceCoordinator.processing || resume?.hasUserTarget == true) {
      return;
    }

    await _seekPlayer(position, isSeek: isSeek);
  }

  Future<bool> _seekPlayer(
    Duration position, {
    required bool isSeek,
  }) async {
    final requestRevision = ++_seekRequestRevision;
    final generation = _activeSourceGeneration;
    final player = _videoPlayerController;
    if (_playerCount == 0 || generation == null || player == null) {
      return false;
    }
    final knownDuration = player.state.duration;
    if (knownDuration > Duration.zero && position > knownDuration) {
      position = knownDuration;
    }
    bool isCurrent() =>
        requestRevision == _seekRequestRevision &&
        _isPlayerOperationCurrent(
          generation,
          player,
          requireActive: true,
        );
    for (final listener in _seekListeners) {
      listener(position);
    }
    _cancelSubForSeek();
    StreamSubscription<String>? errorSubscription;
    String? nativeError;
    try {
      if (isSeek) {
        try {
          await player.stream.buffer.first.timeout(const Duration(seconds: 2));
        } on TimeoutException {
          // A paused player need not emit a new buffer tick. Native time-pos
          // already established readiness before this request was accepted.
        }
      }
      if (!isCurrent()) return false;
      danmakuController?.clear();
      // media-kit reports command failures through stream.error, including
      // commands whose Future otherwise completes successfully.
      errorSubscription = player.stream.error.listen((error) {
        nativeError = error;
      });
      await player.seek(position).timeout(const Duration(seconds: 5));
      await Future<void>.delayed(Duration.zero);
      if (!isCurrent() || nativeError != null) return false;
      _heartDuration = position.inSeconds;
      _updateIOSPip(position);
      return true;
    } catch (error) {
      if (kDebugMode) debugPrint('seek failed (${error.runtimeType})');
      return false;
    } finally {
      await errorSubscription?.cancel();
    }
  }

  Duration? _nativePosition() {
    final player = _videoPlayerController;
    if (player == null) return null;
    try {
      final seconds = double.tryParse(player.getProperty('time-pos').trim());
      if (seconds == null || !seconds.isFinite || seconds < 0) return null;
      return Duration(
        microseconds: (seconds * Duration.microsecondsPerSecond).round(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void>? _updatePlaybackResume() {
    final resume = _playbackResume;
    if (_sourceCoordinator.processing ||
        _playerCount == 0 ||
        dataStatus.value != DataStatus.loaded ||
        _activeSourceGeneration == null ||
        resume?.pendingTarget == null) {
      return null;
    }
    final position = _nativePosition();
    if (position == null) return null;
    final nativeDuration = _videoPlayerController?.state.duration;
    resume!.constrainToDuration(
      nativeDuration != null && nativeDuration > Duration.zero
          ? nativeDuration
          : Duration(milliseconds: durationInMilliseconds),
    );
    if (resume.takeUserSeek() case final target?) {
      final revision = resume.revision;
      return _seekPlayer(target, isSeek: false).then((success) {
        if (success ||
            !identical(_playbackResume, resume) ||
            resume.revision != revision) {
          return;
        }
        if (resume.retryUserSeek(revision)) {
          unawaited(_updatePlaybackResume());
        } else {
          SmartDialog.showToast('跳转失败，已保留观看记录，请重新跳转或刷新');
        }
      });
    }
    final userSelected = resume.hasUserTarget;
    if (resume.confirm(position)) {
      _heartDuration = position.inSeconds;
      if (!userSelected) SmartDialog.showToast('已跳转至上次观看位置');
    }
    return null;
  }

  /// 设置倍速
  Future<void> setPlaybackSpeed(double speed) => setManualPlaybackSpeed(speed);

  Future<void> _changePlaybackSpeed(double speed) async {
    if (!speed.isFinite || speed <= 0) return;
    final generation = _activeSourceGeneration;
    final player = _videoPlayerController;
    if (generation == null || player == null) {
      lastPlaybackSpeed = _playbackSpeed.value;
      if (!isLive) _playbackSpeed.value = speed;
      return;
    }
    await _sourceCoordinator.runActive(
      generation: generation,
      operation: (lease) => _setPlaybackSpeedForSource(speed, lease),
    );
  }

  Future<bool> _setPlaybackSpeedForSource(
    double speed,
    PlPlayerSourceLease<Player> sourceLease,
  ) async {
    final player = sourceLease.player;
    bool isCurrent() => sourceLease.isCurrent(
      _videoPlayerController,
      requireActive: true,
    );
    if (!isCurrent()) return false;
    if (speed == player.state.rate) return true;

    final previousSpeed = _playbackSpeed.value;
    await player.setRate(speed);
    if (!isCurrent()) return false;

    _publishPlaybackSpeed(speed: speed, previousSpeed: previousSpeed);
    return true;
  }

  void _publishPlaybackSpeed({
    required double speed,
    required double previousSpeed,
  }) {
    videoPlayerServiceHandler?.onSpeedChange(speed);
    lastPlaybackSpeed = previousSpeed;
    if (!isLive) {
      _playbackSpeed.value = speed;
    }
    if (danmakuController != null) {
      try {
        danmakuController!.updateOption(
          danmakuController!.option.copyWith(
            duration: DanmakuOptions.danmakuDuration / speed,
            staticDuration: DanmakuOptions.danmakuStaticDuration / speed,
          ),
        );
      } catch (_) {}
    }
  }

  // 还原默认速度
  double playSpeedDefault = Pref.playSpeedDefault;
  Future<void> setDefaultSpeed() async {
    await setPlaybackSpeed(playSpeedDefault);
  }

  bool _showControlsOnNextPlay = false;

  void markManualEpisodeChange() {
    if (Pref.showControlsOnManualEpisodeChange) {
      _showControlsOnNextPlay = true;
    }
  }

  bool _consumeShowControlsOnNextPlay() {
    final showControls = _showControlsOnNextPlay;
    _showControlsOnNextPlay = false;
    return showControls;
  }

  /// 播放视频
  Future<void> play({
    bool repeat = false,
    bool hideControls = true,
    bool userInitiated = false,
  }) async {
    final generation = _activeSourceGeneration;
    final player = _videoPlayerController;
    if (_playerCount == 0 || generation == null || player == null) return;
    bool isCurrent() => _isPlayerOperationCurrent(
      generation,
      player,
      requireActive: true,
    );
    // 播放时自动隐藏控制条
    final showControlsOnNextPlay = _consumeShowControlsOnNextPlay();
    // repeat为true，将从头播放
    if (repeat) {
      await seekTo(
        Duration.zero,
        isSeek: false,
        userInitiated: userInitiated,
      );
      if (!isCurrent()) return;
    }

    if (isLive) {
      _livePlaybackRequested = true;
      _livePausedForInterruption = false;
      _livePausedForLifecycle = false;
      // Acquire audio focus before starting the native live player. On
      // Android this avoids opening a race where mpv reports playing before
      // audio output is allowed to resume in the background.
      try {
        await audioSessionHandler?.setActive(true);
      } catch (_) {}
    }
    if (!isCurrent()) return;
    if (isLive &&
        (!_livePlaybackRequested ||
            _livePausedForInterruption ||
            _livePausedForLifecycle)) {
      return;
    }
    await player.play();
    if (!isCurrent()) return;

    if (!isLive) {
      unawaited(audioSessionHandler?.setActive(true));
    }
    controls = !hideControls || showControlsOnNextPlay;
    if (!isLive || player.state.playing) {
      playerStatus.value = PlayerStatus.playing;
    }
    // screenManager.setOverlays(false);
  }

  /// 暂停播放
  Future<void> pause({bool notify = true, bool isInterrupt = false}) async {
    _cancelVideoRestore('pause');
    if (isInterrupt) await releaseSpeedLock();
    if (isLive) _cancelLiveMediaRecovery();
    final player = _videoPlayerController;
    if (player == null) return;
    final lease = _sourceCoordinator.currentLease(player);
    if (lease == null) return;

    // Set intent flags before awaiting the native pause. media_kit emits its
    // `playing=false` event asynchronously and must not be mistaken for an
    // unexpected live stall while an interruption or user pause is pending.
    if (isLive) {
      if (isInterrupt) {
        _livePausedForInterruption = true;
      } else {
        _livePlaybackRequested = false;
        _livePausedForInterruption = false;
        _livePausedForLifecycle = false;
        _stopLiveStallMonitor();
      }
    }
    if (!isInterrupt) {
      // Cancel an outstanding focus-resume request before awaiting native
      // pause, so an interruption end event cannot restart a user pause.
      audioSessionHandler?.cancelInterruptedPlayback();
    }

    await player.pause();
    unawaited(WakelockPlus.disable());
    if (!lease.isCurrent(_videoPlayerController)) return;
    playerStatus.value = PlayerStatus.paused;

    // 主动暂停时让出音频焦点
    if (!isInterrupt) {
      audioSessionHandler?.setActive(false);
    }
  }

  bool tripling = false;

  /// 隐藏控制条
  void hideTaskControls() {
    _sourceCoordinator.releaseSourceTimer(_timer, cancel: true);
    late final Timer timer;
    timer = Timer(showControlDuration, () {
      if (!isSeeking.value && !tripling && hoverDx == null) {
        controls = false;
      }
      _sourceCoordinator.releaseSourceTimer(timer);
      if (identical(_timer, timer)) {
        _timer = null;
      }
    });
    _timer = _sourceCoordinator.trackSourceTimer(timer);
  }

  void onSeekStart(int seekFrom) {
    _cancelVideoRestore('seek');
    clearHoverPreview();
    seekPosition.value = seekFrom;
    isSeeking.value = true;
  }

  void onSeekEnd() {
    clearHoverPreview();
    _previewSeconds = null;
    if (seekToPos != null) {
      feedBack();
    }
    if (showSeekPreview) {
      showPreview.value = false;
    }
    hasToasted = false;
    isSeeking.value = false;
    seekPosition.value = position.value;
    hideTaskControls();
  }

  final RxBool volumeIndicator = false.obs;
  Timer? _volumeTimer;
  Timer? get volumeTimer => _volumeTimer;
  set volumeTimer(Timer? value) {
    _sourceCoordinator.releaseSourceTimer(_volumeTimer);
    _volumeTimer = value;
    if (value != null) {
      _sourceCoordinator.trackSourceTimer(value);
    }
  }

  bool volumeInterceptEventStream = false;

  double get maxVolume => PlatformUtils.isDesktop
      ? Pref.maxVolume
      : (Pref.enableAppVolume && Pref.enableVolumeBoost ? 2.0 : 1.0);

  // 音量增强二次确认：是否已解锁突破 100%（松手后重置）
  bool volumeBoostUnlocked = false;
  bool get isVolumeBoostUnlocked => volumeBoostUnlocked || volume.value > 1;

  // 手势滑动时的音量上限：未解锁时最大 1.0，解锁后最大 2.0
  double get gestureVolumeMax {
    if (Pref.enableAppVolume && Pref.enableVolumeBoost) {
      return isVolumeBoostUnlocked ? 2.0 : 1.0;
    }
    return maxVolume;
  }

  // 松手时重置解锁状态
  void onVolumeGestureEnd() {
    if (Pref.enableAppVolume && Pref.enableVolumeBoost) {
      volumeBoostUnlocked = false;
    }
  }

  Future<void> setVolume(double volume, {bool showIndicator = true}) async {
    if (this.volume.value != volume) {
      this.volume.value = volume;
      try {
        if (PlatformUtils.isDesktop) {
          await setVolumeCapped(_videoPlayerController, volume);
        } else {
          // 移动平台：根据设置选择音量控制方式
          if (Pref.enableAppVolume) {
            // 应用内音量模式：使用 media_kit 控制应用内音量
            await setVolumeCapped(_videoPlayerController, volume);
          } else {
            // 默认模式：控制系统音量
            FlutterVolumeController.updateShowSystemUI(false);
            await FlutterVolumeController.setVolume(volume);
          }
        }
      } catch (err) {
        if (kDebugMode) debugPrint(err.toString());
      }
    }
    if (showIndicator) {
      volumeIndicator.value = true;
    }
    volumeInterceptEventStream = true;
    volumeTimer?.cancel();
    volumeTimer = Timer(const Duration(milliseconds: 200), () {
      volumeIndicator.value = false;
      volumeInterceptEventStream = false;
      if (PlatformUtils.isDesktop) {
        setting.put(SettingBoxKey.desktopVolume, volume.toPrecision(3));
      } else if (Pref.enableAppVolume) {
        // 移动平台应用内音量模式：保存音量到持久化存储
        // duck 期间不保存，避免保存临时的减半音量
        if (!_isDucked) {
          Pref.appVolume = volume;
        }
      }
    });
  }

  /// 处理应用内音量设置变更
  Future<void> onAppVolumeSettingChanged() async {
    if (!PlatformUtils.isMobile) return;

    // 如果播放器未初始化，直接返回（设置已保存，下次播放器初始化时生效）
    if (_videoPlayerController == null) return;

    if (Pref.enableAppVolume) {
      // 切换到应用内音量模式
      // 获取当前系统音量
      final currentSystemVolume =
          (await FlutterVolumeController.getVolume()) ?? 1.0;
      systemVolume.value = currentSystemVolume;

      final appVolume = (Pref.playerVolume / 100)
          .clamp(0.0, maxVolume)
          .toDouble();
      volume.value = appVolume;
      Pref.appVolume = appVolume;
      volumeBoostUnlocked = false;

      // 关闭上游固定增益，避免和应用内音量叠加
      await setVolumeCapped(_videoPlayerController, appVolume);

      // 显示提示
      SmartDialog.showToast('已切换到应用内音量模式');
    } else {
      // 切换到同步系统音量模式
      // 恢复上游播放器音量设置，并按增益折算系统音量
      final currentSystemVolume =
          (await FlutterVolumeController.getVolume()) ?? 1.0;
      final playerGain = max(Pref.playerVolume / 100, 0.01);
      final newSystemVolume = (currentSystemVolume * volume.value / playerGain)
          .clamp(0.0, 1.0)
          .toDouble();

      await FlutterVolumeController.updateShowSystemUI(false);
      await FlutterVolumeController.setVolume(newSystemVolume);
      await setVolumeCapped(_videoPlayerController, Pref.playerVolume / 100);
      volumeBoostUnlocked = false;

      // 更新状态
      systemVolume.value = newSystemVolume;
      volume.value = newSystemVolume;

      SmartDialog.showToast('已切换到同步系统音量模式');
    }
  }

  /// duck 事件处理（由 audio_session.dart 调用）
  Future<void> handleDuck(bool begin) async {
    if (!PlatformUtils.isMobile) return;

    if (Pref.enableAppVolume) {
      // 应用内音量模式：使用临时音量，不影响持久化值
      if (begin) {
        _isDucked = true;
        _preDuckVolume = volume.value;
        volume.value = volume.value * 0.5;
        setVolumeCapped(_videoPlayerController, volume.value);
      } else {
        _isDucked = false;
        volume.value = _preDuckVolume;
        setVolumeCapped(_videoPlayerController, volume.value);
      }
    }
    // 同步模式：使用原有逻辑，直接调用 setVolume 即可
  }

  /// Toggle Change the videofit accordingly
  void toggleVideoFit(VideoFitType value) {
    _prefFit = videoFit.value = value;
    video.put(VideoBoxKey.cacheVideoFit, value.index);
  }

  /// 读取fit
  var _prefFit = VideoFitType.values[Pref.cacheVideoFit];
  void _initVideoFit() {
    if (_prefFit == .fill && _isVertical) {
      videoFit.value = .contain;
    } else {
      videoFit.value = _prefFit;
    }
  }

  /// 设置后台播放
  void setBackgroundPlay(bool val) {
    videoPlayerServiceHandler?.enableBackgroundPlay = val;
    if (!val) {
      videoPlayerServiceHandler?.forceClear(reason: 'service_disabled');
    }
    if (!tempPlayerConf) {
      setting.put(SettingBoxKey.enableBackgroundPlay, val);
    }
  }

  void syncBackgroundMediaSession() {
    final handler = videoPlayerServiceHandler;
    if (handler == null || !handler.enableBackgroundPlay) {
      return;
    }
    _syncLiveMediaSession();
    final nativePosition = videoPlayerController?.state.position;
    final positionSnapshot =
        nativePosition != null &&
            (nativePosition > Duration.zero || position.value == 0)
        ? nativePosition
        : Duration(seconds: position.value);
    _publishPlaybackState();
    handler.onPositionChange(
      positionSnapshot,
      speed: videoPlayerController?.state.rate,
    );
  }

  void _publishPlaybackState({bool allowLiveRecovery = true}) {
    final handler = videoPlayerServiceHandler;
    if (handler == null) return;
    final status = playerStatus.value;
    final owner = _liveMediaSessionOwner;
    final recovering =
        Platform.isAndroid &&
        allowLiveRecovery &&
        isLive &&
        continuePlayInBackground.value &&
        !status.isPlaying &&
        !status.isCompleted &&
        !_livePausedForLifecycle &&
        !_livePausedForInterruption &&
        (_liveRecoveryAttempt != null ||
            (_livePlaybackRequested &&
                owner != null &&
                isSourceOwnerActive(owner)));
    handler.onStatusChange(
      status,
      isBuffering.value || recovering,
      isLive,
      keepForegroundDuringRecovery: recovering,
      livePlaybackContext: isLive && Platform.isAndroid
          ? {
              'hasPlaybackIntent': hasPlaybackIntent,
              'isRecovering': recovering || _liveRecoveryAttempt != null,
              'isBackground': switch (WidgetsBinding.instance.lifecycleState) {
                AppLifecycleState.hidden ||
                AppLifecycleState.paused ||
                AppLifecycleState.detached => true,
                _ => false,
              },
              'onlyAudio': _liveSourceOnlyAudio ?? onlyPlayAudio.value,
              'continueInBackground': continuePlayInBackground.value,
              'shutdownTimerActive': shutdownTimerService.isActive,
            }
          : null,
    );
  }

  set controls(bool visible) {
    if (!visible) clearHoverPreview();
    showControls.value = visible;
    _sourceCoordinator.releaseSourceTimer(_timer, cancel: true);
    _timer = null;
    if (visible) {
      hideTaskControls();
    }
  }

  Timer? _longPressTimer;
  Timer? get longPressTimer => _longPressTimer;
  set longPressTimer(Timer? value) {
    _sourceCoordinator.releaseSourceTimer(_longPressTimer);
    _longPressTimer = value;
    if (value != null) {
      _sourceCoordinator.trackSourceTimer(value);
    }
  }

  void cancelLongPressTimer() {
    longPressTimer?.cancel();
    longPressTimer = null;
  }

  /// 设置长按倍速状态 live模式下禁用
  Future<void> setLongPressStatus(bool val, {bool isCancel = false}) async {
    if (longPressStatus.value == val) return;
    if (val && (isLive || controlsLock.value || !playerStatus.isPlaying)) {
      return;
    }
    _cancelSpeedLockHintTimer();
    final target = val
        ? _speedLock.begin(
            currentSpeed: playbackSpeed,
            acceleratedSpeed: enableAutoLongPressSpeed
                ? playbackSpeed * 2
                : longPressSpeed,
            enabled: Pref.enableLongPressSpeedLock,
            lock: Pref.speedLockSwipe,
            unlock: Pref.speedUnlockSwipe,
          )
        : _speedLock.end(
            cancelled: isCancel || controlsLock.value || isLive,
            enabled: Pref.enableLongPressSpeedLock,
          );
    _publishSpeedLockState();
    if (val) HapticFeedback.lightImpact();
    if (target != null) await _changePlaybackSpeed(target);
    if (!val &&
        (speedLockHint.value == SpeedLockHint.lockedConfirm ||
            speedLockHint.value == SpeedLockHint.unlockedConfirm)) {
      HapticFeedback.mediumImpact();
      final hint = speedLockHint.value;
      _speedLockHintTimer = Timer(const Duration(seconds: 2), () {
        if (speedLockHint.value == hint) {
          speedLockHint.value = SpeedLockHint.none;
        }
      });
    }
  }

  void _publishSpeedLockState() {
    longPressStatus.value = _speedLock.holding;
    speedLockHint.value = _speedLock.hint;
  }

  void onLongPressMove(double dy, double playerHeight) {
    final wasArmed = _speedLock.armed;
    _speedLock.move(dy, playerHeight, enabled: Pref.enableLongPressSpeedLock);
    _publishSpeedLockState();
    if (wasArmed != _speedLock.armed) HapticFeedback.lightImpact();
  }

  Future<void> setManualPlaybackSpeed(double speed) async {
    if (!speed.isFinite || speed <= 0) return;
    await releaseSpeedLock(restoreSpeed: false);
    await _changePlaybackSpeed(speed);
  }

  Future<void> releaseSpeedLock({bool restoreSpeed = true}) async {
    final target = _speedLock.release(restoreSpeed: restoreSpeed);
    _cancelSpeedLockHintTimer();
    _publishSpeedLockState();
    cancelLongPressTimer();
    if (target != null) await _changePlaybackSpeed(target);
  }

  void _cancelSpeedLockHintTimer() {
    _speedLockHintTimer?.cancel();
    _speedLockHintTimer = null;
  }

  /// Stop the temporary long-press speed before opening another source.
  ///
  /// This must run before the PiP handoff snapshot and before the source
  /// coordinator advances its generation. Restoring through the active lease
  /// keeps a superseded source from receiving the old speed asynchronously.
  Future<void> _releaseLongPressForSourceSwitch() async {
    try {
      await releaseSpeedLock();
    } catch (_) {
      // A source handoff must continue even when the old player is closing.
    }
  }

  bool get isCompleted {
    // The overlay can rebuild before the native player exists or after disposal.
    final player = _videoPlayerController;
    if (player == null || player.disposed) return false;
    return player.state.completed ||
        (durationInMilliseconds > 0 &&
            durationInMilliseconds - player.state.position.inMilliseconds <=
                50);
  }

  void toggleDanmaku({bool showToast = false}) {
    final newVal = !enableShowDanmakuAdaptive.value;
    enableShowDanmakuAdaptive.value = newVal;
    if (!tempPlayerConf) {
      setting.put(
        isLive
            ? SettingBoxKey.enableShowLiveDanmaku
            : SettingBoxKey.enableShowDanmaku,
        newVal,
      );
    }
    if (showToast) {
      SmartDialog.showToast(newVal ? '已开启弹幕' : '已关闭弹幕');
    }
  }

  // 双击播放、暂停
  Future<void> onDoubleTapCenter() async {
    final player = _videoPlayerController;
    if (player == null || player.disposed) return;
    if (!isLive && isCompleted) {
      await play(repeat: true, userInitiated: true);
    } else if (player.state.playing) {
      await pause();
    } else {
      await play();
    }
  }

  final RxBool mountSeekBackwardButton = false.obs;
  final RxBool mountSeekForwardButton = false.obs;

  void onDoubleTapSeekBackward() {
    mountSeekBackwardButton.value = true;
  }

  void onDoubleTapSeekForward() {
    mountSeekForwardButton.value = true;
  }

  void onForward(Duration duration) {
    onForwardBackward(videoPlayerController!.state.position + duration);
  }

  void onBackward(Duration duration) {
    onForwardBackward(videoPlayerController!.state.position - duration);
  }

  void multiBackwardStart([_]) {
    if (!isSeeking.value) {
      seekPosition.value = position.value;
      isSeeking.value = true;
    }
    seekPosition.value = max(0, seekPosition.value - fastForBackwardInSeconds);
  }

  void multiBackwardEnd() {
    if (isSeeking.value) {
      final target = seekPosition.value;
      isSeeking.value = false;
      onForwardBackward(Duration(seconds: target));
    } else {
      onBackward(fastForBackwardDuration);
    }
  }

  void onForwardBackward(Duration duration) {
    seekTo(
      duration.clamp(Duration.zero, videoPlayerController!.state.duration),
      isSeek: false,
    ).whenComplete(play);
  }

  void doubleTapFuc(DoubleTapType type) {
    if (!enableQuickDouble) {
      onDoubleTapCenter();
      return;
    }
    switch (type) {
      case DoubleTapType.left:
        // 双击左边区域 👈
        onDoubleTapSeekBackward();
        break;
      case DoubleTapType.center:
        onDoubleTapCenter();
        break;
      case DoubleTapType.right:
        // 双击右边区域 👈
        onDoubleTapSeekForward();
        break;
    }
  }

  /// 关闭控制栏
  void onLockControl(bool val) {
    feedBack();
    controlsLock.value = val;
    if (!val && showControls.value) {
      showControls.refresh();
    }
    controls = !val;
  }

  void _setFullScreen(bool val) {
    isFullScreen.value = val;
    updateSubtitleStyle();
    onFullScreenChanged?.call(val);
  }

  double screenRatio = 0.0;
  bool isManualFS = true;
  late final FullScreenMode mode = Pref.fullScreenMode;
  late final horizontalScreen = Pref.horizontalScreen;
  late final removeSafeArea = Pref.removeSafeArea;

  Future<void>? changeOrientation({
    required bool isVertical,
    DeviceOrientation? orientation,
  }) {
    if (orientation == null && (mode == .none || mode == .gravity)) {
      return null;
    }
    if (orientation == null &&
        (mode == .vertical ||
            (mode == .auto && isVertical) ||
            (mode == .ratio && (isVertical || screenRatio < kScreenRatio)))) {
      return portraitUpMode();
    } else {
      // https://github.com/flutter/flutter/issues/73651
      // https://github.com/flutter/flutter/issues/183708
      if (Platform.isAndroid) {
        if ((orientation ?? _orientation) == .landscapeRight) {
          return landscapeRightMode();
        } else {
          return landscapeLeftMode();
        }
      } else {
        if (orientation == .landscapeLeft) {
          return landscapeLeftMode();
        } else {
          return landscapeRightMode();
        }
      }
    }
  }

  // 全屏
  bool _fsProcessing = false;
  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async {
    if (isDesktopPip) return;
    if (isFullScreen.value == status) return;

    if (_fsProcessing) return;
    _fsProcessing = true;
    final skipExitRotation =
        !status &&
        PlatformUtils.isMobile &&
        orientation == null &&
        mode == .none;
    if (status) {
      isEnteringFullScreen.value = true;
      _fullScreenExitRequiresPortrait = false;
    } else {
      _fullScreenExitRequiresPortrait =
          PlatformUtils.isMobile && !skipExitRotation && !horizontalScreen;
      isExitingFullScreen.value = true;
    }
    this.isManualFS = isManualFS;
    try {
      if (status) {
        if (PlatformUtils.isMobile) {
          try {
            await hideSystemBar();
          } on PlatformException {
            // A rejected immersive-mode request must not prevent rotation.
            PlayerDiagnostics.record('fullscreen system bar change rejected');
          }
          await changeOrientation(
            isVertical: isVertical,
            orientation: orientation,
          );
        } else {
          enterDesktopFullScreen(inAppFullScreen: inAppFullScreen);
        }
      } else {
        if (PlatformUtils.isMobile) {
          final pendingPlatformChanges = <Future<void>>[];
          if (!removeSafeArea) {
            final systemBarChange = showSystemBar();
            if (systemBarChange != null) {
              pendingPlatformChanges.add(systemBarChange);
            }
          }
          if (!skipExitRotation) {
            final rotationChange = resetScreenRotation();
            if (rotationChange != null) {
              pendingPlatformChanges.add(rotationChange);
            }
          }
          if (pendingPlatformChanges.isNotEmpty) {
            await Future.wait(pendingPlatformChanges);
          }
          if (skipExitRotation) return;
        } else {
          exitDesktopFullScreen();
        }
      }
    } finally {
      _setFullScreen(status);
      if (status) {
        isEnteringFullScreen.value = false;
      } else {
        isExitingFullScreen.value = false;
      }
      _fsProcessing = false;
    }
  }

  void addPositionListener(ValueChanged<Duration> listener) {
    if (_playerCount == 0) return;
    _positionListeners.add(listener);
  }

  void removePositionListener(ValueChanged<Duration> listener) =>
      _positionListeners.remove(listener);

  void addSeekListener(ValueChanged<Duration> listener) {
    if (_playerCount == 0) return;
    _seekListeners.add(listener);
  }

  void removeSeekListener(ValueChanged<Duration> listener) =>
      _seekListeners.remove(listener);

  void addStatusLister(ValueChanged<PlayerStatus> listener) {
    if (_playerCount == 0) return;
    _statusListeners.add(listener);
  }

  void removeStatusLister(ValueChanged<PlayerStatus> listener) =>
      _statusListeners.remove(listener);

  // 记录播放记录
  Future<void>? makeHeartBeat(
    int progress, {
    HeartBeatType type = .playing,
    bool isManual = false,
    PlaybackResume? playbackResume,
    dynamic aid,
    dynamic bvid,
    dynamic cid,
    dynamic epid,
    dynamic seasonId,
    dynamic pgcType,
    VideoType? videoType,
  }) {
    final resume = bvid != null || cid != null
        ? playbackResume
        : _playbackResume;
    if (resume?.pendingTarget != null) return null;
    if (!isManual && dataStatus.value != DataStatus.loaded) {
      return null;
    }
    if (isLive ||
        !enableHeart ||
        progress == 0 ||
        (playerStatus.isPaused && !isManual)) {
      return null;
    }

    Future<void> send() {
      return VideoHttp.heartBeat(
        aid: aid ?? _aid,
        bvid: bvid ?? _bvid,
        cid: cid ?? this.cid,
        progress: progress,
        epid: epid ?? _epid,
        seasonId: seasonId ?? _seasonId,
        subType: pgcType ?? _pgcType,
        videoType: videoType ?? _videoType,
      );
    }

    switch (type) {
      case .playing:
        if (progress - _heartDuration >= 5) {
          _heartDuration = progress;
          return send();
        }
      case .status:
        if (progress - _heartDuration >= 2) {
          _heartDuration = progress;
          return send();
        }
      case .completed:
        if (playerStatus.isCompleted &&
            (durationInMilliseconds - positionInMilliseconds) <= 1000) {
          progress = -1;
        }
        return send();
    }
    return null;
  }

  void setPlayRepeat(PlayRepeat type) {
    playRepeat = type;
    if (!tempPlayerConf) video.put(VideoBoxKey.playRepeat, type.index);
  }

  void putSubtitleSettings() {
    setting.putAllNE({
      SettingBoxKey.subtitleFontScale: subtitleFontScale,
      SettingBoxKey.subtitleFontScaleFS: subtitleFontScaleFS,
      SettingBoxKey.subtitlePaddingH: subtitlePaddingH,
      SettingBoxKey.subtitlePaddingB: subtitlePaddingB,
      SettingBoxKey.subtitleBgOpacity: subtitleBgOpacity,
      SettingBoxKey.subtitleStrokeWidth: subtitleStrokeWidth,
      SettingBoxKey.subtitleFontWeight: subtitleFontWeight,
      SettingBoxKey.subtitleSecondaryFontScale: subtitleSecondaryFontScale,
      SettingBoxKey.subtitleSecondaryFontScaleFS: subtitleSecondaryFontScaleFS,
      SettingBoxKey.subtitleSecondaryBgOpacity: subtitleSecondaryBgOpacity,
      SettingBoxKey.subtitleSecondaryStrokeWidth: subtitleSecondaryStrokeWidth,
      SettingBoxKey.subtitleSecondaryFontWeight: subtitleSecondaryFontWeight,
      SettingBoxKey.subtitleSecondarySpacing: subtitleSecondarySpacing,
    });
  }

  bool _isCloseAll = false;
  bool get isCloseAll => _isCloseAll;

  Future<void>? resetScreenRotation() {
    if (horizontalScreen) {
      return fullMode();
    } else {
      return portraitUpMode();
    }
  }

  void onCloseAll() {
    _isCloseAll = true;
    if (PlatformUtils.isDesktop) {
      exitDesktopFullScreen();
    }
    dispose();
    Get.until((route) => route.isFirst);
  }

  void dispose() {
    // 每次减1，最后销毁
    resetScreenRotation();
    cancelLongPressTimer();
    unawaited(releaseSpeedLock());
    _cancelSubForSeek();
    if (!_isCloseAll && _playerCount > 1) {
      _playerCount -= 1;
      _heartDuration = 0;
      return;
    }

    _playerCount = 0;
    _audioLifecycle?.dispose();
    _cancelVideoRestore('disposed');
    _disabledVideo = null;
    _backgroundAudio?.leave();
    unawaited(_toolbarSettingsSubscription?.cancel());
    _toolbarSettingsSubscription = null;
    _pipCaptureRequest++;
    _pipReadyRequest++;
    _disposePipTransitionImage(_pipTransitionFrame);
    for (final image in _pipTransitionFrames.values) {
      if (!identical(image, _pipTransitionFrame)) {
        _disposePipTransitionImage(image);
      }
    }
    _pipTransitionFrames.clear();
    _pipTransitionFrameReferences.clear();
    _pipTransitionFrame = null;
    _pendingPipTransitionToken = null;
    _pipTransitionTargetGeneration = null;
    _cancelLiveMediaRecovery();
    _livePlaybackRequested = false;
    _livePausedForInterruption = false;
    _livePausedForLifecycle = false;
    _sourceCoordinator.dispose();
    _stopLiveStallMonitor();
    if (removeSafeArea) {
      showSystemBar();
    }
    danmakuController = null;
    _stopOrientationListener();
    _disableAutoEnterPip();
    setPlayCallBack(null);
    dmState.clear();
    if (showSeekPreview) {
      _clearPreview();
    }
    if (Platform.isAndroid) {
      AndroidHelper$ToDart.onUserLeaveHint = null;
    } else if (Platform.isIOS) {
      IOSPipHelper.dispose();
    }
    persistVideoPictureSettings();
    // _position.close();
    // _playerEventSubs?.cancel();
    // _sliderPosition.close();
    // _sliderTempPosition.close();
    // _isSliderMoving.close();
    // _duration.close();
    // _buffered.close();
    // _showControls.close();
    // _controlsLock.close();

    // playerStatus.close();
    // dataStatus.close();

    if (PlatformUtils.isDesktop && isAlwaysOnTop.value) {
      WindowController.instance.window?.isAlwaysOnTop = false;
    }

    _positionListeners.clear();
    _seekListeners.clear();
    _statusListeners.clear();
    if (playerStatus.isPlaying) {
      WakelockPlus.disable();
    }
    if (kDebugMode) {
      debugPrint('dispose player');
    }
    final player = _videoPlayerController;
    _videoPlayerController = null;
    _videoController = null;
    if (player != null) {
      unawaited(
        Future<void>.sync(player.dispose).then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            if (kDebugMode) {
              debugPrint(stackTrace.toString());
              debugPrint(
                'PlPlayer final dispose failed (${error.runtimeType})',
              );
            }
          },
        ),
      );
    }
    _activeVideoContextKey = null;
    _liveSourceRefreshOwner = null;
    _liveSourceRefreshCallback = null;
    _instance = null;
    videoPlayerServiceHandler?.clear();
  }

  static void updatePlayCount() {
    if (_instance == null) return;
    if (_instance!._playerCount <= 1) {
      _instance!.dispose();
    } else {
      _instance!._playerCount -= 1;
    }
  }

  void setContinuePlayInBackground({VoidCallback? onEnable}) {
    final enable = !continuePlayInBackground.value;
    continuePlayInBackground.value = enable;
    if (!enable) {
      _backgroundAudio?.leave();
    }
    if (!tempPlayerConf) {
      setting.put(SettingBoxKey.continuePlayInBackground, enable);
    }
    if (enable) {
      setBackgroundPlay(true);
      onEnable?.call();
      syncBackgroundMediaSession();
      unawaited(audioSessionHandler?.setActive(hasPlaybackIntent));
    } else {
      _cancelLiveMediaRecovery();
      videoPlayerServiceHandler?.forceClear(reason: 'background_disabled');
      unawaited(audioSessionHandler?.setActive(hasPlaybackIntent));
    }
  }

  Future<void>? applyOnlyPlayAudioTrack() {
    _cancelVideoRestore('manual track');
    _disabledVideo = null;
    final player = videoPlayerController;
    if (player == null) return null;
    final hasSelectableVideoTrack = player.state.tracks.video.any(
      (track) => track.id != 'auto' && track.id != 'no',
    );
    if (isLive && onlyPlayAudio.value && !hasSelectableVideoTrack) {
      // Some live audio-only URLs expose no video track at all. Avoid issuing
      // a synthetic `video=no` command against such sources; it can race the
      // Android demuxer and leave the audio output in a stopped state.
      return null;
    }
    return player.setVideoTrack(
      onlyPlayAudio.value ? VideoTrack.no() : VideoTrack.auto(),
    );
  }

  late final Map<String, ui.Image?> previewCache = {};
  final PreviewRequestEpoch _previewRequestEpoch = PreviewRequestEpoch();
  LoadingState<VideoShotData>? videoShot;
  final Rxn<Offset> _hoverPosition = Rxn<Offset>();
  double? get hoverDx => _hoverPosition.value?.dx;
  double? get hoverDy => _hoverPosition.value?.dy;
  int? _previewSeconds;
  late final RxBool showPreview = false.obs;
  late final showSeekPreview = Pref.showSeekPreview;
  late final previewIndex = RxnInt();

  PreviewRequestToken capturePreviewRequest(String url) =>
      _previewRequestEpoch.capture(url);

  bool isPreviewRequestCurrent(PreviewRequestToken token) =>
      _previewRequestEpoch.isCurrent(token);

  void updateHoverPreview(Offset offset, int seconds) {
    if (!offset.dx.isFinite || !offset.dy.isFinite || isSeeking.value) return;
    final boundedSeconds = seconds.clamp(0, max(0, duration.value)).toInt();
    if (_hoverPosition.value == offset && _previewSeconds == boundedSeconds) {
      return;
    }
    _hoverPosition.value = offset;
    seekPosition.value = boundedSeconds;
    updatePreviewIndex(boundedSeconds);
  }

  /// PointerExit is not guaranteed when the progress bar is hidden or removed.
  void clearHoverPreview({bool restartControls = false}) {
    if (_hoverPosition.value == null) return;
    _hoverPosition.value = null;
    if (!isSeeking.value) {
      _previewSeconds = null;
      showPreview.value = false;
    }
    if (restartControls && showControls.value) hideTaskControls();
  }

  void updatePreviewIndex(int seconds) {
    _previewSeconds = seconds;
    if (videoShot == null) {
      videoShot = LoadingState.loading();
      unawaited(getVideoShot());
      return;
    }
    if (videoShot case Success(:final response)) {
      if (response.image.isEmpty ||
          response.index.isEmpty ||
          response.imgXLen <= 0 ||
          response.imgYLen <= 0) {
        showPreview.value = false;
        return;
      }
      // The sprite index is stable while moving within the same second. The
      // reactive hover position moves the card without rebuilding its index.
      if (showPreview.value && _lastPreviewSecond == seconds) return;
      _lastPreviewSecond = seconds;
      final index = max(
        0,
        response.index.where((item) => item <= seconds).length - 2,
      );
      previewIndex.value = min(
        index,
        response.image.length * response.totalPerImage - 1,
      );
      showPreview.value = true;
    }
  }

  int? _lastPreviewSecond;

  void _clearPreview() {
    _previewRequestEpoch.invalidate();
    _hoverPosition.value = null;
    _previewSeconds = null;
    _lastPreviewSecond = null;
    showPreview.value = false;
    previewIndex.value = null;
    videoShot = null;
    for (final i in previewCache.values) {
      i?.dispose();
    }
    previewCache.clear();
  }

  Future<void> getVideoShot() async {
    final generation = _activeSourceGeneration;
    final sourceBvid = _bvid;
    final sourceCid = cid;
    if (generation == null || sourceBvid == null || sourceCid == null) {
      videoShot = null;
      return;
    }

    final result = await VideoHttp.videoshot(
      bvid: sourceBvid,
      cid: sourceCid,
    );
    if (_sourceCoordinator.isActive(generation) &&
        _bvid == sourceBvid &&
        cid == sourceCid) {
      videoShot = result;
      final seconds = _previewSeconds;
      if (seconds != null && (hoverDx != null || isSeeking.value)) {
        updatePreviewIndex(seconds);
      }
    }
  }

  BuildContext? _screenshotDialogContext;
  int? _screenshotDialogGeneration;

  void _dismissSourceScopedScreenshot() {
    final context = _screenshotDialogContext;
    _screenshotDialogContext = null;
    _screenshotDialogGeneration = null;
    if (context != null && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> takeScreenshot() async {
    final generation = _activeSourceGeneration;
    final player = videoPlayerController;
    final sourceCid = cid;
    if (generation == null || player == null) {
      SmartDialog.showToast('截图失败');
      return;
    }
    _dismissSourceScopedScreenshot();
    SmartDialog.showToast('截图中');
    final image = await player.screenshot();
    if (!_sourceCoordinator.isActive(generation) ||
        !identical(videoPlayerController, player)) {
      image?.dispose();
      return;
    }
    if (image != null) {
      SmartDialog.showToast('点击弹窗或按 Enter 保存截图');
      final rootContext = Get.context;
      if (rootContext == null || !rootContext.mounted) {
        image.dispose();
        return;
      }
      try {
        await showDialog<void>(
          context: rootContext,
          builder: (context) {
            if (!_sourceCoordinator.isActive(generation)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              });
              return const SizedBox.shrink();
            }
            _screenshotDialogContext = context;
            _screenshotDialogGeneration = generation;
            var saved = false;
            Future<void> save() async {
              if (saved) return;
              saved = true;
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              if (bytes != null && _sourceCoordinator.isActive(generation)) {
                final time = DurationUtils.formatDuration(
                  positionInMilliseconds / 1000,
                ).replaceAll(':', '-');
                ImageUtils.saveByteImg(
                  bytes: bytes.buffer.asUint8List(),
                  fileName: 'screenshot_${sourceCid}_$time',
                );
              } else {
                SmartDialog.showToast('保存失败');
              }
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            }

            return Focus(
              autofocus: true,
              onKeyEvent: (node, event) {
                if (event is KeyDownEvent &&
                    (event.logicalKey == LogicalKeyboardKey.enter ||
                        event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
                  unawaited(save());
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: GestureDetector(
                onTap: () => unawaited(save()),
                child: Align(
                  alignment: Alignment.center,
                  child: ScreenshotLayout(
                    color: ColorScheme.of(context).surface,
                    child: RawImage(image: image),
                  ),
                ),
              ),
            );
          },
        );
      } finally {
        if (_screenshotDialogGeneration == generation) {
          _screenshotDialogContext = null;
          _screenshotDialogGeneration = null;
        }
        image.dispose();
      }
    } else {
      SmartDialog.showToast('截图失败');
    }
  }

  void onPopInvokedWithResult(
    bool didPop,
    Object? result, {
    bool pauseOnPop = true,
    PlayOwner? owner,
  }) {
    if (didPop) {
      if (_playOwner != null && _playOwner != owner) return;
      if (pauseOnPop && playerStatus.isPlaying) {
        pause();
      }

      setPlayCallBack(null);

      if (Platform.isAndroid && _playerCount <= 1) {
        _disableAutoEnterPip();
        if (!setSystemBrightness) {
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      }

      return;
    }

    if (controlsLock.value) {
      onLockControl(false);
      return;
    }
    if (isDesktopPip) {
      exitDesktopPip();
      return;
    }
    if (isPipMode) {
      return;
    }
    if (isFullScreen.value) {
      triggerFullScreen(status: false);
      return;
    }
    Get.back();
  }
}
