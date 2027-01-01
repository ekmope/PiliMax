import 'dart:async' show Timer, StreamSubscription, unawaited;
import 'dart:convert' show jsonDecode;
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:PiliMax/common/widgets/dialog/report.dart';
import 'package:PiliMax/common/widgets/flutter/text_field/controller.dart';
import 'package:PiliMax/http/live.dart';
import 'package:PiliMax/plugin/pl_player/models/play_status.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/models/common/super_chat_type.dart';
import 'package:PiliMax/models/common/video/base_quality.dart';
import 'package:PiliMax/models/model_owner.dart';
import 'package:PiliMax/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:PiliMax/models_new/live/live_danmaku/live_emote.dart';
import 'package:PiliMax/models_new/live/live_dm_info/data.dart';
import 'package:PiliMax/models_new/live/live_fans_medal/data.dart';
import 'package:PiliMax/models_new/live/live_fans_medal/item.dart';
import 'package:PiliMax/models_new/live/live_fans_medal/user_medal.dart';
import 'package:PiliMax/models_new/live/live_medal_wall/uinfo_medal.dart';
import 'package:PiliMax/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliMax/models_new/live/live_room_play_info/data.dart';
import 'package:PiliMax/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliMax/models_new/live/live_room_play_info/stream.dart';
import 'package:PiliMax/models_new/live/live_superchat/item.dart';
import 'package:PiliMax/pages/common/publish/publish_route.dart';
import 'package:PiliMax/pages/danmaku/danmaku_model.dart';
import 'package:PiliMax/pages/live_room/send_danmaku/view.dart';
import 'package:PiliMax/pages/video/widgets/header_control.dart';
import 'package:PiliMax/pilimax/live/live_message_buffer.dart';
import 'package:PiliMax/pilimax/live/fans_medal_actions.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/data_source.dart';
import 'package:PiliMax/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliMax/services/service_locator.dart';
import 'package:PiliMax/pilimax/forks/tcp/live.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/utils/connectivity_utils.dart';
import 'package:PiliMax/utils/android/bindings.g.dart';
import 'package:PiliMax/utils/danmaku_utils.dart';
import 'package:PiliMax/utils/duration_utils.dart';
import 'package:PiliMax/utils/extension/iterable_ext.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:PiliMax/utils/num_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/theme_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:PiliMax/utils/video_utils.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kReleaseMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class LiveRoomController extends GetxController {
  LiveRoomController(this.heroTag, {this.fromPip = false});
  final String heroTag;
  final bool fromPip;

  late int roomId;
  bool isReturningFromPip = false;
  int? ruid;
  DanmakuController<DanmakuExtra>? danmakuController;
  PlPlayerController plPlayerController = PlPlayerController.getInstance(
    isLive: true,
  );

  final isLoaded = false.obs;
  final isUnstartedRoom = false.obs;
  int? liveStatus;
  final roomInfoH5 = Rxn<RoomInfoH5Data>();

  final liveTime = Rxn<int>();

  // PiP 妯″紡鏍囧織
  RxBool isInPipMode = false.obs;

  /// Bound by the page so the more menu can use the page's pop lifecycle.
  Future<void> Function()? onRequestInAppPip;

  bool get canPopPage =>
      !plPlayerController.isFullScreen.value &&
      !plPlayerController.isDesktopPip;

  Timer? liveTimeTimer;

  void startLiveTimer() {
    if (liveTime.value != null) {
      liveTimeTimer ??= Timer.periodic(
        const Duration(minutes: 5),
        (_) => liveTime.refresh(),
      );
    }
  }

  void cancelLiveTimer() {
    liveTimeTimer?.cancel();
    liveTimeTimer = null;
  }

  Widget get timeWidget => Obx(() {
    final liveTime = this.liveTime.value;
    String text = '';
    if (liveTime != null) {
      final duration = DurationUtils.formatDurationBetween(
        liveTime * 1000,
        DateTime.now().millisecondsSinceEpoch,
      );
      text += duration.isEmpty ? '刚刚开播' : '已开播 $duration';
    }
    if (text.isEmpty) {
      return const SizedBox.shrink();
    }
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        color: Colors.white,
      ),
    );
  });

  // dm
  LiveDmInfoData? dmInfo;
  List<RichTextItem>? savedDanmaku;
  final _messages = LiveMessageBuffer<dynamic>();
  final _messageRevision = 0.obs;
  int _builtMessageRevision = -1;
  List<dynamic> _renderedMessages = const [];
  bool get shouldRefresh => _builtMessageRevision != _messages.revision;

  List<dynamic> get messageSnapshot {
    // Register the Obx dependency, but keep each sliver's indices stable until
    // its next rebuild, including while background ingestion trims the buffer.
    _messageRevision.value;
    if (_canRenderMessages && autoScroll && !disableAutoScroll.value) {
      _renderedMessages = _messages.snapshot;
      _builtMessageRevision = _messages.revision;
    }
    return _renderedMessages;
  }

  late final RxList<SuperChatItem> superChatMsg = <SuperChatItem>[].obs;
  final disableAutoScroll = false.obs;
  bool autoScroll = true;
  LiveMessageStream? _msgStream;
  Future<void>? _liveMsgInfoRequest;
  int _liveMsgGeneration = 0;
  bool _liveMsgDesired = false;
  Future<bool>? _blockRulesFuture;
  List<String> keywordList = const [];
  Set<String> shieldUids = const {};

  late final fsSC = Rxn<SuperChatItem>();
  late final enableFSSC = Pref.enableFullScreenSC;
  late final fsSCScale = Pref.fullScreenSCScale;
  late final fsSCOpacity = Pref.fullScreenSCOpacity;
  late final ScrollController scrollController;
  late final RxInt pageIndex = 0.obs;
  PageController? pageController;

  final RxBool isPortrait = false.obs;
  late List<LiveQuality> acceptQnList = [];
  final Rxn<LiveQuality> currentQn = Rxn<LiveQuality>(
    PlatformUtils.isMobile ? null : LiveQuality.fromCode(Pref.liveQuality),
  );

  late final bool isLogin;
  late final int mid;

  final Rxn<FansMedalPanelData> fansMedalData = Rxn();
  final Rxn<FansMedalItem> wearingFansMedal = Rxn();
  final RxBool fansMedalLoading = false.obs;
  final RxBool fansMedalActing = false.obs;
  final RxnString fansMedalError = RxnString();
  final RxBool fansMedalHasMore = false.obs;
  bool _fansMedalStale = false;
  Future<void>? _fansMedalRequest;
  int _fansMedalPage = 1;
  Account? _fansMedalAccount;
  final currentFansMedal = Rxn<UinfoMedal>();
  final hasRoomFansMedal = false.obs;
  Future<void>? _currentMedalRequest;
  int _currentMedalGeneration = 0;
  bool _autoWearAttempted = false;

  bool get canManageFansMedal =>
      !isClosed &&
      _fansMedalAccount != null &&
      identical(_fansMedalAccount, Accounts.main) &&
      Accounts.main.isLogin;

  Object? get medalTargetId => ruid ?? roomInfoH5.value?.roomInfo?.uid;

  String? videoUrl;
  bool? isPlaying;

  Future<void> _liveTransitionQueue = Future<void>.value();
  int _liveRequestEpoch = 0;

  final superChatType = Pref.superChatType;
  late final showSuperChat = superChatType != SuperChatType.disable;
  final superChatTimeType = Pref.superChatTimeType;

  final headerKey = GlobalKey<TimeBatteryMixin>();

  final RxString title = ''.obs;

  final RxnString onlineCount = RxnString();

  final RxnString watchedShow = RxnString();
  Widget get watchedWidget => Obx(() {
    if (isUnstartedRoom.value) {
      return const SizedBox.shrink();
    }
    if (watchedShow.value case final watchedShow?) {
      return Text(
        watchedShow,
        style: const TextStyle(
          fontSize: 12,
          color: Colors.white,
        ),
      );
    }
    return const SizedBox.shrink();
  });

  bool _messageRefreshScheduled = false;

  bool get _canRenderMessages {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return !isClosed &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed) &&
        !isInPipMode.value &&
        !plPlayerController.isPipMode &&
        !plPlayerController.isDesktopPip;
  }

  void _publishMessages() {
    if (_canRenderMessages) {
      _renderedMessages = _messages.snapshot;
      _builtMessageRevision = _messages.revision;
      _messageRevision.value = _messages.revision;
    }
  }

  StreamSubscription? _sizeSub;

  void _onSizeChanged((int, int) value) {
    final isVertical = value.$2 > value.$1;
    isPortrait.value = isVertical;
    plPlayerController.isVertical = isVertical;
  }

  void _startSizeSub() {
    if (isPortrait.value) return;
    _stopSizeSub();
    _sizeSub = plPlayerController.videoPlayerController?.stream.size.listen(
      _onSizeChanged,
    );
  }

  void _stopSizeSub() {
    _sizeSub?.cancel();
    _sizeSub = null;
  }

  @override
  void onInit() {
    super.onInit();

    // 浠庡弬鏁颁腑鎻愬彇 roomId锛堟敮鎸?int 鎴?Map 鏍煎紡锛?
    final args = Get.arguments;
    if (args is Map) {
      roomId = (args['roomId'] as int?) ?? (args['id'] as int? ?? 0);
    } else {
      roomId = args as int;
    }

    plPlayerController.bindLiveSourceRefresh(
      this,
      (recoveryIsCurrent) =>
          queryLiveUrl(silent: true, recoveryIsCurrent: recoveryIsCurrent),
    );
    bindLiveSession();

    scrollController = ScrollController()..addListener(listener);
    final account = Accounts.main;
    isLogin = account.isLogin;
    mid = account.mid;
    _fansMedalAccount = account;

    // 鐩存帴閫忎紶鏋勯€犲嚱鏁颁紶鍏ョ殑 fromPip 鏍囧織锛屽洜涓哄畠鍦?view.dart 涓凡缁忕粡杩囦簡鏍￠獙
    isReturningFromPip = fromPip;

    if (isReturningFromPip) {
      isPortrait.value = plPlayerController.isVertical;
      isLoaded.value = true;
      unawaited(queryLiveUrl());
    } else {
      queryLiveUrl(autoFullScreenFlag: true);
    }
    queryLiveInfoH5();
    if (Accounts.heartbeat.isLogin && !Pref.historyPause) {
      VideoHttp.roomEntryAction(roomId: roomId);
    }
    if (showSuperChat) {
      pageController = PageController();
    }
  }

  Future<bool>? playerInit({
    bool autoplay = true,
    bool autoFullScreenFlag = false,
    bool Function()? recoveryIsCurrent,
  }) {
    if (videoUrl == null || recoveryIsCurrent?.call() == false) {
      return null;
    }
    // 濡傛灉鏄粠灏忕獥杩斿洖锛屾挱鏀惧櫒宸插湪鎾斁锛岃烦杩囧垵濮嬪寲
    if (isReturningFromPip) {
      return null;
    }

    // 濡傛灉鎾斁鍣ㄥ凡琚交搴曢攢姣侊紙渚嬪鍦ㄥ叾浠栭〉闈㈠叧闂簡灏忕獥锛夛紝閲嶆柊鑾峰彇鍗曚緥瀹炰緥
    if (!identical(plPlayerController, PlPlayerController.instance)) {
      plPlayerController.removeStatusLister(_heartbeatStatus);
      plPlayerController = PlPlayerController.getInstance(isLive: true)
        ..bindLiveSourceRefresh(
          this,
          (recoveryIsCurrent) =>
              queryLiveUrl(silent: true, recoveryIsCurrent: recoveryIsCurrent),
        );
      bindLiveSession();
    }

    // 纭繚鎾斁鍣ㄥ浜庣洿鎾ā寮?
    plPlayerController.isLive = true;

    return plPlayerController.setDataSource(
      NetworkSource(videoSource: videoUrl!, audioSource: null),
      sourceOwner: this,
      isLive: true,
      autoplay: autoplay,
      shouldAutoplay: recoveryIsCurrent,
      isVertical: isPortrait.value,
      autoFullScreenFlag: autoFullScreenFlag,
      roomId: roomId,
    );
  }

  Future<void> toggleOnlyPlayAudio() {
    return setOnlyPlayAudio(!plPlayerController.onlyPlayAudio.value);
  }

  bool get _shouldMixWithOthersForBackgroundAudio =>
      plPlayerController.continuePlayInBackground.value &&
      plPlayerController.onlyPlayAudio.value;

  Future<void> _syncBackgroundAudioMixMode() async {
    await audioSessionHandler?.setForceMixWithOthers(
      _shouldMixWithOthersForBackgroundAudio,
      active: plPlayerController.hasPlaybackIntent,
    );
  }

  void toggleBackgroundPlay() {
    if (isClosed ||
        !identical(plPlayerController, PlPlayerController.instance) ||
        PlPlayerController.playOwner?.tag != heroTag) {
      return;
    }
    plPlayerController.setContinuePlayInBackground();
    unawaited(_syncBackgroundAudioMixMode());
  }

  Future<T> _enqueueLiveTransition<T>(Future<T> Function() operation) {
    final run = _liveTransitionQueue.then<T>(
      (_) => operation(),
      onError: (Object _, StackTrace _) => operation(),
    );
    _liveTransitionQueue = run.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return run;
  }

  bool _isLiveRequestCurrent(
    int epoch,
    bool onlyAudio, {
    bool Function()? recoveryIsCurrent,
  }) =>
      !isClosed &&
      epoch == _liveRequestEpoch &&
      plPlayerController.onlyPlayAudio.value == onlyAudio &&
      recoveryIsCurrent?.call() != false;

  Future<void> setOnlyPlayAudio(bool value) {
    final previousValue = plPlayerController.onlyPlayAudio.value;
    if (previousValue == value) {
      unawaited(_syncBackgroundAudioMixMode());
      return Future<void>.value();
    }
    final requestEpoch = ++_liveRequestEpoch;
    plPlayerController.onlyPlayAudio.value = value;
    return _enqueueLiveTransition(() async {
      final success = await _queryLiveUrl(
        requestedOnlyAudio: value,
        requestEpoch: requestEpoch,
      );
      if (!success &&
          requestEpoch == _liveRequestEpoch &&
          plPlayerController.onlyPlayAudio.value == value) {
        plPlayerController.onlyPlayAudio.value = previousValue;
      }
      if (requestEpoch != _liveRequestEpoch) return;
      await _syncBackgroundAudioMixMode();
    });
  }

  // PiP can hand an already-playing source to a new route/controller.
  // The route that owns the media session also owns the room heartbeat.
  late final _heartbeat = LiveHeartbeat(
    isPlaying: (room, up, source) {
      final player = plPlayerController;
      return !isClosed &&
          !isUnstartedRoom.value &&
          identical(player, PlPlayerController.instance) &&
          player.ownsLiveMediaSession(this) &&
          player.isLive &&
          player.roomId == roomId &&
          room == roomId &&
          up == ruid &&
          player.activeSourceGeneration == source &&
          player.playerStatus.isPlaying &&
          player.videoPlayerController?.state.playing == true;
    },
  );

  void bindLiveSession() {
    plPlayerController
      ..bindLiveMediaSession(this, _syncLiveMediaSession)
      ..addStatusLister(_heartbeatStatus);
    _syncHeartbeat();
  }

  void _heartbeatStatus(PlayerStatus status) {
    if (status.isPlaying) {
      _syncHeartbeat();
    } else {
      _heartbeat.stop();
    }
  }

  void _syncHeartbeat() => _heartbeat.sync(
    roomId: roomId,
    upId: ruid,
    source: plPlayerController.activeSourceGeneration,
  );

  void _syncLiveMediaSession() {
    if (isClosed ||
        !identical(plPlayerController, PlPlayerController.instance) ||
        !plPlayerController.isLive ||
        plPlayerController.roomId != roomId ||
        !plPlayerController.isSourceOwnerActive(this)) {
      return;
    }
    videoPlayerServiceHandler?.registerLiveMediaItem(
      roomId,
      heroTag,
      roomInfo: roomInfoH5.value,
      fallbackTitle: title.value,
    );
  }

  Future<bool> queryLiveUrl({
    bool autoFullScreenFlag = false,
    bool silent = false,
    bool Function()? recoveryIsCurrent,
  }) {
    if (recoveryIsCurrent?.call() == false) {
      return Future<bool>.value(false);
    }
    final requestedOnlyAudio = plPlayerController.onlyPlayAudio.value;
    final requestEpoch = ++_liveRequestEpoch;
    return _enqueueLiveTransition(
      () => _queryLiveUrl(
        autoFullScreenFlag: autoFullScreenFlag,
        silent: silent,
        requestedOnlyAudio: requestedOnlyAudio,
        requestEpoch: requestEpoch,
        recoveryIsCurrent: recoveryIsCurrent,
      ),
    );
  }

  Future<bool> _queryLiveUrl({
    bool autoFullScreenFlag = false,
    bool silent = false,
    required bool requestedOnlyAudio,
    required int requestEpoch,
    bool Function()? recoveryIsCurrent,
  }) async {
    bool isCurrent() => _isLiveRequestCurrent(
      requestEpoch,
      requestedOnlyAudio,
      recoveryIsCurrent: recoveryIsCurrent,
    );
    if (!isCurrent()) return false;
    currentQn.value ??= LiveQuality.fromCode(
      await ConnectivityUtils.isWiFi
          ? Pref.liveQuality
          : Pref.liveQualityCellular,
    );
    if (!isCurrent()) return false;
    final res = await LiveHttp.liveRoomInfo(
      roomId: roomId,
      qn: currentQn.value!.code,
      onlyAudio: requestedOnlyAudio,
    );
    if (!isCurrent()) return false;
    if (res case Success(:final response)) {
      if (response.liveStatus != 1) {
        if (response.liveStatus == 0 || response.liveStatus == 2) {
          _initUnstartedRoom(response);
          return false;
        }
        if (silent) return false;
        _showDialog('当前直播间未开播');
        return false;
      }
      liveStatus = response.liveStatus;
      isUnstartedRoom.value = false;
      final playurl = response.playurlInfo?.playurl;
      if (playurl == null) {
        if (silent) return false;
        _showDialog('无法获取播放地址');
        return false;
      }
      ruid = response.uid;
      if (response.roomId case final roomId?) {
        this.roomId = roomId;
      }
      liveTime.value = response.liveTime;
      startLiveTimer();
      _syncHeartbeat();
      isPortrait.value = response.isPortrait ?? false;
      stream = playurl.stream;
      _initStreamIndex();
      if (!isCurrent()) return false;
      final returningFromPip = isReturningFromPip;
      final previousPlayer = plPlayerController.videoPlayerController;
      if (!returningFromPip && previousPlayer != null) {
        final wasLoaded = isLoaded.value;
        isLoaded.value = false;
        await plPlayerController.recreateLivePlayer(
          recoveryIsCurrent: recoveryIsCurrent == null ? null : isCurrent,
        );
        if (!isCurrent()) {
          if (wasLoaded &&
              _isLiveRequestCurrent(requestEpoch, requestedOnlyAudio) &&
              identical(
                plPlayerController.videoPlayerController,
                previousPlayer,
              )) {
            isLoaded.value = true;
          }
          return false;
        }
      }
      final initialized = await _initLiveUrl(
        streamIndex: streamIndex,
        formatIndex: formatIndex,
        codecIndex: codecIndex,
        liveUrlIndex: liveUrlIndex,
        requestedOnlyAudio: requestedOnlyAudio,
        requestEpoch: requestEpoch,
        autoFullScreenFlag: autoFullScreenFlag,
        recoveryIsCurrent: recoveryIsCurrent,
      );
      if (returningFromPip && requestEpoch == _liveRequestEpoch) {
        isReturningFromPip = false;
      }
      if (initialized) {
        isLoaded.value = true;
      }
      return initialized;
    } else {
      if (silent) return false;
      _showDialog(res.toString());
      return false;
    }
  }

  bool get isRoundRoom => liveStatus == 2;

  void _initUnstartedRoom(RoomPlayInfoData response) {
    if (isUnstartedRoom.value) return;
    liveStatus = response.liveStatus;
    isUnstartedRoom.value = true;
    ruid = response.uid;
    if (response.roomId case final roomId?) {
      this.roomId = roomId;
    }
    _heartbeat.stop();
    cancelLiveTimer();
    startLiveMsg();
    isLoaded.value = true;
  }

  List<Stream>? stream;
  int streamIndex = 0;
  int formatIndex = 0;
  int codecIndex = 0;
  int liveUrlIndex = 0;

  void _initStreamIndex() {
    final streams = stream;
    if (streams == null) return;
    streamIndex = 0;
    formatIndex = 0;
    codecIndex = 0;
    liveUrlIndex = 0;
    final pref = Pref.liveStream;
    if (pref != null) {
      try {
        final String protocolName = pref[0];
        final String formatName = pref[1];
        final String codecName = pref[2];
        for (var (i, s) in streams.indexed) {
          if (s.protocolName == protocolName) {
            streamIndex = i;
            for (var (j, f) in s.format.indexed) {
              if (f.formatName == formatName) {
                formatIndex = j;
                for (var (k, c) in f.codec.indexed) {
                  if (c.codecName == codecName) {
                    codecIndex = k;
                    return;
                  }
                }
              }
            }
          }
        }
      } catch (_) {}
    }
  }

  Future<bool> initLiveUrl({
    int streamIndex = 0,
    int formatIndex = 0,
    int codecIndex = 0,
    int liveUrlIndex = 0,
  }) {
    final requestedOnlyAudio = plPlayerController.onlyPlayAudio.value;
    final requestEpoch = ++_liveRequestEpoch;
    return _enqueueLiveTransition(
      () async {
        if (!_isLiveRequestCurrent(requestEpoch, requestedOnlyAudio)) {
          return false;
        }
        if (plPlayerController.videoPlayerController != null) {
          isLoaded.value = false;
          await plPlayerController.recreateLivePlayer();
        }
        final initialized = await _initLiveUrl(
          streamIndex: streamIndex,
          formatIndex: formatIndex,
          codecIndex: codecIndex,
          liveUrlIndex: liveUrlIndex,
          requestedOnlyAudio: requestedOnlyAudio,
          requestEpoch: requestEpoch,
        );
        if (initialized) {
          isLoaded.value = true;
        }
        return initialized;
      },
    );
  }

  Future<bool> _initLiveUrl({
    int streamIndex = 0,
    int formatIndex = 0,
    int codecIndex = 0,
    int liveUrlIndex = 0,
    required bool requestedOnlyAudio,
    required int requestEpoch,
    bool autoFullScreenFlag = false,
    bool Function()? recoveryIsCurrent,
  }) async {
    bool isCurrent() => _isLiveRequestCurrent(
      requestEpoch,
      requestedOnlyAudio,
      recoveryIsCurrent: recoveryIsCurrent,
    );
    if (!isCurrent()) return false;
    this.streamIndex = streamIndex;
    this.formatIndex = formatIndex;
    this.codecIndex = codecIndex;
    this.liveUrlIndex = liveUrlIndex;

    final streams = stream;
    if (streams == null) return false;
    final CodecItem item = streams
        .getOrFirst(streamIndex)
        .format
        .getOrFirst(formatIndex)
        .codec
        .getOrFirst(codecIndex);
    // 浠ユ湇鍔＄杩斿洖鐨勭爜鐜囦负鍑?
    currentQn.value = item.currentQn;
    acceptQnList = item.acceptQn;
    videoUrl = VideoUtils.getLiveCdnUrl(item, index: liveUrlIndex);
    final canReusePipPlayer =
        isReturningFromPip && plPlayerController.videoPlayerController != null;
    if (isReturningFromPip && !canReusePipPlayer) {
      isReturningFromPip = false;
    }
    final initialized = canReusePipPlayer
        ? true
        : await playerInit(
                autoFullScreenFlag: autoFullScreenFlag,
                recoveryIsCurrent: recoveryIsCurrent == null ? null : isCurrent,
              ) ??
              false;
    if (!initialized || !isCurrent()) return false;
    _startSizeSub();
    _syncHeartbeat();
    return true;
  }

  // 直播投屏时，优先选择 HLS 协议的播放地址，且不使用 AV1 编码
  // 实测发现http_stream协议在投屏时会报版权问题，导致无法播放，HLS协议则没有这个问题
  String? _preferredCastUrl() {
    final streams = stream;
    if (streams == null) return null;
    final currentCastUrl = _currentCastUrl();
    if (currentCastUrl != null) {
      return currentCastUrl;
    }

    final candidates = <({String url, int score})>[];
    for (final streamItem in streams) {
      final protocolName = streamItem.protocolName?.toLowerCase() ?? '';
      for (final formatItem in streamItem.format) {
        final formatName = formatItem.formatName?.toLowerCase() ?? '';
        for (final codecItem in formatItem.codec) {
          final codecName = codecItem.codecName?.toLowerCase() ?? '';
          for (final urlInfo in codecItem.urlInfo.indexed) {
            final url = VideoUtils.getLiveCdnUrl(codecItem, index: urlInfo.$1);
            final lowerUrl = url.toLowerCase();
            final isHls =
                protocolName.contains('hls') || lowerUrl.contains('.m3u8');
            if (!isHls) {
              continue;
            }
            var score = 0;
            if (formatName.contains('ts')) {
              score += 40;
            }
            if (formatName.contains('fmp4')) {
              score += 20;
            }
            if (codecName.contains('avc') || codecName.contains('h264')) {
              score += 30;
            }
            if (codecName.contains('hevc') || codecName.contains('h265')) {
              score -= 20;
            }
            if (codecName.contains('av1')) {
              score -= 30;
            }
            if (codecItem.currentQn == currentQn.value) {
              score += 10;
            }
            if (urlInfo.$1 == liveUrlIndex) {
              score += 5;
            }
            candidates.add((url: url, score: score));
          }
        }
      }
    }
    if (candidates.isEmpty) {
      return null;
    }
    candidates.sort((a, b) => b.score.compareTo(a.score));
    return candidates.first.url;
  }

  String? _currentCastUrl() {
    final streams = stream;
    if (streams == null) return null;
    final streamItem = streams.getOrFirst(streamIndex);
    final formatItem = streamItem.format.getOrFirst(formatIndex);
    final codecItem = formatItem.codec.getOrFirst(codecIndex);
    final url = VideoUtils.getLiveCdnUrl(codecItem, index: liveUrlIndex);
    final protocolName = streamItem.protocolName?.toLowerCase() ?? '';
    final codecName = codecItem.codecName?.toLowerCase() ?? '';
    final lowerUrl = url.toLowerCase();
    final isHls = protocolName.contains('hls') || lowerUrl.contains('.m3u8');
    if (!isHls || codecName.contains('av1')) {
      return null;
    }
    return url;
  }

  Future<void> queryLiveInfoH5() async {
    final res = await LiveHttp.liveRoomInfoH5(roomId: roomId);
    if (isClosed) return;
    if (res case Success(:final response)) {
      roomInfoH5.value = response;
      title.value = response.roomInfo?.title ?? '';
      watchedShow.value = response.watchedShow?.textLarge;
      _syncLiveMediaSession();
      unawaited(refreshCurrentFansMedal(autoWear: true));
    } else {
      res.toast();
    }
  }

  Future<void> onCast() async {
    final currentUrl = videoUrl;
    final url = _preferredCastUrl() ?? currentUrl;
    if (url == null || url.isEmpty) {
      SmartDialog.showToast('播放地址未就绪');
      return;
    }
    final castTitle = title.value.isNotEmpty ? title.value : null;
    await Get.toNamed(
      '/dlna',
      parameters: {
        'url': url,
        'title': ?castTitle,
      },
    );
  }

  void _showDialog(String title) {
    showDialog(
      context: Get.context!,
      builder: (_) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '关闭',
              style: TextStyle(color: ThemeUtils.theme.colorScheme.outline),
            ),
          ),
          TextButton(
            onPressed: () {
              if (plPlayerController.isDesktopPip) {
                plPlayerController.exitDesktopPip();
              }
              Get
                ..back()
                ..back();
            },
            child: const Text('退出'),
          ),
        ],
      ),
    );
  }

  void scrollToBottom([_]) {
    if (!_canRenderMessages || !scrollController.hasClients) return;
    if (autoScroll && !disableAutoScroll.value && shouldRefresh) {
      _publishMessages();
    }
    EasyThrottle.throttle(
      'liveDm',
      const Duration(milliseconds: 500),
      () => WidgetsBinding.instance.addPostFrameCallback(
        _scrollToBottom,
      ),
    );
  }

  void _scrollToBottom([_]) {
    if (_canRenderMessages &&
        autoScroll &&
        !disableAutoScroll.value &&
        scrollController.hasClients) {
      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 500),
        curve: Curves.linearToEaseOut,
      );
    }
  }

  void handleJumpToBottom() {
    if (!_canRenderMessages) return;
    disableAutoScroll.value = false;
    if (shouldRefresh) {
      _publishMessages();
      WidgetsBinding.instance.addPostFrameCallback(_jumpToBottom);
    } else {
      _jumpToBottom();
    }
  }

  void _jumpToBottom([_]) {
    if (_canRenderMessages && scrollController.hasClients) {
      scrollController.jumpTo(scrollController.position.maxScrollExtent);
    }
  }

  void closeLiveMsg() {
    _liveMsgDesired = false;
    _liveMsgGeneration++;
    _liveMsgInfoRequest = null;
    _msgStream?.close();
    _msgStream = null;
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> prefetch() async {
    final res = await LiveHttp.liveRoomDmPrefetch(roomId: roomId);
    if (isClosed) return;
    if (res case Success(:final response)) {
      if (response != null && response.isNotEmpty) {
        _messages.addAll(
          response.where((item) => !isBlocked(item.text, item.extra.mid)),
        );
        _publishMessages();
        scrollToBottom();
      }
    } else {
      if (kDebugMode) {
        Utils.reportError(res.toString());
      }
    }
  }

  Future<bool> fetchBlockRules() async {
    try {
      final res = await LiveHttp.getLiveInfoByUser(roomId);
      if (isClosed) return true;
      if (res case Success(:final response)) {
        updateBlockRules(
          response?.keywordList ?? const [],
          (response?.shieldUserList ?? const []).map((item) => item.uid),
        );
        _messages.removeWhere(
          (item) => item is DanmakuMsg && isBlocked(item.text, item.extra.mid),
        );
        _publishMessages();
        return true;
      }
    } catch (e, s) {
      if (kDebugMode) {
        Utils.reportError(e, s);
      }
    }
    return false;
  }

  void updateBlockRules(
    Iterable<String> keywords,
    Iterable<Object?> uids,
  ) {
    if (isClosed) return;
    keywordList = keywords.toList(growable: false);
    final normalizedUids = <String>{};
    for (final uid in uids) {
      final normalizedUid = _normalizeUid(uid);
      if (normalizedUid != null) {
        normalizedUids.add(normalizedUid);
      }
    }
    shieldUids = normalizedUids;
  }

  void addBlockedUser(Object? uid) {
    final normalizedUid = _normalizeUid(uid);
    if (normalizedUid == null) return;
    shieldUids = {...shieldUids, normalizedUid};
    _messages.removeWhere(
      (item) =>
          item is DanmakuMsg && item.extra.mid.toString() == normalizedUid,
    );
    _publishMessages();
  }

  String? _normalizeUid(Object? uid) {
    if (uid == null) return null;
    final normalizedUid = uid.toString().trim();
    return normalizedUid.isEmpty ? null : normalizedUid;
  }

  bool isBlocked(String text, Object? uid) {
    final normalizedUid = _normalizeUid(uid);
    return keywordList.any(text.contains) ||
        (normalizedUid != null && shieldUids.contains(normalizedUid));
  }

  Future<void> getSuperChatMsg() async {
    final res = await LiveHttp.superChatMsg(roomId);
    if (isClosed) return;
    if (res.dataOrNull?.list case final list? when list.isNotEmpty) {
      superChatMsg.addAll(list);
    }
  }

  void clearSC() {
    superChatMsg.removeWhere((e) => e.expired);
  }

  void startLiveMsg() {
    if (isClosed) return;
    _liveMsgDesired = true;
    if (_blockRulesFuture == null) {
      final request = fetchBlockRules();
      _blockRulesFuture = request;
      unawaited(
        request.then((succeeded) {
          if (!succeeded && identical(_blockRulesFuture, request)) {
            _blockRulesFuture = null;
          }
        }),
      );
    }
    if (_messages.isEmpty) {
      prefetch();
      if (showSuperChat) {
        getSuperChatMsg();
      }
    }
    if (_msgStream != null) {
      return;
    }
    if (dmInfo != null) {
      initDm(dmInfo!);
      return;
    }
    if (_liveMsgInfoRequest != null) return;

    final generation = ++_liveMsgGeneration;
    late final Future<void> request;
    request = LiveHttp.liveRoomGetDanmakuToken(roomId: roomId)
        .then<void>(
          (res) {
            if (isClosed ||
                !_liveMsgDesired ||
                generation != _liveMsgGeneration) {
              return;
            }
            if (res case Success(:final response)) {
              dmInfo = response;
              initDm(response);
            }
          },
          onError: (Object _, StackTrace _) {
            if (kDebugMode) {
              Utils.reportError('Live danmaku token request failed');
            }
          },
        )
        .whenComplete(() {
          if (identical(_liveMsgInfoRequest, request)) {
            _liveMsgInfoRequest = null;
          }
        });
    _liveMsgInfoRequest = request;
  }

  void listener() {
    final userScrollDirection = scrollController.position.userScrollDirection;
    if (userScrollDirection == .forward) {
      disableAutoScroll.value = true;
    } else if (userScrollDirection == .reverse) {
      final pos = scrollController.position;
      if (pos.maxScrollExtent - pos.pixels <= 100 && disableAutoScroll.value) {
        disableAutoScroll.value = false;
        refreshMsgIfNeeded();
      }
    }
  }

  void refreshMsgIfNeeded() {
    if (_canRenderMessages &&
        autoScroll &&
        !disableAutoScroll.value &&
        shouldRefresh &&
        !_messageRefreshScheduled) {
      _messageRefreshScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _messageRefreshScheduled = false;
        if (!_canRenderMessages || !autoScroll || disableAutoScroll.value) {
          return;
        }
        _publishMessages();
        WidgetsBinding.instance.addPostFrameCallback(_scrollToBottom);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  @override
  void onClose() {
    _currentMedalGeneration++;
    _stopSizeSub();
    plPlayerController.removeStatusLister(_heartbeatStatus);
    _heartbeat.stop();
    closeLiveMsg();
    cancelLikeTimer();
    cancelLiveTimer();
    plPlayerController.unbindLiveMediaSession(this);
    // 濡傛灉鍦ㄥ皬绐楁ā寮忥紝涓嶆竻鐞嗚祫婧?
    if (!isInPipMode.value) {
      plPlayerController.unbindLiveSourceRefresh(this);
      unawaited(audioSessionHandler?.setForceMixWithOthers(false));
      savedDanmaku?.clear();
      savedDanmaku = null;
      _messages.clear();
      if (showSuperChat) {
        superChatMsg.clear();
        if (enableFSSC) {
          fsSC.value = null;
        }
      }
      scrollController
        ..removeListener(listener)
        ..dispose();
      pageController?.dispose();
      danmakuController = null;
    }
    super.onClose();
  }

  // 淇敼鐢昏川
  Future<bool>? changeQn(LiveQuality qn) {
    if (currentQn.value == qn) {
      return null;
    }
    currentQn.value = qn;
    return queryLiveUrl();
  }

  void initDm(LiveDmInfoData info) {
    if (isClosed || !_liveMsgDesired || _msgStream != null) {
      return;
    }
    if (info.hostList.isNullOrEmpty) {
      dmInfo = null;
      return;
    }
    late final LiveMessageStream stream;
    stream = LiveMessageStream(
      streamToken: info.token,
      roomId: roomId,
      uid: Accounts.heartbeat.mid,
      servers: info.hostList
          .map((host) => 'wss://${host.host}:${host.wssPort}/sub')
          .toList(),
      onReconnectExhausted: () {
        if (identical(_msgStream, stream)) {
          _msgStream = null;
          // Authentication failures commonly mean the cached token/hosts are
          // stale. A later user retry must fetch fresh connection metadata.
          dmInfo = null;
        }
      },
    )..addEventListener(handleLiveMessage);
    _msgStream = stream;
    unawaited(stream.init());
  }

  void addDm(dynamic msg, [DanmakuContentItem<DanmakuExtra>? item]) {
    if (isClosed) return;
    // Data retention must run now: paused Flutter views may never schedule a
    // frame. Do not tie this limit to UI rendering or scroll callbacks.
    _messages.add(msg);
    if (plPlayerController.showDanmaku) {
      if (item != null && plPlayerController.enableShowLiveDanmaku.value) {
        danmakuController?.addDanmaku(item);
      }
      if (_canRenderMessages && autoScroll && !disableAutoScroll.value) {
        _publishMessages();
        scrollToBottom();
        return;
      }
    }

    // Preserve the rendered snapshot while a reader scrolls or opens a menu.
  }

  @pragma('vm:notify-debugger-on-exception')
  void handleLiveMessage(dynamic obj) {
    if (isClosed) return;
    try {
      // logger.i(' 鍘熷寮瑰箷娑堟伅 ======> ${jsonEncode(obj)}');
      switch (obj['cmd']) {
        case 'DANMU_MSG':
          final info = obj['info'];
          final first = info[0];
          final content = first[15];
          final user = content['user'];
          // final midHash = first[7];
          final uid = user['uid'] as int;
          final msg = info[1];
          if (isBlocked(msg, uid)) {
            return;
          }
          final Map<String, dynamic> extra = jsonDecode(content['extra']);
          final name = user['base']['name'];
          BaseEmote? uemote;
          if (first[13] case Map<String, dynamic> map) {
            uemote = BaseEmote.fromJson(map);
          }
          final checkInfo = info[9];
          final liveExtra = LiveDanmaku(
            id: extra['id_str'],
            mid: uid,
            dmType: extra['dm_type'],
            ts: checkInfo['ts'],
            ct: checkInfo['ct'],
          );
          Owner? reply;
          final replyMid = extra['reply_mid'];
          if (replyMid != null && replyMid != 0) {
            reply = Owner(
              mid: replyMid,
              name: extra['reply_uname'],
            );
          }
          addDm(
            DanmakuMsg(
              name: name,
              text: msg,
              emots: (extra['emots'] as Map<String, dynamic>?)?.map(
                (k, v) => MapEntry(k, BaseEmote.fromJson(v)),
              ),
              uemote: uemote,
              extra: liveExtra,
              reply: reply,
              medalInfo: GlobalData().showMedal
                  ? UinfoMedal.lightMedal(user['medal'])
                  : null,
            ),
            DanmakuContentItem(
              msg,
              color: DanmakuOptions.blockColorful
                  ? Colors.white
                  : DmUtils.decimalToColor(extra['color']),
              type: DmUtils.getPosition(extra['mode']),
              // extra['send_from_me'] is invalid
              selfSend: isLogin && uid == mid,
              extra: liveExtra,
            ),
          );
          break;
        case 'SUPER_CHAT_MESSAGE' when showSuperChat:
          final item = SuperChatItem.fromJson(obj['data']);
          superChatMsg.insert(0, item);
          addDm(item);
          final player = plPlayerController;
          if (!enableFSSC ||
              player.isNativePip.value ||
              (Platform.isAndroid && AndroidHelper.isPipMode)) {
            return;
          }
          if (player.showDanmaku &&
              (player.isFullScreen.value || player.isDesktopPip)) {
            fsSC.value = item.copyWith(
              endTime: math.min(
                item.endTime,
                DateTime.now().millisecondsSinceEpoch ~/ 1000 + 10,
              ),
            );
          }
          break;
        // case 'SUPER_CHAT_MESSAGE_DELETE' when showSuperChat:
        //   if (obj['roomid'] == roomId) {
        //     final ids = obj['data']?['ids'] as List?;
        //     if (ids != null && ids.isNotEmpty) {
        //       if (superChatType == .valid) {
        //         superChatMsg.removeWhere((e) => ids.contains(e.id));
        //       } else {
        //         bool? refresh;
        //         for (final id in ids) {
        //           if (superChatMsg.firstWhereOrNull((e) => e.id == id)
        //               case final item?) {
        //             item.deleted = true;
        //             refresh ??= true;
        //           }
        //         }
        //         if (refresh ?? false) {
        //           superChatMsg.refresh();
        //         }
        //       }
        //     }
        //   }
        case 'WATCHED_CHANGE':
          watchedShow.value = obj['data']['text_large'];
          break;
        case 'ONLINE_RANK_COUNT':
          onlineCount.value = NumUtils.numFormat(obj['data']['count']);
          break;
        case 'ROOM_CHANGE':
          title.value = obj['data']['title'];
          break;
        case 'MESSAGEBOX_USER_MEDAL_CHANGE':
          // The socket belongs to heartbeat, which may be another user. Never
          // apply its payload as main's medal; query the main account instead.
          if (canManageFansMedal) {
            markFansMedalStale();
            unawaited(refreshCurrentFansMedal(invalidate: true));
          }
          break;
      }
    } catch (e, s) {
      if (kDebugMode) {
        Utils.reportError(e, s);
      }
    }
  }

  final RxInt likeClickTime = 0.obs;
  Timer? likeClickTimer;

  void cancelLikeTimer() {
    likeClickTimer?.cancel();
    likeClickTimer = null;
  }

  void toastNotLogin() {
    SmartDialog.showToast('账号未登录');
  }

  void onAtUser(DanmakuMsg item) {
    savedDanmaku = [
      RichTextItem.fromStart(
        '@${item.name} ',
        rawText: item.extra.mid.toString(),
        type: .at,
        id: item.extra.id.toString(),
      ),
    ];
    onSendDanmaku();
  }

  void onLikeTapDown([_]) {
    cancelLikeTimer();
    likeClickTime.value++;
  }

  void onLikeTapUp([_]) {
    likeClickTimer ??= Timer(
      const Duration(milliseconds: 800),
      onLike,
    );
  }

  Future<void> onLike([int? clickTime]) async {
    final count = clickTime ?? likeClickTime.value;
    if (!isLogin) {
      likeClickTime.value = 0;
      return;
    }
    final res = await LiveHttp.liveLikeReport(
      clickTime: count,
      roomId: roomId,
      uid: mid,
      anchorId: roomInfoH5.value?.roomInfo?.uid,
    );
    if (res.isSuccess) {
      SmartDialog.showToast('点赞成功');
    } else {
      res.toast();
    }
    likeClickTime.value = 0;
  }

  void onSendDanmaku([bool fromEmote = false]) {
    if (kReleaseMode && !isLogin) {
      toastNotLogin();
      return;
    }
    unawaited(refreshCurrentFansMedal());
    Get.key.currentState!.push(
      PublishRoute(
        barrierColor: Colors.transparent,
        pageBuilder: (context, animation, secondaryAnimation) {
          return Theme(
            data: ThemeUtils.darkTheme,
            child: LiveSendDmPanel(
              fromEmote: fromEmote,
              liveRoomController: this,
              items: savedDanmaku,
              autofocus: !fromEmote,
              onSave: (msg) {
                if (msg.isEmpty) {
                  savedDanmaku?.clear();
                  savedDanmaku = null;
                } else {
                  savedDanmaku = msg.toList();
                }
              },
            ),
          );
        },
        transitionDuration: fromEmote
            ? const Duration(milliseconds: 400)
            : PlatformUtils.isDesktop
            ? const Duration(milliseconds: 350)
            : const Duration(milliseconds: 500),
      ),
    );
  }

  void reportSC(SuperChatItem item) {
    if (!isLogin) {
      toastNotLogin();
      return;
    }
    autoWrapReportDialog(
      Get.context!,
      ban: false,
      ReportOptions.liveDanmakuReport,
      withContent: ReportOptions.liveDanmakuReportCheck,
      contentRequired: ReportOptions.liveDanmakuReportCheck,
      (reasonType, reasonDesc, banUid) {
        return LiveHttp.superChatReport(
          id: item.id,
          roomId: roomId,
          uid: item.uid,
          msg: item.message,
          reason: ReportOptions.liveDanmakuReport['']![reasonType]!,
          ts: item.ts,
          token: item.token,
        );
      },
    );
  }

  Future<void> refreshCurrentFansMedal({
    bool invalidate = false,
    bool autoWear = false,
  }) {
    if (!canManageFansMedal) return Future<void>.value();
    final target = medalTargetId;
    if (target == null) return Future<void>.value();
    if (invalidate) _currentMedalGeneration++;
    final generation = _currentMedalGeneration;
    if (_currentMedalRequest case final pending?) {
      if (!invalidate && !autoWear) return pending;
      return pending.then((_) {
        if (canManageFansMedal && generation == _currentMedalGeneration) {
          return refreshCurrentFansMedal(autoWear: autoWear);
        }
      });
    }
    final request = _fetchCurrentFansMedal(target, generation, autoWear);
    _currentMedalRequest = request;
    return request.whenComplete(() {
      if (identical(_currentMedalRequest, request)) _currentMedalRequest = null;
    });
  }

  Future<void> _fetchCurrentFansMedal(
    Object target,
    int generation,
    bool autoWear,
  ) async {
    final account = _fansMedalAccount!;
    final result = await LiveHttp.userMedalInfo(upId: target, account: account);
    if (!canManageFansMedal || generation != _currentMedalGeneration) return;
    if (result case Success(:final response)) {
      currentFansMedal.value = response.current;
      hasRoomFansMedal.value = response.hasMedal;
      if (autoWear && !_autoWearAttempted) {
        _autoWearAttempted = true;
        await _autoWearRoomMedal(response, account, generation);
      }
    }
  }

  Future<void> _autoWearRoomMedal(
    UserMedalInfo info,
    Account account,
    int generation,
  ) async {
    final roomMedal = info.roomMedal;
    final id = roomMedal?.id;
    final target = roomMedal?.ruid;
    if (!Pref.autoWearMedal ||
        !canManageFansMedal ||
        generation != _currentMedalGeneration ||
        FansMedalActions.isBusy ||
        fansMedalActing.value ||
        id == null ||
        id <= 0 ||
        target == null ||
        target <= 0 ||
        roomMedal?.ruid == info.wearing?.ruid) {
      return;
    }
    fansMedalActing.value = true;
    try {
      // Query and mutation are explicitly bound to the same main account.
      final result = await FansMedalActions.run(
        () => LiveHttp.fansMedalWear(
          medalId: id,
          targetId: target,
          account: account,
        ),
      );
      if (result.isSuccess && canManageFansMedal) {
        markFansMedalStale();
        // Queue behind this initialization request, without awaiting itself.
        unawaited(refreshCurrentFansMedal(invalidate: true));
      }
    } finally {
      if (!isClosed) fansMedalActing.value = false;
    }
  }

  Future<void> loadFansMedal({bool force = false}) async {
    if (!canManageFansMedal) return;
    if (fansMedalActing.value) return;
    if (_fansMedalRequest case final pending?) return pending;
    if (!force && !_fansMedalStale && fansMedalData.value != null) return;
    final targetId = medalTargetId;
    if (targetId == null) return;

    final request = _loadFansMedal(targetId);
    await _runFansMedalRequest(request);
  }

  Future<void> _loadFansMedal(Object targetId) async {
    final res = await LiveHttp.fansMedalPanel(
      roomId: roomId,
      targetId: targetId,
      account: _fansMedalAccount!,
    );
    if (!canManageFansMedal) return;
    if (res case Success(:final response)) {
      fansMedalData.value = response;
      _fansMedalPage = 1;
      _updateFansMedalHasMore(response);
      _updateWearingFansMedal(response);
      _fansMedalStale = false;
      fansMedalError.value = null;
    } else {
      fansMedalError.value = res.toString();
      if (fansMedalData.value != null) await res.toast();
    }
  }

  Future<void> _runFansMedalRequest(Future<void> request) async {
    _fansMedalRequest = request;
    fansMedalLoading.value = true;
    try {
      await request;
    } finally {
      if (identical(_fansMedalRequest, request)) {
        _fansMedalRequest = null;
        fansMedalLoading.value = false;
      }
    }
  }

  void _updateFansMedalHasMore(FansMedalPanelData data) {
    final itemCount =
        (data.specialList?.length ?? 0) + (data.list?.length ?? 0);
    final nextPage = data.nextPage;
    fansMedalHasMore.value =
        data.hasMore == true &&
        nextPage != null &&
        nextPage > _fansMedalPage &&
        nextPage <= 20 &&
        (data.totalNumber == null || itemCount < data.totalNumber!);
  }

  void _updateWearingFansMedal(FansMedalPanelData data) {
    FansMedalItem? wearing;
    for (final item in [...?data.specialList, ...?data.list]) {
      if (item.medal?.wearingStatus == 1) {
        wearing = item;
        break;
      }
    }
    wearingFansMedal.value = wearing;
  }

  void markFansMedalStale() {
    _fansMedalStale = true;
  }

  Future<void> loadMoreFansMedal() async {
    if (!canManageFansMedal) return;
    if (fansMedalActing.value) return;
    if (_fansMedalRequest != null) return;
    if (!fansMedalHasMore.value) return;
    final data = fansMedalData.value;
    final targetId = medalTargetId;
    final nextPage = data?.nextPage;
    if (data == null || targetId == null || nextPage == null) return;
    if (nextPage <= _fansMedalPage || nextPage > 20) {
      fansMedalHasMore.value = false;
      return;
    }

    final request = _loadMoreFansMedal(
      data: data,
      targetId: targetId,
      nextPage: nextPage,
    );
    await _runFansMedalRequest(request);
  }

  Future<void> _loadMoreFansMedal({
    required FansMedalPanelData data,
    required Object targetId,
    required int nextPage,
  }) async {
    final res = await LiveHttp.fansMedalPanel(
      roomId: roomId,
      targetId: targetId,
      page: nextPage,
      account: _fansMedalAccount!,
    );
    if (!canManageFansMedal) return;
    if (res case Success(:final response)) {
      final existingIds = <String>{
        for (final item in [...?data.specialList, ...?data.list])
          _fansMedalIdentity(item),
      };
      var addedCount = 0;

      List<FansMedalItem> appendUnique(
        List<FansMedalItem>? current,
        List<FansMedalItem>? incoming,
      ) {
        final result = [...?current];
        for (final item in incoming ?? const <FansMedalItem>[]) {
          if (existingIds.add(_fansMedalIdentity(item))) {
            result.add(item);
            addedCount++;
          }
        }
        return result;
      }

      data
        ..specialList = appendUnique(
          data.specialList,
          response.specialList,
        )
        ..list = appendUnique(data.list, response.list)
        ..totalNumber = response.totalNumber ?? data.totalNumber
        ..hasMore = response.hasMore
        ..nextPage = response.nextPage;
      _fansMedalPage = nextPage;
      if (addedCount == 0) {
        fansMedalHasMore.value = false;
      } else {
        _updateFansMedalHasMore(data);
      }
      fansMedalData.refresh();
    } else {
      await res.toast();
    }
  }

  String _fansMedalIdentity(FansMedalItem item) {
    final medal = item.medal;
    return '${medal?.medalId ?? ''}:${medal?.targetId ?? ''}:'
        '${medal?.medalName ?? ''}:${item.anchorName ?? ''}';
  }

  Object? _fansMedalActionTarget(FansMedalItem item) {
    // Older panel responses can omit target_id, so the current room owner is
    // retained as a compatibility fallback only.
    return item.medal?.targetId ?? item.uinfoMedal?.ruid ?? medalTargetId;
  }

  Future<bool> wearFansMedal(FansMedalItem item) async {
    if (!canManageFansMedal) return false;
    if (fansMedalActing.value || _fansMedalRequest != null) return false;
    final medalId = item.medal?.medalId ?? item.uinfoMedal?.id;
    final targetId = _fansMedalActionTarget(item);
    if (medalId == null || medalId <= 0 || targetId == null) return false;

    fansMedalActing.value = true;
    try {
      final res = await FansMedalActions.run(
        () => LiveHttp.fansMedalWear(
          medalId: medalId,
          targetId: targetId,
          account: _fansMedalAccount!,
        ),
      );
      if (!canManageFansMedal) return false;
      if (!res.isSuccess) {
        await res.toast();
        return false;
      }
      _applyFansMedalWearStatus(medalId, 1);
      wearingFansMedal.value = item;
      _fansMedalStale = true;
      await refreshCurrentFansMedal(invalidate: true);
      if (!canManageFansMedal) return false;
      if (currentFansMedal.value?.id case final displayedId?
          when displayedId != medalId) {
        SmartDialog.showToast('该直播间不支持展示其他粉丝牌');
        return true;
      }
      SmartDialog.showToast('已佩戴 ${item.medal?.medalName ?? ''}');
      return true;
    } finally {
      fansMedalActing.value = false;
    }
  }

  Future<bool> takeOffFansMedal(FansMedalItem item) async {
    if (!canManageFansMedal) return false;
    if (fansMedalActing.value || _fansMedalRequest != null) return false;
    final medalId = item.medal?.medalId ?? item.uinfoMedal?.id;
    final targetId = _fansMedalActionTarget(item);
    if (medalId == null || medalId <= 0 || targetId == null) return false;

    fansMedalActing.value = true;
    try {
      final res = await FansMedalActions.run(
        () => LiveHttp.fansMedalTakeOff(
          medalId: medalId,
          targetId: targetId,
          account: _fansMedalAccount!,
        ),
      );
      if (!canManageFansMedal) return false;
      if (!res.isSuccess) {
        await res.toast();
        return false;
      }
      _applyFansMedalWearStatus(medalId, 0);
      wearingFansMedal.value = null;
      _fansMedalStale = true;
      await refreshCurrentFansMedal(invalidate: true);
      if (!canManageFansMedal) return false;
      SmartDialog.showToast('已取消佩戴');
      return true;
    } finally {
      fansMedalActing.value = false;
    }
  }

  void toggleDanmaku() {
    final newValue = !plPlayerController.enableShowLiveDanmaku.value;
    plPlayerController.enableShowLiveDanmaku.value = newValue;
    if (!plPlayerController.tempPlayerConf) {
      GStorage.setting.put(SettingBoxKey.enableShowLiveDanmaku, newValue);
    }
  }

  void _applyFansMedalWearStatus(int medalId, int status) {
    final data = fansMedalData.value;
    if (data == null) return;
    for (final item in [...?data.specialList, ...?data.list]) {
      item.medal?.wearingStatus = item.medal?.medalId == medalId ? status : 0;
    }
    fansMedalData.refresh();
  }
}
