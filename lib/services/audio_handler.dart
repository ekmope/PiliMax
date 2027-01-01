import 'dart:io' show File, Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:get/get.dart';
import 'package:PiliMax/pages/video/introduction/ugc/controller.dart';
import 'package:PiliMax/pages/video/introduction/pgc/controller.dart';
import 'package:PiliMax/pages/video/introduction/local/controller.dart';
import 'package:PiliMax/pages/audio/controller.dart';
import 'package:PiliMax/pages/live_room/controller.dart';

import 'package:PiliMax/common/constants.dart';
import 'package:PiliMax/grpc/bilibili/app/listener/v1.pb.dart' show DetailItem;
import 'package:PiliMax/models_new/download/bili_download_entry_info.dart';
import 'package:PiliMax/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliMax/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliMax/models_new/video/video_detail/data.dart';
import 'package:PiliMax/models_new/video/video_detail/page.dart';
import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/play_status.dart';
import 'package:PiliMax/pilimax/services/crash/native_crash_bridge.dart';
import 'package:PiliMax/pilimax/services/route_restore_service.dart';
import 'package:PiliMax/utils/cache_manager.dart';
import 'package:PiliMax/utils/android/bindings.g.dart';
import 'package:PiliMax/utils/image_utils.dart';
import 'package:PiliMax/utils/path_utils.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/device_utils.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_service_mpris/audio_service_mpris.dart';
import 'package:audio_service_platform_interface/audio_service_platform_interface.dart';
import 'package:audio_service_platform_interface/method_channel_audio_service.dart';
import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:jni/jni.dart' show JStringExtension;
import 'package:path/path.dart' as path;

final _liveRecoveryStates = Expando<bool>();

class _AndroidAudioService extends MethodChannelAudioService {
  static const _stateChannel = MethodChannel(
    'com.ryanheise.audio_service.handler.methods',
  );

  @override
  Future<void> setState(SetStateRequest request) async {
    if (_liveRecoveryStates[request.state.updateTime] != true) {
      return super.setState(request);
    }
    await _stateChannel.invokeMethod<void>('setState', <String, dynamic>{
      'state': <String, dynamic>{
        ...request.state.toMap(),
        'pilimaxKeepForegroundDuringRecovery': true,
      },
    });
  }
}

Future<VideoPlayerServiceHandler> initAudioService() {
  if (Platform.isAndroid) {
    AudioServicePlatform.instance = _AndroidAudioService();
  }
  if (Platform.isLinux) {
    AudioServiceMpris.init(
      dBusName: 'com.PiliMax.audio',
      identity: Constants.appName,
      desktopEntry: 'com.PiliMax.android',
      canGoNext: true,
      canGoPrevious: true,
      canPlay: true,
      canPause: true,
      canControl: true,
    );
  }
  return AudioService.init(
    builder: VideoPlayerServiceHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.PiliMax.android.audio',
      androidNotificationChannelName: 'Audio Service ${Constants.appName}',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      fastForwardInterval: Duration(seconds: 10),
      rewindInterval: Duration(seconds: 10),
      androidNotificationChannelDescription: 'Media notification channel',
      androidNotificationIcon: 'drawable/ic_notification_icon',
    ),
  );
}

class VideoPlayerServiceHandler extends BaseAudioHandler with SeekHandler {
  static final List<MediaItem> _item = [];

  VideoPlayerServiceHandler() {
    if (Platform.isAndroid && DeviceUtils.sdkInt >= 36) {
      final manufacturer = AndroidHelper.manufacturer();
      if (manufacturer != null &&
          manufacturer.toDartString(releaseOriginal: true).toLowerCase() ==
              'vivo') {
        androidPlaybackInfo.add(
          RemoteAndroidPlaybackInfo(
            volumeControlType: .fixed,
            maxVolume: 100,
            volume: 50,
          ),
        );
      }
    }
    _recordSessionDiagnostics();
  }
  bool _enableBackgroundPlay = Pref.enableBackgroundPlay;
  String _mediaKind = 'none';
  String _lastClearReason = 'none';
  Map<String, Object?>? _lastDiagnosticState;
  Map<String, Object?>? _livePlaybackContext;
  bool _liveMetadataFallback = false;

