import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Directory, File;

import 'package:PiliMax/grpc/dm.dart';
import 'package:PiliMax/http/download.dart';
import 'package:PiliMax/pilimax/http/download_source.dart';
import 'package:PiliMax/pilimax/forks/http/init.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/sponsor_block.dart';
import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/models/common/video/base_quality.dart';
import 'package:PiliMax/models/common/video/video_type.dart';
import 'package:PiliMax/models/video/play/url.dart' show PlayUrlModel, Volume;
import 'package:PiliMax/models_new/download/bili_download_entry_info.dart';
import 'package:PiliMax/models_new/download/bili_download_media_file_info.dart';
import 'package:PiliMax/pilimax/models_new/download/playback_meta.dart';
import 'package:PiliMax/models_new/pgc/pgc_info_model/episode.dart' as pgc;
import 'package:PiliMax/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliMax/models_new/sponsor_block/segment_item.dart';
import 'package:PiliMax/models_new/video/video_detail/data.dart';
import 'package:PiliMax/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliMax/models_new/video/video_detail/page.dart';
import 'package:PiliMax/models_new/video/video_play_info/data.dart';
import 'package:PiliMax/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliMax/pilimax/services/download/playback_files.dart';
import 'package:PiliMax/pilimax/forks/services/download/download_manager.dart';
import 'package:PiliMax/utils/cache_manager.dart';
import 'package:PiliMax/utils/danmaku_utils.dart';
import 'package:PiliMax/utils/extension/file_ext.dart';
import 'package:PiliMax/utils/extension/string_ext.dart';
import 'package:PiliMax/utils/id_utils.dart';
import 'package:PiliMax/pilimax/utils/log_redactor.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/utils/path_utils.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart'
    show kDebugMode, debugPrint, ValueChanged, VoidCallback, protected;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;
import 'package:synchronized/synchronized.dart';

// ref https://github.com/10miaomiao/bilimiao2/blob/master/bilimiao-download/src/main/java/cn/a10miaomiao/bilimiao/download/DownloadService.kt

enum DownloadMetadataUpdateResult { updated, unavailable, failed, removed }

class DownloadService extends GetxService {
  static const _entryFile = 'entry.json';
  static const _indexFile = 'index.json';
  static const _maxDanmakuConcurrency = 4;

  final _lock = Lock();
  final _metadataUpdateLock = Lock();
  final _invalidatedMetadataEntries = Expando<bool>();

  final flagNotifier = SetNotifier();
  final completedEntryNotifier = <ValueChanged<BiliDownloadEntryInfo>>{};
  final waitDownloadQueue = RxList<BiliDownloadEntryInfo>();
  final downloadList = <BiliDownloadEntryInfo>[];
  final _activeTasks = <int, _ActiveDownloadTask>{};
  final _connectivity = Connectivity();

  int? _curCid;
  int? get curCid => _curCid;
  final curDownload = Rxn<BiliDownloadEntryInfo>();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  List<ConnectivityResult>? _connectivityResults;
  bool _schedulerPaused = false;

  int get _downloadTaskLimit => Pref.downloadTaskCount;

  List<BiliDownloadEntryInfo> get activeDownloads =>
      _activeTasks.values.map((task) => task.entry).toList(growable: false);

  int get activeCount => _activeTasks.length;

  bool isActive(BiliDownloadEntryInfo entry) =>
      _activeTasks.containsKey(entry.cid);

  bool isActiveCid(int cid) => _activeTasks.containsKey(cid);

  BiliDownloadEntryInfo? activeEntry(int cid) => _activeTasks[cid]?.entry;

  bool isEntryDownloading(BiliDownloadEntryInfo entry) =>
      _activeTasks[entry.cid]?.entry.status.isDownloading == true;

  late Future<void> waitForInitialization;

