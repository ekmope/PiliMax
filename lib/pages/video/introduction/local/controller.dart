import 'package:PiliMax/models_new/download/bili_download_entry_info.dart';
import 'package:PiliMax/pilimax/models_new/download/download_collection.dart';
import 'package:PiliMax/models_new/video/video_detail/data.dart';
import 'package:PiliMax/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliMax/pages/common/common_intro_controller.dart';
import 'package:PiliMax/pilimax/services/download/download_collection_service.dart';
import 'package:PiliMax/services/download/download_service.dart';
import 'package:PiliMax/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliMax/services/service_locator.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/utils/scroll_offset_helper.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class LocalIntroController extends CommonIntroController {
  @override
  void queryVideoIntro() {}

  @override
  int get copyright => throw UnimplementedError();

  @override
  void actionCoinVideo() => _showUnsupportedToast();

  @override
  void actionLikeVideo() => _showUnsupportedToast();

  @override
  void actionShareVideo(context) => _showUnsupportedToast();

  @override
  void actionTriple() => _showUnsupportedToast();

  @override
  Future<void> actionFavVideo({bool isQuick = false}) async {
    _showUnsupportedToast();
  }

  @override
  (Object, int) get getFavRidType => (bvid, 2);

  @override
  StatDetail? getStat() => videoDetail.value.stat;

  @override
  bool get isShowOnlineTotal => false;

  late final Set<String> aidSet = {};

  // 是否正在进入应用内小窗
  bool isEnteringPip = false;

  bool _resourcesDisposed = false;

  @override
  void onClose() {
    if (isEnteringPip || _resourcesDisposed) return;
    _resourcesDisposed = true;
    aidSet.clear();
    super.onClose();
  }

  @override
  void onInit() {
    super.onInit();
    final argTitle = videoDetailCtr.args['title'];
    if (argTitle is String && argTitle.trim().isNotEmpty) {
      videoDetail.value.title = argTitle;
    }
    final downloadService = Get.find<DownloadService>();
    final collectionService = Get.find<DownloadCollectionService>();
    final playContext = DownloadVideoPlayContext.fromArguments(
      videoDetailCtr.args,
    );
    final list = switch (playContext?.scope) {
      DownloadPlaylistScope.folder => collectionService.resolveFolderEntries(
        playContext!.folderId!,
        downloadService.downloadList,
      ),
      DownloadPlaylistScope.all => collectionService.resolveAllEntries(
        downloadService.downloadList,
      ),
      null => List<BiliDownloadEntryInfo>.from(
        downloadService.downloadList,
      )..sort((a, b) => b.timeUpdateStamp.compareTo(a.timeUpdateStamp)),
    };
    for (final entry in list) {
      aidSet.add(entry.pageId);
    }
    this.list.value = list;
    final currCid = videoDetailCtr.cid.value;
    final index = list.indexWhere((e) => e.cid == currCid);
    this.index.value = index == -1 ? 0 : index;
    if (list.isNotEmpty) {
      _syncLocalVideoDetail(list[this.index.value]);
    }
    if (list.isNotEmpty && PlatformUtils.isMobile) {
      onVideoDetailChange(list[this.index.value]);
    }
    if (this.index.value != 0) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (isClosed ||
            this.index.value < 0 ||
            this.index.value >= list.length) {
          return;
        }
        final (offset, remain) = calcFixedItemOffset(
          index: this.index.value,
          itemCount: list.length,
          // Preserve the local list's existing vertical alignment.
          topPadding: 7 - 35,
        );
        try {
          final state = videoDetailCtr.scrollKey.currentState;
          if (state != null && state.mounted) {
            final positions =
                (state.innerController as ExtendedNestedScrollController)
                    .nestedPositions;
            if (positions.isEmpty) return;
            final position = positions.first;
            final target = adjustScrollOffset(
              offset: offset,
              remain: remain,
              viewportDimension: position.viewportDimension,
            ).clamp(position.minScrollExtent, position.maxScrollExtent);
            position.localJumpTo(target);
          } else if (videoDetailCtr.introScrollCtr?.hasClients ?? false) {
            final position = videoDetailCtr.introScrollCtr!.position;
            final target = adjustScrollOffset(
              offset: offset,
              remain: remain,
              viewportDimension: position.viewportDimension,
            ).clamp(position.minScrollExtent, position.maxScrollExtent);
            position.jumpTo(target);
          }
        } catch (_) {
          if (kDebugMode) rethrow;
        }
      });
    }
  }

  final index = (-1).obs;
  final list = RxList<BiliDownloadEntryInfo>();

  void _showUnsupportedToast() {
    SmartDialog.showToast('离线播放不支持该操作');
  }

  void _syncLocalVideoDetail(BiliDownloadEntryInfo entry) {
    bvid = entry.bvid;
    cid.value = entry.cid;
    videoDetail.value = VideoDetailData(
      bvid: entry.bvid,
      aid: entry.avid,
      cid: entry.cid,
      title: entry.showTitle,
      pic: entry.cover,
    );
  }

  @override
  bool nextPlay({bool manual = false}) {
    final next = index.value + 1;
    if (next < list.length) {
      playIndex(next);
      return true;
    } else {
      final playCtr = videoDetailCtr.plPlayerController;
      if (playCtr.playRepeat == PlayRepeat.listCycle) {
        if (list.length == 1) {
          if (playCtr.videoPlayerController case final ctr?) {
            ctr.seek(Duration.zero).whenComplete(ctr.play);
          }
        } else {
          playIndex(0);
        }
        return true;
      }
    }
    return false;
  }

  @override
  bool prevPlay({bool manual = false}) {
    final prev = index.value - 1;
    if (prev >= 0) {
      playIndex(prev);
      return true;
    }
    return false;
  }

  void playIndex(
    int index, {
    BiliDownloadEntryInfo? entry,
  }) {
    entry ??= list[index];
    videoDetailCtr
      ..onReset()
      ..cover.value = entry.cover
      ..aid = entry.avid
      ..bvid = entry.bvid
      ..cid.value = entry.cid
      ..args['dirPath'] = entry.entryDirPath
      ..initFileSource(entry, isInit: false)
      ..playerInit();
    _syncLocalVideoDetail(entry);
    this.index.value = index;
    if (PlatformUtils.isMobile) {
      onVideoDetailChange(entry);
    }
  }

  void onVideoDetailChange(BiliDownloadEntryInfo entry) {
    videoPlayerServiceHandler?.onVideoDetailChange(entry, entry.cid, heroTag);
  }
}