  bool get enableBackgroundPlay => _enableBackgroundPlay;

  set enableBackgroundPlay(bool value) {
    if (_enableBackgroundPlay == value) return;
    _enableBackgroundPlay = value;
    if (!value) endLiveRecovery();
    _recordSessionDiagnostics();
  }

  void _recordSessionDiagnostics() {
    final state = playbackState.value;
    final snapshot = <String, Object?>{
      'enabled': enableBackgroundPlay,
      'playing': state.playing,
      'buffering': state.processingState == AudioProcessingState.buffering,
      'hasMediaItem': mediaItem.value != null,
      'hasOwner': currentHeroTag != null,
      'status': state.processingState.name,
      'clearReason': _lastClearReason,
      'mediaKind': _mediaKind,
      ...?_livePlaybackContext,
      if (_mediaKind == 'live') 'metadataFallback': _liveMetadataFallback,
    };
    final previous = _lastDiagnosticState;
    if (previous != null &&
        snapshot.entries.every((entry) => previous[entry.key] == entry.value)) {
      return;
    }
    _lastDiagnosticState = snapshot;
    NativeCrashBridge.recordPlaybackState(snapshot);
  }

  bool Function()? isPlaying;
  Future<void>? Function()? onPlay;
  Future<void>? Function()? onPause;
  Future<void>? Function(Duration position)? onSeek;
  Future<void>? Function()? onSkipToNext;
  Future<void>? Function()? onSkipToPrevious;
  bool Function()? hasEpisodes;
  String? currentHeroTag;

  @override
  Future<void> onTaskRemoved() async {
    await RouteRestoreService.handleTaskRemoved();
    await super.onTaskRemoved();
  }

  void _clearCallbacks() {
    isPlaying = null;
    onPlay = null;
    onPause = null;
    onSeek = null;
    onSkipToNext = null;
    onSkipToPrevious = null;
    hasEpisodes = null;
  }

  void _emitIdleState() {
    if (playbackState.value.processingState == AudioProcessingState.idle) {
      playbackState.add(
        PlaybackState(
          processingState: AudioProcessingState.completed,
          playing: false,
        ),
      );
    }
    playbackState.add(
      PlaybackState(processingState: AudioProcessingState.idle, playing: false),
    );
  }

  void _clearCurrentSession({
    bool clearItems = true,
    String reason = 'clear',
  }) {
    if (!mediaItem.isClosed) {
      mediaItem.add(null);
    }
    if (clearItems) {
      _item.clear();
    }
    currentHeroTag = null;
    _mediaKind = 'none';
    _livePlaybackContext = null;
    _lastClearReason = reason;
    _clearCallbacks();
    _emitIdleState();
    _recordSessionDiagnostics();
  }

  @override
  Future<void> skipToNext() async {
    if (onSkipToNext != null) {
      await onSkipToNext?.call();
      return;
    }
    final playOwner = PlPlayerController.playOwner;
    if (playOwner != null && playOwner.type == null) return;
    if (currentHeroTag == null) return;
    // 优先匹配 AudioController（听视频模式）
    try {
      final ctr = Get.find<AudioController>(tag: currentHeroTag!);
      if (ctr.playNext(nextPart: true)) return;
    } catch (_) {}
    // 直接尝试 find，不检查 isRegistered
    try {
      final ctr = Get.find<UgcIntroController>(tag: currentHeroTag!);
      if (ctr.nextPlay()) return;
    } catch (_) {}
    try {
      final ctr = Get.find<PgcIntroController>(tag: currentHeroTag!);
      if (ctr.nextPlay()) return;
    } catch (_) {}
    try {
      final ctr = Get.find<LocalIntroController>(tag: currentHeroTag!);
      if (ctr.nextPlay()) return;
    } catch (_) {}
  }