  @override
  void onInit() {
    super.onInit();
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      _onConnectivityChanged,
    );
    initDownloadList();
  }

  @override
  void onClose() {
    _connectivitySubscription?.cancel();
    super.onClose();
  }

  void initDownloadList() {
    waitForInitialization = _readDownloadList();
  }

  void _syncCurDownload() {
    final entry = _activeTasks.isEmpty ? null : _activeTasks.values.first.entry;
    _curCid = entry?.cid;
    if (curDownload.value?.cid == entry?.cid) {
      curDownload.refresh();
    } else {
      curDownload.value = entry;
    }
  }

  void _refreshDownloadState({bool refreshFlag = false}) {
    _syncCurDownload();
    waitDownloadQueue.refresh();
    if (refreshFlag) {
      flagNotifier.refresh();
    }
  }

  void _updateEntryStatus(BiliDownloadEntryInfo entry, DownloadStatus status) {
    entry.status = status;
    _refreshDownloadState();
  }

  bool _isCurrentTask(_ActiveDownloadTask task) =>
      identical(_activeTasks[task.entry.cid], task);

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    _connectivityResults = results;
    if (_isNetworkAllowed(results)) {
      unawaited(_lock.synchronized(_scheduleDownloadsLocked));
    }
  }

  bool _isNetworkAllowed(List<ConnectivityResult> results) {
    if (!Pref.disableMobileDownload) {
      return true;
    }
    if (results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet)) {
      return true;
    }
    return !results.contains(ConnectivityResult.mobile) &&
        !results.contains(ConnectivityResult.none);
  }

  Future<bool> _canStartNewDownload({required bool isManual}) async {
    if (!Pref.disableMobileDownload) {
      return true;
    }
    final results =
        _connectivityResults ?? await _connectivity.checkConnectivity();
    _connectivityResults = results;
    final allowed = _isNetworkAllowed(results);
    if (!allowed && isManual) {
      SmartDialog.showToast('已禁止移动流量下载');
    }
    return allowed;
  }

  BiliDownloadEntryInfo? _nextWaitingEntry() {
    for (final entry in waitDownloadQueue) {
      if (!_activeTasks.containsKey(entry.cid) &&
          entry.status == DownloadStatus.wait) {
        return entry;
      }
    }
    return null;
  }

  Future<void> _scheduleDownloadsLocked() async {
    if (_schedulerPaused) {
      _refreshDownloadState();
      return;
    }

    while (_activeTasks.length < _downloadTaskLimit) {
      final entry = _nextWaitingEntry();
      if (entry == null) {
        break;
      }
      final started = await _startEntryLocked(entry, isManual: false);
      if (!started) {
        break;
      }
    }

    _refreshDownloadState();
  }

  Future<bool> _startEntryLocked(
    BiliDownloadEntryInfo entry, {
    required bool isManual,
  }) async {
    if (_activeTasks.containsKey(entry.cid)) {
      return true;
    }
    if (!await _canStartNewDownload(isManual: isManual)) {
      return false;
    }

    entry.status = DownloadStatus.wait;
    final task = _ActiveDownloadTask(entry: entry, isManual: isManual);
    _activeTasks[entry.cid] = task;
    _refreshDownloadState();
    unawaited(_startDownload(task));
    return true;
  }

  Future<void> _releaseTaskLocked(
    _ActiveDownloadTask task, {
    required bool scheduleNext,
  }) async {
    if (!_isCurrentTask(task)) {
      return;
    }
    _activeTasks.remove(task.entry.cid);
    _refreshDownloadState();
    if (scheduleNext) {
      await _scheduleDownloadsLocked();
    }
  }

  Future<void> _failTask(
    _ActiveDownloadTask task,
    DownloadStatus status,
  ) async {
    await _lock.synchronized(() async {
      if (!_isCurrentTask(task)) {
        return;
      }
      task.entry.status = status;
      await _updateBiliDownloadEntryJson(task.entry);
      await _releaseTaskLocked(task, scheduleNext: true);
    });
  }

  bool get _isDownloadTaskLimitReached =>
      _activeTasks.length >= _downloadTaskLimit;

  bool _isFailedStatus(DownloadStatus status) => switch (status) {
    DownloadStatus.failDownload ||
    DownloadStatus.failDownloadAudio ||
    DownloadStatus.failDanmaku ||
    DownloadStatus.failPlayUrl => true,
    DownloadStatus.noAudioFile => true,
    _ => false,
  };

  bool _shouldQueueBeforeStart(BiliDownloadEntryInfo entry) =>
      entry.status == DownloadStatus.pause || _isFailedStatus(entry.status);

  void _ensureInWaitQueue(BiliDownloadEntryInfo entry) {
    if (!waitDownloadQueue.contains(entry)) {
      waitDownloadQueue.add(entry);
    }
  }

  Future<void> _markEntryWaitingLocked(BiliDownloadEntryInfo entry) async {
    _ensureInWaitQueue(entry);
    if (entry.status != DownloadStatus.wait) {
      entry.status = DownloadStatus.wait;
      await _updateBiliDownloadEntryJson(entry);
    }
    _refreshDownloadState();
  }

  Future<void> _pauseTaskLocked(
    _ActiveDownloadTask task, {
    required bool isDelete,
    DownloadStatus status = DownloadStatus.pause,
  }) async {
    if (!isDelete) {
      task.interruptedStatus = status;
    }
    _activeTasks.remove(task.entry.cid);
    await task.cancel(isDelete: isDelete);
    if (!isDelete) {
      task.entry.status = status;
      await _updateBiliDownloadEntryJson(task.entry);
    }
    _refreshDownloadState();
  }

  _ActiveDownloadTask? _findYieldableActiveTask() {
    for (final task in _activeTasks.values) {
      if (!task.isManual) {
        return task;
      }
    }
    if (_activeTasks.isEmpty) {
      return null;
    }
    return _activeTasks.values.first;
  }

  Future<bool> _restoreInterruptedTaskStatus(
    _ActiveDownloadTask task,
  ) => _lock.synchronized(() async {
    if (_invalidatedMetadataEntries[task.entry] == true) return true;
    final activeTask = _activeTasks[task.entry.cid];
    if (identical(activeTask, task)) {
      return false;
    }
    if (activeTask != null) {
      return true;
    }
    final status = task.interruptedStatus;
    if (status != null && task.entry.status != status) {
      task.entry.status = status;
      await _updateBiliDownloadEntryJson(task.entry);
      _refreshDownloadState();
    }
    return true;
  });

  Future<void> _readDownloadList() async {
    downloadList.clear();
    final downloadDir = Directory(await _getDownloadPath());
    await for (final dir in downloadDir.list()) {
      if (dir is Directory) {
        downloadList.addAll(await _readDownloadDirectory(dir));
      }
    }
    downloadList.sort((a, b) => b.timeUpdateStamp.compareTo(a.timeUpdateStamp));
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<List<BiliDownloadEntryInfo>> _readDownloadDirectory(
    Directory pageDir,
  ) async {
    final result = <BiliDownloadEntryInfo>[];

    if (!pageDir.existsSync()) {
      return result;
    }

    await for (final entryDir in pageDir.list()) {
      if (entryDir is Directory) {
        final entryFile = File(path.join(entryDir.path, _entryFile));
        if (entryFile.existsSync()) {
          try {
            final entryJson = await entryFile.readAsString();
            final entry = BiliDownloadEntryInfo.fromJson(jsonDecode(entryJson))
              ..pageDirPath = pageDir.path
              ..entryDirPath = entryDir.path;
            if (entry.isCompleted) {
              result.add(entry);
            } else {
              waitDownloadQueue.add(entry..status = DownloadStatus.wait);
            }
          } catch (_) {}
        }
      }
    }

    return result;
  }

  void downloadVideo({
    required Part page,
    VideoDetailData? videoDetail,
    ugc.EpisodeItem? videoArc,
    required VideoQuality videoQuality,
    AudioQuality? audioQuality,
    bool audioOnly = false,
    String? autoFolderTitle,
    String? autoFolderSourceKey,
    int? autoFolderIndex,
    SeasonInfo? seasonInfo,
  }) {
    final cid = page.cid!;
    if (downloadList.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    if (waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    final pageData = PageInfo(
      cid: cid,
      page: page.page!,
      from: page.from,
      part: page.part,
      vid: page.vid,
      hasAlias: false,
      tid: 0,
      width: 0,
      height: 0,
      rotate: 0,
      downloadTitle: '视频已缓存完成',
      downloadSubtitle: videoDetail?.title ?? videoArc!.title,
    );
    final currentTime = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final entry = BiliDownloadEntryInfo(
      cachePlayInfo: Pref.cachePlayInfo,
      mediaType: 2,
      hasDashAudio: false,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: videoDetail?.title ?? videoArc!.title!,
      typeTag: videoQuality.code.toString(),
      cover: (videoDetail?.pic ?? videoArc!.cover!).http2https,
      preferedVideoQuality: videoQuality.code,
      preferedAudioQuality: audioQuality?.code,
      audioOnly: audioOnly,
      audioQualityPithyDescription: audioQuality?.desc,
      qualityPithyDescription: videoQuality.desc,
      guessedTotalBytes: 0,
      totalTimeMilli: (page.duration ?? 0) * 1000,
      danmakuCount:
          videoDetail?.stat?.danmaku ?? videoArc?.arc?.stat?.danmaku ?? 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      avid: videoDetail?.aid ?? videoArc!.aid!,
      spid: 0,
      seasonId: null,
      ep: null,
      source: null,
      bvid: videoDetail?.bvid ?? videoArc!.bvid!,
      ownerId: videoDetail?.owner?.mid ?? videoArc?.arc?.author?.mid,
      ownerName: videoDetail?.owner?.name ?? videoArc?.arc?.author?.name,
      pageData: pageData,
      autoFolderTitle: autoFolderTitle,
      autoFolderSourceKey: autoFolderSourceKey,
      autoFolderIndex: autoFolderIndex,
      seasonInfo: seasonInfo,
    );
    _createDownload(entry);
  }

  void downloadBangumi({
    required int index,
    required PgcInfoModel pgcItem,
    required pgc.EpisodeItem episode,
    required VideoQuality quality,
    AudioQuality? audioQuality,
    bool audioOnly = false,
  }) {
    final cid = episode.cid!;
    if (downloadList.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    if (waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    final currentTime = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final source = SourceInfo(avId: episode.aid!, cid: cid);
    final ep = EpInfo(
      avId: source.avId,
      page: index,
      danmaku: source.cid,
      cover: episode.cover!,
      episodeId: episode.id!,
      index: episode.title!,
      indexTitle: episode.longTitle ?? '',
      showTitle: episode.showTitle,
      from: episode.from ?? 'bangumi',
      seasonType: pgcItem.type ?? (episode.from == 'pugv' ? -1 : 0),
      width: 0,
      height: 0,
      rotate: 0,
      link: episode.link ?? '',
      bvid: episode.bvid ?? IdUtils.av2bv(source.avId),
      sortIndex: index,
    );
    final entry = BiliDownloadEntryInfo(
      cachePlayInfo: Pref.cachePlayInfo,
      mediaType: 2,
      hasDashAudio: false,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: pgcItem.seasonTitle ?? pgcItem.title ?? '',
      typeTag: quality.code.toString(),
      cover: episode.cover!,
      preferedVideoQuality: quality.code,
      preferedAudioQuality: audioQuality?.code,
      audioOnly: audioOnly,
      audioQualityPithyDescription: audioQuality?.desc,
      qualityPithyDescription: quality.desc,
      guessedTotalBytes: 0,
      totalTimeMilli:
          (episode.duration ?? 0) *
          (episode.from == 'pugv' ? 1000 : 1), // pgc millisec,, pugv sec
      danmakuCount: pgcItem.stat?.danmaku ?? 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      spid: 0,
      seasonId: pgcItem.seasonId!.toString(),
      bvid: episode.bvid ?? IdUtils.av2bv(source.avId),
      avid: source.avId,
      ep: ep,
      source: source,
      ownerId: pgcItem.upInfo?.mid,
      ownerName: pgcItem.upInfo?.uname,
      pageData: null,
    );
    _createDownload(entry);
  }

  Future<void> downloadByIdentifiers({
    required int cid,
    required String bvid,
    required int totalTimeMilli,
    int? aid,
    String? title,
    String? cover,
    int? ownerId,
    String? ownerName,
    VideoQuality? quality,
  }) async {
    if (downloadList.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    if (waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }

    final avid = aid ?? IdUtils.bv2av(bvid);
    final preferQ = quality ?? VideoQuality.fromCode(Pref.defaultVideoQa);
    final currentTime = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final entry = BiliDownloadEntryInfo(
      cachePlayInfo: Pref.cachePlayInfo,
      mediaType: 2,
      hasDashAudio: true,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: title ?? bvid,
      typeTag: preferQ.code.toString(),
      cover: cover ?? '',
      preferedVideoQuality: preferQ.code,
      qualityPithyDescription: preferQ.desc,
      guessedTotalBytes: 0,
      totalTimeMilli: totalTimeMilli,
      danmakuCount: 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      avid: avid,
      spid: 0,
      seasonId: null,
      ep: null,
      source: null,
      bvid: bvid,
      ownerId: ownerId,
      ownerName: ownerName,
      pageData: PageInfo(
        cid: cid,
        page: 1,
        from: null,
        part: null,
        vid: null,
        hasAlias: false,
        tid: 0,
        width: 0,
        height: 0,
        rotate: 0,
        downloadTitle: '视频已缓存完成',
        downloadSubtitle: title ?? bvid,
      ),
    );
    await _createDownload(entry);
  }

  Future<void> _createDownload(
    BiliDownloadEntryInfo entry,
  ) => _lock.synchronized(() async {
    // A replacement must not recreate a path while its old generation is being
    // deleted or a completed entry is still committing its metadata.
    if (downloadList.any((other) => other.cid == entry.cid) ||
        waitDownloadQueue.any((other) => other.cid == entry.cid) ||
        _activeTasks.containsKey(entry.cid)) {
      return;
    }
    final entryDir = await _getDownloadEntryDir(entry);
    final entryJsonFile = File(path.join(entryDir.path, _entryFile));
    await entryJsonFile.writeAsString(jsonEncode(entry.toJson()));
    entry
      ..pageDirPath = entryDir.parent.path
      ..entryDirPath = entryDir.path
      ..status = DownloadStatus.wait;
    waitDownloadQueue.add(entry);
    _schedulerPaused = false;
    await _scheduleDownloadsLocked();
  });

  Future<Directory> _getDownloadEntryDir(BiliDownloadEntryInfo entry) async {
    late final String dirName;
    late final String pageDirName;
    if (entry.ep case final ep?) {
      dirName = 's_${entry.seasonId}';
      pageDirName = ep.episodeId.toString();
    } else if (entry.pageData case final page?) {
      dirName = entry.avid.toString();
      pageDirName = 'c_${page.cid}';
    }
    final pageDir = Directory(
      path.join(await _getDownloadPath(), dirName, pageDirName),
    );
    if (!pageDir.existsSync()) {
      await pageDir.create(recursive: true);
    }
    return pageDir;
  }

  static Future<String> _getDownloadPath() async {
    final dir = Directory(downloadPath);
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  Future<void> startDownload(BiliDownloadEntryInfo entry) {
    return _lock.synchronized(() async {
      _schedulerPaused = false;
      if (_activeTasks.containsKey(entry.cid)) {
        return;
      }

      if (_isDownloadTaskLimitReached) {
        final task = _findYieldableActiveTask();
        if (task == null) {
          SmartDialog.showToast('当前缓存任务已满');
          return;
        }
        await _pauseTaskLocked(
          task,
          isDelete: false,
          status: DownloadStatus.wait,
        );
      }

      _ensureInWaitQueue(entry);
      final started = await _startEntryLocked(entry, isManual: true);
      if (started) {
        await _scheduleDownloadsLocked();
      }
    });
  }

  Future<void> toggleDownload(BiliDownloadEntryInfo entry) {
    return _lock.synchronized(() async {
      final task = _activeTasks[entry.cid];
      if (task != null) {
        await _pauseTaskLocked(task, isDelete: false);
        await _scheduleDownloadsLocked();
        return;
      }

      if (_shouldQueueBeforeStart(entry) && _isDownloadTaskLimitReached) {
        await _markEntryWaitingLocked(entry);
        return;
      }

      _schedulerPaused = false;
      if (_isDownloadTaskLimitReached) {
        final task = _findYieldableActiveTask();
        if (task == null) {
          return;
        }
        await _pauseTaskLocked(
          task,
          isDelete: false,
          status: DownloadStatus.wait,
        );
      }

      _ensureInWaitQueue(entry);
      final started = await _startEntryLocked(entry, isManual: true);
      if (started) {
        await _scheduleDownloadsLocked();
      }
    });
  }

  Future<void> startAllDownloads() {
    return _lock.synchronized(() async {
      _schedulerPaused = false;
      var hasWaitingEntry = false;
      for (final entry in waitDownloadQueue) {
        if (_activeTasks.containsKey(entry.cid) || entry.isCompleted) {
          continue;
        }
        if (entry.status == DownloadStatus.wait) {
          hasWaitingEntry = true;
          continue;
        }
        if (_shouldQueueBeforeStart(entry)) {
          entry.status = DownloadStatus.wait;
          await _updateBiliDownloadEntryJson(entry);
          hasWaitingEntry = true;
        }
      }
      if (hasWaitingEntry) {
        await _scheduleDownloadsLocked();
      } else {
        _refreshDownloadState();
      }
    });
  }

  Future<void> pauseAllDownloads() {
    return _lock.synchronized(() async {
      _schedulerPaused = true;
      final tasks = _activeTasks.values.toList();
      for (final task in tasks) {
        await _pauseTaskLocked(task, isDelete: false);
      }
      for (final entry in waitDownloadQueue) {
        if (entry.isCompleted ||
            _activeTasks.containsKey(entry.cid) ||
            entry.status != DownloadStatus.wait) {
          continue;
        }
        entry.status = DownloadStatus.pause;
        await _updateBiliDownloadEntryJson(entry);
      }
      _refreshDownloadState();
    });
  }

  Future<bool> downloadDanmaku({
    required BiliDownloadEntryInfo entry,
    bool isUpdate = false,
    bool Function()? shouldUpdateStatus,
  }) {
    Future<bool> update() => _downloadDanmaku(
      entry: entry,
      isUpdate: isUpdate,
      shouldUpdateStatus: shouldUpdateStatus,
    );
    if (!isUpdate) return update();
    return _metadataUpdateLock.synchronized(() {
      if (!_canUpdateCompletedMetadata(entry)) return false;
      return update();
    });
  }

  Future<bool> _downloadDanmaku({
    required BiliDownloadEntryInfo entry,
    required bool isUpdate,
    bool Function()? shouldUpdateStatus,
  }) async {
    if (entry.pageData?.cid == null && entry.source?.cid == null) return false;
    final danmakuFile = File(
      path.join(entry.entryDirPath, PathUtils.danmakuName),
    );
    if (isUpdate || !danmakuFile.existsSync()) {
      try {
        if (!isUpdate && (shouldUpdateStatus?.call() ?? true)) {
          _updateEntryStatus(entry, DownloadStatus.getDanmaku);
        }
        final bytes = await fetchDanmakuBytes(entry);
        return await _lock.synchronized(() async {
          if (isUpdate
              ? !_canUpdateCompletedMetadata(entry)
              : _invalidatedMetadataEntries[entry] == true ||
                    !(shouldUpdateStatus?.call() ?? true)) {
            return false;
          }
          await danmakuFile.writeAsBytes(bytes);
          return true;
        });
      } catch (e) {
        if (!isUpdate && (shouldUpdateStatus?.call() ?? true)) {
          _updateEntryStatus(entry, DownloadStatus.failDanmaku);
        }
        if (kDebugMode) SmartDialog.showToast(e.toString());
        return false;
      }
    }
    return true;
  }

  @protected
  Future<List<int>> fetchDanmakuBytes(BiliDownloadEntryInfo entry) async {
    final cid = entry.pageData?.cid ?? entry.source!.cid;
    final seg = (entry.totalTimeMilli / DmUtils.segLength).ceil();
    if (seg <= 0) throw StateError('Invalid danmaku segment count: $seg');
    final danmaku = (await DmGrpc.dmSegMobile(cid: cid, segmentIndex: 1)).data;
    for (var start = 2; start <= seg; start += _maxDanmakuConcurrency) {
      final end = start + _maxDanmakuConcurrency - 1;
      final responses = await Future.wait([
        for (var index = start; index <= seg && index <= end; index++)
          DmGrpc.dmSegMobile(cid: cid, segmentIndex: index),
      ]);
      for (final response in responses) {
        danmaku.elems.addAll(response.data.elems);
      }
    }
    return danmaku.writeToBuffer();
  }

  @protected
  Future<LoadingState<PlayInfoData>> fetchCachePlayInfo(
    BiliDownloadEntryInfo entry,
  ) => VideoHttp.playInfo(
    bvid: entry.bvid,
    cid: entry.cid,
    seasonId: entry.seasonId,
    epId: entry.ep?.episodeId,
  );

  @protected
  Future<List<Subtitle>?> fetchFallbackSubtitles(
    BiliDownloadEntryInfo entry,
  ) async {
    if (Accounts.heartbeat.isLogin) return null;
    final result = await DmGrpc.dmView(entry.avid, entry.cid);
    return DmGrpc.dmViewToSubtitle(result.dataOrNull);
  }

  @protected
  Future<String?> fetchVtt(Subtitle subtitle) async {
    final url = subtitle.subtitleUrl;
    if (url == null || url.isEmpty) return null;
    return VideoHttp.getSubtitles(url);
  }

  Future<DownloadMetadataUpdateResult> updatePlayInfo(
    BiliDownloadEntryInfo entry, {
    bool Function()? cancelled,
  }) => _updateCompletedMetadata(
    entry,
    () => _refreshPlayInfo(
      entry,
      current: () =>
          cancelled?.call() != true && _canUpdateCompletedMetadata(entry),
    ),
  );

  @protected
  Future<void> cacheTaskPlayInfo(
    BiliDownloadEntryInfo entry, {
    required bool Function() current,
  }) async {
    if (!entry.cachePlayInfo) return;
    try {
      await _refreshPlayInfo(
        entry,
        current: () => current() && _invalidatedMetadataEntries[entry] != true,
        initial: true,
      );
    } catch (error, stack) {
      // A caption service outage should never invalidate the media itself.
      _reportHandledFailure('DownloadService.cachePlayInfo', error, stack);
    }
  }

  Future<DownloadMetadataUpdateResult> _refreshPlayInfo(
    BiliDownloadEntryInfo entry, {
    required bool Function() current,
    bool initial = false,
  }) async {
    final account = Accounts.heartbeat;
    final mid = account.mid;
    bool valid() =>
        current() &&
        identical(Accounts.heartbeat, account) &&
        account.mid == mid;
    if (!valid()) return .removed;
    final res = await fetchCachePlayInfo(entry);
    if (!valid()) return .removed;
    if (res is! Success<PlayInfoData>) return .failed;
    final response = res.response;
    final points = response.viewPoints;
    DownloadPlaybackChapters? chapters;
    if (points != null && points.isNotEmpty && points.first.type == 2) {
      if (points.any(
        (p) => p.to == null || (p.from ?? 0) < 0 || p.to! <= (p.from ?? 0),
      )) {
        return .failed;
      }
      chapters = DownloadPlaybackChapters(
        fetchedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        items: [
          for (final item in points)
            DownloadPlaybackChapter(
              type: item.type,
              fromMs: item.from == null ? null : item.from! * 1000,
              toMs: item.to! * 1000,
              content: item.content,
              imgUrl: item.imgUrl,
            ),
        ],
      );
    }
    final tracks = <Subtitle, String>{};
    var subtitles = response.subtitle?.subtitles;
    if (subtitles == null || subtitles.isEmpty) {
      try {
        subtitles = await fetchFallbackSubtitles(entry);
      } catch (_) {
        if (chapters == null) return .failed;
      }
    }
    final allowPartial =
        initial &&
        !File(
          path.join(
            entry.entryDirPath,
            PathUtils.subtitlesDirName,
            PathUtils.subtitleIndexName,
          ),
        ).existsSync();
    for (final sub in subtitles ?? const <Subtitle>[]) {
      if (!valid()) return .removed;
      String? text;
      try {
        text = await fetchVtt(sub);
      } catch (_) {
        if (!allowPartial) return .failed;
      }
      if (!DownloadPlaybackFiles.validVtt(text)) {
        if (allowPartial) continue;
        return .failed;
      }
      tracks[sub] = text!;
    }
    if (!valid()) return .removed;
    if (tracks.isEmpty && chapters == null) return .unavailable;
    return _lock.synchronized(() async {
      if (!valid()) return DownloadMetadataUpdateResult.removed;
      final written = await DownloadPlaybackFiles.replace(
        root: entry.entryDirPath,
        current: valid,
        tracks: tracks,
        chapters: chapters,
      );
      if (!written) return DownloadMetadataUpdateResult.removed;
      if (!initial) flagNotifier.refresh();
      return DownloadMetadataUpdateResult.updated;
    });
  }

  Future<bool> _downloadCover({required BiliDownloadEntryInfo entry}) async {
    try {
      final filePath = path.join(entry.entryDirPath, PathUtils.coverName);
      if (File(filePath).existsSync()) {
        return true;
      }
      final file = (await CacheManager.manager.getFileFromCache(
        entry.cover,
      ))?.file;
      if (file != null) {
        await file.copy(filePath);
      } else {
        await Request.dio.download(entry.cover, filePath);
      }
      return true;
    } catch (error, stackTrace) {
      _reportHandledFailure(
        'DownloadService.copyCover',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<DownloadPlaybackSkipSegments?> _querySponsorBlockSegments({
    required BiliDownloadEntryInfo entry,
    required int fetchedAt,
  }) async {
    try {
      final res = await SponsorBlock.getSkipSegmentsCached(
        bvid: entry.bvid,
        cid: entry.cid,
      );
      switch (res) {
        case Success(:final response) when response.isNotEmpty:
          return DownloadPlaybackSkipSegments(
            fetchedAt: fetchedAt,
            items: response
                .map(DownloadPlaybackSkipSegment.fromSegmentItemModel)
                .toList(),
          );
        case Error(:final code) when code != 404:
          if (kDebugMode) {
            debugPrint(
              LogRedactor.redactText('download sponsorblock failed: $res'),
            );
          }
        default:
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          LogRedactor.redactText('download sponsorblock exception: $e'),
        );
      }
    }
    return null;
  }

  Future<void> _writePlaybackMeta({
    required BiliDownloadEntryInfo entry,
    List<SegmentItemModel>? clipInfoList,
    required bool Function() isCurrent,
  }) async {
    try {
      final fetchedAt = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final sponsor = await _querySponsorBlockSegments(
        entry: entry,
        fetchedAt: fetchedAt,
      );
      if (sponsor == null && (clipInfoList == null || clipInfoList.isEmpty)) {
        return;
      }
      final file = File(
        path.join(entry.entryDirPath, PathUtils.playbackMetaName),
      );
      await _lock.synchronized(() async {
        if (!isCurrent() || _invalidatedMetadataEntries[entry] == true) return;
        // A resumed job may already have chapters, even with caching now off.
        final json = file.existsSync()
            ? jsonDecode(await file.readAsString()) as Map<String, dynamic>
            : <String, dynamic>{'version': 1};
        if (sponsor != null) json['sponsor_block'] = sponsor.toJson();
        if (clipInfoList != null && clipInfoList.isNotEmpty) {
          json['clip_info'] = DownloadPlaybackSkipSegments(
            fetchedAt: fetchedAt,
            items: clipInfoList
                .map(DownloadPlaybackSkipSegment.fromSegmentItemModel)
                .toList(),
          ).toJson();
        }
        await file.writeAsString(jsonEncode(json));
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          LogRedactor.redactText('write playback meta failed: $e'),
        );
      }
    }
  }

  bool _canUpdateCompletedMetadata(BiliDownloadEntryInfo entry) =>
      entry.isCompleted &&
      _invalidatedMetadataEntries[entry] != true &&
      !_activeTasks.containsKey(entry.cid) &&
      downloadList.any((item) => identical(item, entry)) &&
      Directory(entry.entryDirPath).existsSync();

  Future<DownloadMetadataUpdateResult> _updateCompletedMetadata(
    BiliDownloadEntryInfo entry,
    Future<DownloadMetadataUpdateResult> Function() update,
  ) => _metadataUpdateLock.synchronized(() async {
    if (!_canUpdateCompletedMetadata(entry)) {
      return DownloadMetadataUpdateResult.removed;
    }
    try {
      return await update();
    } catch (error, stackTrace) {
      _reportHandledFailure(
        'DownloadService.updateMetadata',
        error,
        stackTrace,
      );
      return DownloadMetadataUpdateResult.failed;
    }
  });

  Future<DownloadMetadataUpdateResult> _commitCompletedMetadata(
    BiliDownloadEntryInfo entry, {
    Volume? volume,
    SeasonInfo? seasonInfo,
    List<SegmentItemModel>? clipInfo,
    List<SegmentItemModel>? sponsorBlock,
  }) => _lock.synchronized(() async {
    if (!_canUpdateCompletedMetadata(entry)) {
      return DownloadMetadataUpdateResult.removed;
    }
    if (volume == null &&
        seasonInfo == null &&
        clipInfo == null &&
        sponsorBlock == null) {
      return DownloadMetadataUpdateResult.unavailable;
    }

    // Read before changing anything: a malformed snapshot must not erase the
    // other metadata sources when only one source is being refreshed.
    final metaFile = File(
      path.join(entry.entryDirPath, PathUtils.playbackMetaName),
    );
    DownloadPlaybackMeta? meta;
    if (clipInfo != null || sponsorBlock != null) {
      meta = metaFile.existsSync()
          ? DownloadPlaybackMeta.fromJson(
              (jsonDecode(await metaFile.readAsString()) as Map)
                  .cast<String, dynamic>(),
            )
          : const DownloadPlaybackMeta();
      meta = meta.withSkipSegments(
        fetchedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        sponsorBlock: sponsorBlock,
        clipInfo: clipInfo,
      );
    }
    if (!_canUpdateCompletedMetadata(entry)) {
      return DownloadMetadataUpdateResult.removed;
    }
    final previousVolume = entry.volume;
    final previousSeasonInfo = entry.seasonInfo;
    var entryPersisted = false;
    try {
      if (volume != null) entry.volume = volume;
      if (seasonInfo != null) entry.seasonInfo = seasonInfo;
      if (volume != null || seasonInfo != null) {
        await _updateBiliDownloadEntryJson(entry);
        entryPersisted = true;
      }
      if (!_canUpdateCompletedMetadata(entry)) {
        return DownloadMetadataUpdateResult.removed;
      }
      if (meta != null) await metaFile.writeAsString(jsonEncode(meta.toJson()));
      flagNotifier.refresh();
      return DownloadMetadataUpdateResult.updated;
    } catch (_) {
      if (!entryPersisted) {
        entry
          ..volume = previousVolume
          ..seasonInfo = previousSeasonInfo;
      }
      rethrow;
    } finally {
      if (entryPersisted) flagNotifier.refresh();
    }
  });

  Future<DownloadMetadataUpdateResult> updateVolume(
    BiliDownloadEntryInfo entry,
  ) => _updateCompletedMetadata(entry, () => _updatePlayUrlMetadata(entry));

  Future<DownloadMetadataUpdateResult> _updatePlayUrlMetadata(
    BiliDownloadEntryInfo entry,
  ) async {
    final res = await fetchPlayUrlMetadata(entry);
    if (res case Success(:final response)) {
      return _commitCompletedMetadata(
        entry,
        volume: response.volume,
        // Keep chapters and SponsorBlock separate from official PGC clips.
        clipInfo: entry.ep == null ? null : response.clipInfoList,
      );
    }
    return DownloadMetadataUpdateResult.failed;
  }

  @protected
  Future<LoadingState<PlayUrlModel>> fetchPlayUrlMetadata(
    BiliDownloadEntryInfo entry,
  ) {
    final ep = entry.ep;
    return VideoHttp.videoUrl(
      avid: entry.avid,
      bvid: entry.bvid,
      cid: entry.cid,
      seasonId: entry.seasonId,
      epid: ep?.episodeId,
      qn: entry.preferedVideoQuality,
      tryLook: false,
      videoType: switch (ep?.from) {
        'pugv' => VideoType.pugv,
        != null => VideoType.pgc,
        _ => VideoType.ugc,
      },
      voiceBalance: true,
    );
  }

  Future<DownloadMetadataUpdateResult> updateSegments(
    BiliDownloadEntryInfo entry,
  ) => _updateCompletedMetadata(entry, () async {
    if (entry.ep != null) return _updatePlayUrlMetadata(entry);
    final res = await SponsorBlock.getSkipSegmentsCached(
      bvid: entry.bvid,
      cid: entry.cid,
      forceRefresh: true,
    );
    if (res case Success(:final response)) {
      return _commitCompletedMetadata(entry, sponsorBlock: response);
    }
    if (res case Error(code: 404)) {
      return _commitCompletedMetadata(entry, sponsorBlock: const []);
    }
    return DownloadMetadataUpdateResult.failed;
  });

  Future<DownloadMetadataUpdateResult> updateSeasonInfo(
    BiliDownloadEntryInfo entry,
  ) => _updateCompletedMetadata(entry, () async {
    if (entry.ep != null) return DownloadMetadataUpdateResult.unavailable;
    final res = await VideoHttp.videoIntro(bvid: entry.bvid);
    if (res case Success(:final response)) {
      var index = 0;
      final sections = response.ugcSeason?.sections;
      if (sections == null) return DownloadMetadataUpdateResult.unavailable;
      for (final section in sections) {
        for (final episode in section.episodes ?? const <ugc.EpisodeItem>[]) {
          if (episode.bvid == entry.bvid) {
            // This compatibility field deliberately does not alter the
            // user's folder title, order, associations or autoFolder fields.
            return _commitCompletedMetadata(
              entry,
              seasonInfo: response.seasonInfo(index),
            );
          }
          index++;
        }
      }
      return DownloadMetadataUpdateResult.unavailable;
    }
    return DownloadMetadataUpdateResult.failed;
  });

  Future<void> _startDownload(_ActiveDownloadTask task) async {
    final entry = task.entry;
    try {
      final hasDanmaku =
          entry.audioOnly ||
          await downloadDanmaku(
            entry: entry,
            shouldUpdateStatus: () => _isCurrentTask(task),
          );
      if (await _restoreInterruptedTaskStatus(task)) {
        return;
      }
      if (!hasDanmaku) {
        await _failTask(task, DownloadStatus.failDanmaku);
        return;
      }

      _updateEntryStatus(entry, DownloadStatus.getPlayUrl);

      final qaBefore = entry.preferedVideoQuality;
      final downloadResult = await DownloadHttp.getVideoUrl(
        entry: entry,
        ep: entry.ep,
        source: entry.source,
        pageData: entry.pageData,
      );
      if (await _restoreInterruptedTaskStatus(task)) {
        return;
      }
      final persisted = await _lock.synchronized(() async {
        if (!_isCurrentTask(task) ||
            _invalidatedMetadataEntries[entry] == true) {
          return false;
        }
        entry.volume = downloadResult.volume;
        // Also persist progressive downloads before slow metadata IO.
        await _updateBiliDownloadEntryJson(entry);
        return true;
      });
      if (!persisted) return;
      if (await _restoreInterruptedTaskStatus(task)) return;
      if (qaBefore != entry.preferedVideoQuality) _refreshDownloadState();
      final mediaFileInfo = downloadResult.mediaFileInfo;

      final videoDir = Directory(path.join(entry.entryDirPath, entry.typeTag));
      if (!videoDir.existsSync()) {
        await videoDir.create(recursive: true);
      }

      final mediaJsonFile = File(path.join(videoDir.path, _indexFile));
      await Future.wait([
        mediaJsonFile.writeAsString(jsonEncode(mediaFileInfo.toJson())),
        _downloadCover(entry: entry),
        cacheTaskPlayInfo(entry, current: () => _isCurrentTask(task)),
        _writePlaybackMeta(
          entry: entry,
          clipInfoList: downloadResult.clipInfoList,
          isCurrent: () => _isCurrentTask(task),
        ),
      ]);

      if (await _restoreInterruptedTaskStatus(task)) {
        return;
      }

      switch (mediaFileInfo) {
        case Type1 mediaFileInfo:
          if (mediaFileInfo.segmentList.isEmpty) {
            throw const DownloadSourceException(
              'Progressive media contains no segment',
            );
          }
          final first = mediaFileInfo.segmentList.first;
          task.videoManager = DownloadManager(
            url: first.url,
            path: path.join(videoDir.path, PathUtils.videoNameType1),
            onReceiveProgress: (progress, total) =>
                _onReceive(task, progress, total),
            onDone: ([error]) => _onDone(task, error),
          );
          break;
        case Type2 mediaFileInfo:
          if (mediaFileInfo.video.isEmpty) {
            throw const DownloadSourceException(
              'DASH media contains no video stream',
            );
          }
          final first = mediaFileInfo.video.first;
          task.videoManager = DownloadManager(
            url: first.baseUrl,
            path: path.join(videoDir.path, PathUtils.videoNameType2),
            onReceiveProgress: (progress, total) =>
                _onReceive(task, progress, total),
            onDone: ([error]) => _onDone(task, error),
          );
          final audio = mediaFileInfo.audio;
          if (audio != null && audio.isNotEmpty) {
            task.audioManager = DownloadManager(
              url: audio.first.baseUrl,
              path: path.join(videoDir.path, PathUtils.audioNameType2),
              onReceiveProgress: null,
              onDone: ([error]) => _onAudioDone(task, error),
            );
          }
          if (!entry.audioOnly) {
            entry.pageData
              ?..width = first.width
              ..height = first.height;
            entry.ep
              ?..width = first.width
              ..height = first.height;
          }
          await _lock.synchronized(() async {
            if (_isCurrentTask(task) &&
                _invalidatedMetadataEntries[entry] != true) {
              await _updateBiliDownloadEntryJson(entry);
            }
          });
          break;
        default:
          break;
      }
    } on DownloadSourceException catch (e) {
      if (await _restoreInterruptedTaskStatus(task)) {
        return;
      }
      await _failTask(task, DownloadStatus.failPlayUrl);
      if (kDebugMode) {
        debugPrint('invalid download source: $e');
      }
    } catch (e) {
      if (await _restoreInterruptedTaskStatus(task)) {
        return;
      }
      await _failTask(
        task,
        e is DownloadStatus ? e : DownloadStatus.failPlayUrl,
      );
      if (kDebugMode) {
        debugPrint(LogRedactor.redactText('get download url error: $e'));
      }
    }
  }

  Future<void> _updateBiliDownloadEntryJson(
    BiliDownloadEntryInfo entry,
  ) async {
    final entryJsonFile = File(path.join(entry.entryDirPath, _entryFile));
    try {
      await entryJsonFile.writeAsString(jsonEncode(entry.toJson()));
    } catch (error, stackTrace) {
      _reportHandledFailure(
        'DownloadService.persistEntry',
        error,
        stackTrace,
      );
      rethrow;
    }
  }

  static void _reportHandledFailure(
    String operation,
    Object error,
    StackTrace stackTrace,
  ) {
    try {
      Utils.reportError(
        StateError('$operation failed (${error.runtimeType})'),
        stackTrace,
        operation,
      );
    } catch (_) {
      // Error reporting must not replace the original download failure.
    }
  }

  void _onReceive(_ActiveDownloadTask task, int progress, int total) {
    if (!_isCurrentTask(task)) {
      return;
    }
    final entry = task.entry;
    if (progress == 0 && total != 0) {
      unawaited(
        _lock
            .synchronized(() async {
              if (_isCurrentTask(task) &&
                  _invalidatedMetadataEntries[entry] != true) {
                await _updateBiliDownloadEntryJson(entry..totalBytes = total);
              }
            })
            .catchError((_) {}),
      );
    }
    entry
      ..downloadedBytes = progress
      ..status = DownloadStatus.downloading;
    _refreshDownloadState();
  }

  void _onDone(_ActiveDownloadTask task, [Object? error]) {
    unawaited(_handleVideoDone(task, error));
  }

  void _onAudioDone(_ActiveDownloadTask task, [Object? error]) {
    unawaited(_handleAudioDone(task, error));
  }

  Future<void> _handleVideoDone(_ActiveDownloadTask task, Object? error) async {
    await _lock.synchronized(() async {
      if (!_isCurrentTask(task)) {
        return;
      }

      if (error != null) {
        final status = task.videoManager?.status ?? DownloadStatus.pause;
        task.entry.status = status;
        if (status == DownloadStatus.failDownload) {
          await task.audioManager?.cancel(isDelete: false);
          await _updateBiliDownloadEntryJson(task.entry);
          await _releaseTaskLocked(task, scheduleNext: true);
        } else {
          _refreshDownloadState();
        }
        return;
      }

      final status = switch (task.audioManager?.status) {
        DownloadStatus.downloading => DownloadStatus.audioDownloading,
        DownloadStatus.failDownload => DownloadStatus.failDownloadAudio,
        _ => task.videoManager?.status ?? DownloadStatus.pause,
      };
      task.entry
        ..status = status
        ..downloadedBytes = task.entry.totalBytes;
      if (status == DownloadStatus.completed) {
        await _completeDownloadLocked(task);
      } else if (status == DownloadStatus.failDownload ||
          status == DownloadStatus.failDownloadAudio) {
        await _updateBiliDownloadEntryJson(task.entry);
        await _releaseTaskLocked(task, scheduleNext: true);
      } else {
        await _updateBiliDownloadEntryJson(task.entry);
        _refreshDownloadState();
      }
    });
  }

  Future<void> _handleAudioDone(_ActiveDownloadTask task, Object? error) async {
    await _lock.synchronized(() async {
      if (!_isCurrentTask(task) ||
          task.videoManager?.status != DownloadStatus.completed) {
        return;
      }
      if (error == null) {
        await _completeDownloadLocked(task);
      } else {
        final status = task.audioManager?.status ?? DownloadStatus.pause;
        task.entry.status = status == DownloadStatus.failDownload
            ? DownloadStatus.failDownloadAudio
            : status;
        if (task.entry.status == DownloadStatus.failDownloadAudio) {
          await _updateBiliDownloadEntryJson(task.entry);
          await _releaseTaskLocked(task, scheduleNext: true);
        } else {
          _refreshDownloadState();
        }
      }
    });
  }

  Future<void> _completeDownloadLocked(_ActiveDownloadTask task) async {
    if (!_isCurrentTask(task)) {
      return;
    }
    final entry = task.entry;
    entry
      ..downloadedBytes = entry.totalBytes
      ..isCompleted = true;
    await _updateBiliDownloadEntryJson(entry);
    waitDownloadQueue.remove(entry);
    downloadList.insert(0, entry);
    completedEntryNotifier.notify(entry);
    await _releaseTaskLocked(task, scheduleNext: true);
    flagNotifier.refresh();
  }

  void nextDownload() {
    unawaited(_lock.synchronized(_scheduleDownloadsLocked));
  }

  Future<void> deleteDownload({
    required BiliDownloadEntryInfo entry,
    bool removeList = false,
    bool removeQueue = false,
    bool refresh = true,
    bool downloadNext = true,
  }) async {
    _invalidatedMetadataEntries[entry] = true;
    await _lock.synchronized(() async {
      final known = downloadList.followedBy(waitDownloadQueue);
      if (known.any(
        (other) =>
            !identical(other, entry) &&
            path.equals(other.entryDirPath, entry.entryDirPath),
      )) {
        // An obsolete UI callback cannot delete a replacement at the same path.
        return;
      }
      if (removeList) downloadList.remove(entry);
      if (removeQueue) waitDownloadQueue.remove(entry);
      final task = _activeTasks[entry.cid];
      final deletingTask = task != null && identical(task.entry, entry);
      if (deletingTask) {
        await _pauseTaskLocked(task, isDelete: true);
        waitDownloadQueue.remove(entry);
      }
      final downloadDir = Directory(entry.pageDirPath);
      if (downloadDir.existsSync()) {
        if (!await downloadDir.lengthGte(2)) {
          await downloadDir.tryDel(recursive: true);
        } else {
          final entryDir = Directory(entry.entryDirPath);
          if (entryDir.existsSync()) {
            await entryDir.tryDel(recursive: true);
          }
        }
      }
      // Schedule after directory cleanup so a queued replacement never starts
      // writing inside a directory that is still being removed.
      if (deletingTask && downloadNext) await _scheduleDownloadsLocked();
    });
    if (refresh) {
      flagNotifier.refresh();
    }
  }

  Future<void> deletePage({
    required String pageDirPath,
    bool refresh = true,
  }) async {
    final entries = downloadList
        .followedBy(waitDownloadQueue)
        .where((entry) => path.equals(entry.pageDirPath, pageDirPath))
        .toSet();
    for (final entry in entries) {
      _invalidatedMetadataEntries[entry] = true;
    }
    await _lock.synchronized(() async {
      if (downloadList
          .followedBy(waitDownloadQueue)
          .any(
            (entry) =>
                path.equals(entry.pageDirPath, pageDirPath) &&
                !entries.contains(entry),
          )) {
        return;
      }
      final tasks = _activeTasks.values
          .where((task) => entries.contains(task.entry))
          .toList();
      for (final task in tasks) {
        await _pauseTaskLocked(task, isDelete: true);
      }
      await Directory(pageDirPath).tryDel(recursive: true);
      downloadList.removeWhere(entries.contains);
      waitDownloadQueue.removeWhere(entries.contains);
      if (tasks.isNotEmpty) await _scheduleDownloadsLocked();
    });
    if (refresh) {
      flagNotifier.refresh();
    }
  }

  Future<void> cancelDownload({
    BiliDownloadEntryInfo? entry,
    required bool isDelete,
    bool downloadNext = true,
  }) async {
    await _lock.synchronized(() async {
      if (entry == null) {
        _schedulerPaused = !isDelete;
        final tasks = _activeTasks.values.toList();
        for (final task in tasks) {
          await _pauseTaskLocked(task, isDelete: isDelete);
        }
        if (downloadNext) {
          await _scheduleDownloadsLocked();
        } else {
          _refreshDownloadState();
        }
        return;
      }

      final target = entry;
      final task = _activeTasks[target.cid];
      if (task == null) {
        return;
      }
      await _pauseTaskLocked(task, isDelete: isDelete);
      if (isDelete) {
        waitDownloadQueue.remove(target);
      }
      if (downloadNext) {
        await _scheduleDownloadsLocked();
      } else {
        _refreshDownloadState();
      }
    });
  }

  static String get _exportBasePath =>
      path.join('/storage/emulated/0/Download', 'PiliMax');

  static Future<String> exportEntry(
    BiliDownloadEntryInfo entry,
    ValueChanged<double>? onProgress,
  ) async {
    final srcDir = Directory(entry.entryDirPath);
    if (!srcDir.existsSync()) throw '缓存目录不存在';

    final baseDir = Directory(_exportBasePath);
    if (!baseDir.existsSync()) await baseDir.create(recursive: true);

    final nomedia = File(path.join(_exportBasePath, '.nomedia'));
    if (!nomedia.existsSync()) await nomedia.create();

    final dirName = _sanitizeDirName(entry.title, entry.avid);
    final subDirName = path.basename(entry.entryDirPath);
    final destDir = Directory(path.join(_exportBasePath, dirName, subDirName));
    final destPath = destDir.path;

    if (destDir.existsSync() && !await _dirHasDifference(srcDir, destDir)) {
      return destPath;
    }

    final totalSize = await _dirSize(srcDir);
    int copiedSize = 0;

    await _copyDir(srcDir, destDir, (fileCopied) {
      copiedSize += fileCopied;
      if (totalSize > 0) onProgress?.call(copiedSize / totalSize);
    });

    return destPath;
  }

  static Future<void> _copyDir(
    Directory src,
    Directory dest,
    void Function(int bytesCopied) onProgress,
  ) async {
    if (!dest.existsSync()) await dest.create(recursive: true);
    await for (final entity in src.list()) {
      if (entity is File) {
        final target = File(path.join(dest.path, path.basename(entity.path)));
        if (!target.existsSync() ||
            target.lengthSync() != entity.lengthSync()) {
          await entity.copy(target.path);
        }
        onProgress(entity.lengthSync());
      } else if (entity is Directory) {
        await _copyDir(
          entity,
          Directory(path.join(dest.path, path.basename(entity.path))),
          onProgress,
        );
      }
    }
  }

  static Future<int> _dirSize(Directory dir) async {
    int size = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) size += await entity.length();
    }
    return size;
  }

  static Future<bool> _dirHasDifference(Directory src, Directory dest) async {
    await for (final entity in src.list(recursive: true)) {
      if (entity is! File) continue;
      final relPath = path.relative(entity.path, from: src.path);
      final target = File(path.join(dest.path, relPath));
      if (!target.existsSync()) return true;
      final diff = (await entity.length()) - (await target.length());
      if (diff.abs() > 1024) return true;
      if (diff == 0) continue;
      if (target.lastModifiedSync().isBefore(entity.lastModifiedSync())) {
        return true;
      }
    }
    return false;
  }

  static String _sanitizeDirName(String title, int avid) {
    final clean = title
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .trim();
    return '${clean.isEmpty ? 'video' : clean}_$avid';
  }
}

class _ActiveDownloadTask {
  _ActiveDownloadTask({required this.entry, required this.isManual});

  final BiliDownloadEntryInfo entry;
  final bool isManual;
  DownloadManager? videoManager;
  DownloadManager? audioManager;
  DownloadStatus? interruptedStatus;

  Future<void> cancel({required bool isDelete}) async {
    await videoManager?.cancel(isDelete: isDelete);
    await audioManager?.cancel(isDelete: isDelete);
    videoManager = null;
    audioManager = null;
  }
}

typedef SetNotifier = Set<VoidCallback>;

extension SetNotifierExt on SetNotifier {
  void refresh() {
    for (final i in this) {
      i();
    }
  }
}

extension EntryNotifierExt on Set<ValueChanged<BiliDownloadEntryInfo>> {
  void notify(BiliDownloadEntryInfo entry) {
    for (final i in this) {
      i(entry);
    }
  }
}