  @override
  Future<void> skipToPrevious() async {
    if (onSkipToPrevious != null) {
      await onSkipToPrevious?.call();
      return;
    }
    final playOwner = PlPlayerController.playOwner;
    if (playOwner != null && playOwner.type == null) return;
    if (currentHeroTag == null) return;
    // 优先匹配 AudioController（听视频模式）
    try {
      final ctr = Get.find<AudioController>(tag: currentHeroTag!);
      if (ctr.playPrev()) return;
    } catch (_) {}
    // 直接尝试 find，不检查 isRegistered
    try {
      final ctr = Get.find<UgcIntroController>(tag: currentHeroTag!);
      if (ctr.prevPlay()) return;
    } catch (_) {}
    try {
      final ctr = Get.find<PgcIntroController>(tag: currentHeroTag!);
      if (ctr.prevPlay()) return;
    } catch (_) {}
    try {
      final ctr = Get.find<LocalIntroController>(tag: currentHeroTag!);
      if (ctr.prevPlay()) return;
    } catch (_) {}
  }

  @override
  Future<void> play() {
    return onPlay?.call() ??
        PlPlayerController.playIfExists() ??
        Future.syncValue(null);
  }

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    try {
      final tag = PlPlayerController.playOwner?.tag;
      if (tag == null) return null;
      final controller = Get.find<LiveRoomController>(tag: tag);
      switch (name) {
        case 'ACTION_DM':
          controller.toggleDanmaku();
        case 'ACTION_REFRESH':
          await controller.queryLiveUrl();
        default:
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<void> pause() {
    return onPause?.call() ?? PlPlayerController.pauseIfExists();
    // player.pause();
  }

  @override
  Future<void> seek(Duration position) {
    if (!enableBackgroundPlay ||
        mediaItem.value == null ||
        mediaItem.value!.isLive == true ||
        _mediaKind == 'live') {
      return Future<void>.value();
    }
    playbackState.add(playbackState.value.copyWith(updatePosition: position));
    return (onSeek?.call(position) ??
        PlPlayerController.seekToIfExists(position, isSeek: false));
    // await player.seekTo(position);
  }

  void setMediaItem(MediaItem newMediaItem, {String mediaKind = 'video'}) {
    if (!enableBackgroundPlay) return;
    // if (kDebugMode) {
    //   debugPrint("此时调用栈为：");
    //   debugPrint(newMediaItem);
    //   debugPrint(newMediaItem.title);
    //   debugPrint(StackTrace.current.toString());
    // }
    if (!mediaItem.isClosed) {
      mediaItem.add(newMediaItem);
      _mediaKind = mediaKind;
      _lastClearReason = 'none';
      _recordSessionDiagnostics();
    }
  }

  bool _hasEpisodes() {
    final callback = hasEpisodes;
    if (callback != null) return callback();
    if (currentHeroTag == null) return false;
    // 优先匹配 AudioController（听视频模式）
    try {
      final ctr = Get.find<AudioController>(tag: currentHeroTag!);
      return ctr.playlist != null && ctr.playlist!.isNotEmpty;
    } catch (_) {}
    try {
      final ctr = Get.find<UgcIntroController>(tag: currentHeroTag!);
      final videoDetail = ctr.videoDetail.value;
      final isSeason = videoDetail.ugcSeason != null;
      final isPart = videoDetail.pages != null && videoDetail.pages!.length > 1;
      final isPlayAll = ctr.videoDetailCtr.isPlayAll;
      return isSeason || isPart || isPlayAll;
    } catch (_) {}
    try {
      Get.find<PgcIntroController>(tag: currentHeroTag!);
      return true;
    } catch (_) {}
    try {
      final ctr = Get.find<LocalIntroController>(tag: currentHeroTag!);
      return ctr.list.length > 1;
    } catch (_) {}
    return false;
  }

  void setPlaybackState(
    PlayerStatus status,
    bool isBuffering,
    bool isLive, {
    bool keepForegroundDuringRecovery = false,
  }) {
    if (!enableBackgroundPlay || _item.isEmpty) {
      return;
    }

    final AudioProcessingState processingState;
    if (status.isCompleted) {
      processingState = AudioProcessingState.completed;
    } else if (isBuffering) {
      processingState = AudioProcessingState.buffering;
    } else {
      processingState = AudioProcessingState.ready;
    }

    final playing = status.isPlaying;

    final hasEpisodes = _hasEpisodes();

    final controls = <MediaControl>[
      if (!isLive && hasEpisodes) MediaControl.skipToPrevious,
      if (isLive)
        _refresh
      else
        MediaControl.rewind.copyWith(
          androidIcon: 'drawable/ic_player_rewind_10s',
        ),
      if (playing)
        MediaControl.pause.copyWith(androidIcon: 'drawable/ic_player_pause')
      else
        MediaControl.play.copyWith(androidIcon: 'drawable/ic_player_play'),
      if (isLive)
        _danmaku
      else
        MediaControl.fastForward.copyWith(
          androidIcon: 'drawable/ic_player_fast_forward_10s',
        ),
      if (!isLive && hasEpisodes) MediaControl.skipToNext,
    ];

    int playPauseIndex = controls.indexWhere(
      (c) => c.action == MediaAction.play || c.action == MediaAction.pause,
    );
    List<int> compactIndices;
    if (controls.length >= 3) {
      if (playPauseIndex > 0 && playPauseIndex < controls.length - 1) {
        compactIndices = [
          playPauseIndex - 1,
          playPauseIndex,
          playPauseIndex + 1,
        ];
      } else {
        compactIndices = [0, 1, 2];
      }
    } else {
      compactIndices = List.generate(controls.length, (i) => i);
    }

    _publishState(
      playbackState.value.copyWith(
        processingState: isBuffering
            ? AudioProcessingState.buffering
            : processingState,
        controls: controls,
        androidCompactActionIndices: compactIndices,
        playing: playing,
        systemActions: {
          if (!isLive) MediaAction.seek,
          if (!isLive && hasEpisodes) MediaAction.skipToPrevious,
          if (!isLive) MediaAction.rewind,
          if (!isLive) MediaAction.fastForward,
          if (!isLive && hasEpisodes) MediaAction.skipToNext,
        },
      ),
      keepForegroundDuringRecovery: keepForegroundDuringRecovery,
    );
    _recordSessionDiagnostics();
    if (Platform.isAndroid &&
        (AndroidHelper.isPipMode ||
            PlPlayerController.instance?.isAutoEnterPip == true)) {
      AndroidHelper.updatePipActions(
        PlatformDispatcher.instance.engineId!,
        isLive,
        playing,
      );
    }
  }

  void _publishState(
    PlaybackState state, {
    bool keepForegroundDuringRecovery = false,
  }) {
    if (Platform.isAndroid && keepForegroundDuringRecovery) {
      // audio_service preserves updateTime identity when mapping state to its
      // platform message. Keep this Android flag on that specific emission.
      _liveRecoveryStates[state.updateTime] = true;
    }
    playbackState.add(state);
  }

  void endLiveRecovery() {
    if (_liveRecoveryStates[playbackState.value.updateTime] != true) return;
    _publishState(playbackState.value.copyWith());
    final context = _livePlaybackContext;
    if (context != null) context['isRecovering'] = false;
    _recordSessionDiagnostics();
  }

  void onStatusChange(
    PlayerStatus status,
    bool isBuffering,
    isLive, {
    bool keepForegroundDuringRecovery = false,
    Map<String, Object?>? livePlaybackContext,
  }) {
    _livePlaybackContext = isLive ? livePlaybackContext : null;
    if (!enableBackgroundPlay || _item.isEmpty) {
      _recordSessionDiagnostics();
      return;
    }
    setPlaybackState(
      status,
      isBuffering,
      isLive,
      keepForegroundDuringRecovery: keepForegroundDuringRecovery,
    );
  }

  Uri _artworkUri(String? cover) {
    var url = ImageUtils.safeThumbnailUrl(cover);
    // Windows SMTC is rendered by the shell process, which may not have a
    // WebP codec installed. Bilibili's image service can transcode this form
    // to JPEG without changing the artwork on other platforms.
    if (Platform.isWindows && url.contains('@') && url.endsWith('.webp')) {
      url = '${url.substring(0, url.length - '.webp'.length)}.jpg';
    }
    return Uri.parse(url);
  }

  void registerLiveMediaItem(
    int roomId,
    String heroTag, {
    RoomInfoH5Data? roomInfo,
    String fallbackTitle = '',
  }) {
    if (!enableBackgroundPlay || mediaItem.isClosed) return;
    final id = '$roomId$heroTag';
    _liveMetadataFallback = roomInfo == null;
    final roomTitle = roomInfo?.roomInfo?.title;
    final title = roomTitle != null && roomTitle.isNotEmpty
        ? roomTitle
        : fallbackTitle.isNotEmpty
        ? fallbackTitle
        : '直播间 $roomId';
    final artist = roomInfo?.anchorInfo?.baseInfo?.uname;
    final cover = roomInfo?.roomInfo?.cover;
    final artUri = cover == null || cover.isEmpty ? null : _artworkUri(cover);
    final current = mediaItem.value;
    if (currentHeroTag == heroTag &&
        _mediaKind == 'live' &&
        current != null &&
        current.id == id &&
        current.title == title &&
        current.artist == artist &&
        current.artUri == artUri) {
      _recordSessionDiagnostics();
      return;
    }
    final item = MediaItem(
      id: id,
      title: title,
      artist: artist,
      artUri: artUri,
      isLive: true,
    );
    currentHeroTag = heroTag;
    _item
      ..removeWhere((item) => item.id == id || item.id.endsWith(heroTag))
      ..add(item);
    setMediaItem(item, mediaKind: 'live');
  }

  void onVideoDetailChange(
    dynamic data,
    int cid,
    String herotag, {
    String? artist,
    String? cover,
    bool offlineAudio = false,
  }) {
    if (!enableBackgroundPlay) return;
    // if (kDebugMode) {
    //   debugPrint('当前调用栈为：');
    //   debugPrint(StackTrace.current);
    // }
    if (data == null) return;

    late final id = '$cid$herotag';
    final MediaItem mediaItem;
    switch (data) {
      case VideoDetailData(:final pages):
        if (pages != null && pages.length > 1) {
          final current = pages.firstWhereOrNull((e) => e.cid == cid);
          mediaItem = MediaItem(
            id: id,
            title: current?.part ?? '',
            artist: data.owner?.name,
            duration: Duration(seconds: current?.duration ?? 0),
            artUri: _artworkUri(data.pic),
          );
        } else {
          mediaItem = MediaItem(
            id: id,
            title: data.title ?? '',
            artist: data.owner?.name,
            duration: Duration(seconds: data.duration ?? 0),
            artUri: _artworkUri(data.pic),
          );
        }
      case EpisodeItem():
        mediaItem = MediaItem(
          id: id,
          title: data.showTitle ?? data.longTitle ?? data.title ?? '',
          artist: artist,
          duration: data.from == 'pugv'
              ? Duration(seconds: data.duration ?? 0)
              : Duration(milliseconds: data.duration ?? 0),
          artUri: _artworkUri(data.cover),
        );
      case RoomInfoH5Data():
        registerLiveMediaItem(cid, herotag, roomInfo: data);
        return;
      case Part():
        mediaItem = MediaItem(
          id: id,
          title: data.part ?? '',
          artist: artist,
          duration: Duration(seconds: data.duration ?? 0),
          artUri: _artworkUri(cover),
        );
      case DetailItem(:final arc):
        mediaItem = MediaItem(
          id: id,
          title: arc.title,
          artist: data.owner.name,
          duration: Duration(seconds: arc.duration.toInt()),
          artUri: _artworkUri(arc.cover),
        );
      case BiliDownloadEntryInfo():
        final coverFile = File(
          path.join(data.entryDirPath, PathUtils.coverName),
        );
        final localCoverPath = coverFile.existsSync()
            ? coverFile.absolute.path
            : null;
        final uri = localCoverPath == null
            ? (offlineAudio ? null : _artworkUri(data.cover))
            : Uri.file(localCoverPath);
        mediaItem = MediaItem(
          id: id,
          title: data.showTitle,
          artist: data.ownerName,
          duration: Duration(milliseconds: data.totalTimeMilli),
          artUri: uri,
          extras: localCoverPath == null
              ? null
              : <String, dynamic>{'artCacheFile': localCoverPath},
        );
      default:
        return;
    }
    currentHeroTag = herotag;
    _item
      ..removeWhere((item) => item.id == id || item.id.endsWith(herotag))
      ..add(mediaItem);
    setMediaItem(
      mediaItem,
      mediaKind: offlineAudio || data is DetailItem ? 'audio' : 'video',
    );
  }

  Future<void> onAudioDetailChangeInBackground(
    DetailItem data,
    int cid,
    String herotag, {
    bool Function()? isCurrent,
  }) async {
    if (!enableBackgroundPlay) return;
    if (isCurrent?.call() == false) return;

    final artUri = await _cachedArtworkUri(data.arc.cover);
    if (!enableBackgroundPlay || isCurrent?.call() == false) return;

    final id = '$cid$herotag';
    final item = MediaItem(
      id: id,
      title: data.arc.title,
      artist: data.owner.name,
      duration: Duration(seconds: data.arc.duration.toInt()),
      artUri: artUri,
      extras: artUri?.scheme == 'file'
          ? <String, dynamic>{'artCacheFile': artUri!.toFilePath()}
          : null,
    );
    currentHeroTag = herotag;
    _item
      ..removeWhere((item) => item.id == id || item.id.endsWith(herotag))
      ..add(item);
    setMediaItem(item, mediaKind: 'audio');
    _refreshPlaybackState();
  }

  Future<Uri?> _cachedArtworkUri(String? cover) async {
    final sourceUrl = ImageUtils.safeThumbnailUrl(cover);
    if (sourceUrl.isEmpty) return null;
    final uri = _artworkUri(cover);
    if (uri.scheme == 'file' || uri.scheme == 'content') return uri;
    try {
      // Use the same URL as artUri so Windows does not reuse a cached WebP
      // after the SMTC-safe JPEG conversion above.
      final fileInfo = await CacheManager.manager.getFileFromCache(
        uri.toString(),
      );
      return fileInfo?.file.absolute.uri ?? uri;
    } catch (_) {
      return uri;
    }
  }

  void _refreshPlaybackState() {
    if (!enableBackgroundPlay || playbackState.isClosed) return;
    if (!playbackState.hasValue) return;
    playbackState.add(playbackState.value);
  }

  void onVideoDetailDispose(String herotag) {
    _item.removeWhere((item) => item.id.endsWith(herotag));
    if (currentHeroTag != herotag) {
      if (_item.isEmpty && currentHeroTag == null && mediaItem.value != null) {
        _clearCurrentSession(reason: 'last_page_disposed');
      }
      return;
    }
    _clearCurrentSession(clearItems: false, reason: 'owner_disposed');
  }

  void clearIfNeeded() {
    if (!enableBackgroundPlay) return;
    if (_item.isEmpty) _clearCurrentSession(reason: 'no_items');
  }

  void clear() {
    if (!enableBackgroundPlay) return;
    _clearCurrentSession();
  }

  void forceClear({String reason = 'forced'}) =>
      _clearCurrentSession(reason: reason);

  void onSpeedChange(double speed) {
    if (!enableBackgroundPlay ||
        _item.isEmpty ||
        !speed.isFinite ||
        speed <= 0) {
      return;
    }
    if (playbackState.value.speed == speed) return;
    final state = playbackState.value;
    _publishState(
      state.copyWith(
        speed: speed,
        updatePosition: state.position,
      ),
      keepForegroundDuringRecovery:
          _liveRecoveryStates[state.updateTime] == true,
    );
  }

  void onPositionChange(Duration position, {double? speed}) {
    if (!enableBackgroundPlay || _item.isEmpty) {
      return;
    }

    final state = playbackState.value;
    _publishState(
      state.copyWith(
        updatePosition: position,
        speed: speed != null && speed.isFinite && speed > 0
            ? speed
            : playbackState.value.speed,
      ),
      keepForegroundDuringRecovery:
          _liveRecoveryStates[state.updateTime] == true,
    );
  }
}

const _refresh = MediaControl(
  androidIcon: 'drawable/ic_player_refresh',
  label: 'Refresh',
  action: MediaAction.custom,
  customAction: CustomMediaAction(name: 'ACTION_REFRESH'),
);

const _danmaku = MediaControl(
  androidIcon: 'drawable/ic_state_danmaku',
  label: 'Danmaku',
  action: MediaAction.custom,
  customAction: CustomMediaAction(name: 'ACTION_DM'),
);
