import 'dart:async';
import 'dart:math' show max;

import 'package:PiliMax/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliMax/http/constants.dart';
import 'package:PiliMax/http/fav.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/pgc.dart';
import 'package:PiliMax/http/search.dart';
import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/models/common/video/source_type.dart';
import 'package:PiliMax/models/common/pgc_episode_type.dart';
import 'package:PiliMax/models/common/video/video_type.dart';
import 'package:PiliMax/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliMax/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliMax/models_new/video/video_detail/episode.dart'
    hide EpisodeItem;
import 'package:PiliMax/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliMax/pages/common/common_intro_controller.dart';
import 'package:PiliMax/pages/dynamics_repost/view.dart';
import 'package:PiliMax/pages/video/reply/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliMax/services/service_locator.dart';
import 'package:PiliMax/utils/android/android_helper.dart';
import 'package:PiliMax/utils/bili_utils.dart';
import 'package:PiliMax/utils/feed_back.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:PiliMax/utils/id_utils.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/utils/share_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

typedef OnChangePgcEpisode = Future<bool> Function(
  BaseEpisodeItem episode, {
  PgcEpisodeType? episodeType,
  bool manual,
});

class PgcIntroController extends CommonIntroController {
  PgcEpisodeType episodeType = PgcEpisodeType.episode;
  int sectionIndex = 0;
  // Keeps the selected season in sync with episode-panel refreshes.  PGC
  // pages use a separate controller from UGC seasons, so the panel cannot
  // reuse VideoController.seasonIndex here.
  int seasonIndex = 0;

  int get pvIndex {
    final sections = pgcItem.sections;
    if (episodeType != PgcEpisodeType.section || sections == null) return 0;
    final episodes =
        sections.elementAtOrNull(sectionIndex)?.episodes ?? const [];
    final currentCid = videoDetailCtr.cid.value;
    final index = episodes.indexWhere((e) => e.cid == currentCid);
    return index < 0 ? 0 : index;
  }

  int get episodeIndex {
    if (episodeType != PgcEpisodeType.episode) return -1;
    final episodes = pgcItem.episodes ?? const [];
    final currentCid = cid.value;
    final index = episodes.indexWhere((episode) => episode.cid == currentCid);
    return index < 0 ? 0 : index;
  }

  int? seasonId;
  int? epId;

  // Whether the current video page is entering the in-app PiP overlay.
  bool isEnteringPip = false;

  bool _resourcesDisposed = false;

  @override
  void onClose() {
    if (isEnteringPip) {
      cancelTimer();
      return;
    }
    if (_resourcesDisposed) return;
    _resourcesDisposed = true;
    _seasonController?.dispose();
    _seasonController = null;
    super.onClose();
  }

  late final String pgcType = pgcItem.type == 1 || pgcItem.type == 4
      ? '追番'
      : '追剧';

  late final bool isPgc;
  late PgcInfoModel pgcItem;

  ScrollController? _seasonController;

  ScrollController seasonController(int index) {
    return _seasonController ??= ScrollController(
      initialScrollOffset: index * 160,
    );
  }

  @override
  (Object, int) get getFavRidType => (epId!, 24);

  @override
  StatDetail? getStat() => pgcItem.stat;

  late final RxBool isFollowed = false.obs;
  late final RxInt followStatus = (-1).obs;
  late final RxBool isFav = (pgcItem.userStatus?.favored == 1).obs;

  @override
  void onInit() {
    final args = Get.arguments;
    seasonId = args['seasonId'];
    epId = args['epId'];
    isPgc = args['videoType'] == VideoType.pgc;
    pgcItem = args['pgcItem'];
    final initialSeasonIndex =
        pgcItem.seasons?.indexWhere(
          (season) => season.seasonId == seasonId,
        ) ??
        0;
    if (initialSeasonIndex >= 0) seasonIndex = initialSeasonIndex;
    final initialSection = pgcItem.sections?.indexWhere(
      (section) =>
          section.episodes?.any((episode) => episode.epId == epId) ?? false,
    );
    if (initialSection != null && initialSection >= 0) {
      episodeType = PgcEpisodeType.section;
      sectionIndex = initialSection;
    }

    super.onInit();

    _refreshPgcState();
  }

  void _refreshPgcState() {
    if (isPgc) {
      if (isLogin) {
        queryIsFollowed();
        if (epId != null) {
          queryPgcLikeCoinFav();
        }
      }
      queryVideoTags();
    }
  }

  bool _changingSeason = false;

  bool get changingSeason => _changingSeason;

  Future<bool> changeSeason(int nextSeasonId) async {
    if (_changingSeason || nextSeasonId == seasonId) return false;
    _changingSeason = true;
    SmartDialog.showLoading();
    try {
      final result = await SearchHttp.pgcInfo(
        seasonId: nextSeasonId,
        epId: epId,
      );
      if (result case Success(:final response)) {
        final episodes = response.episodes;
        final episode =
            episodes?.firstOrNull ??
            response.sections?.firstOrNull?.episodes?.firstOrNull;
        if (episode == null) {
          SmartDialog.showToast('剧集为空');
          return false;
        }
        pgcItem = response;
        seasonId = nextSeasonId;
        final nextSeasonIndex = response.seasons?.indexWhere(
          (season) => season.seasonId == nextSeasonId,
        );
        if (nextSeasonIndex != null && nextSeasonIndex >= 0) {
          seasonIndex = nextSeasonIndex;
        }
        final sectionIndex = response.sections?.indexWhere(
          (section) =>
              section.episodes?.any((item) => item.epId == episode.epId) ??
              false,
        );
        final isSection = sectionIndex != null && sectionIndex >= 0;
        if (isSection) this.sectionIndex = sectionIndex;
        final changed = await onChangeEpisode(
          episode,
          episodeType: isSection
              ? PgcEpisodeType.section
              : PgcEpisodeType.episode,
        );
        if (changed) _refreshPgcState();
        return changed;
      }
      result.toast();
    } catch (_) {
      SmartDialog.showToast('切换分季失败');
    } finally {
      SmartDialog.dismiss();
      _changingSeason = false;
    }
    return false;
  }

  // 获取点赞/投币/收藏状态
  Future<void> queryPgcLikeCoinFav({bool Function()? isCurrent}) async {
    bool canApply() => !isClosed && (isCurrent?.call() ?? true);
    if (!canApply()) return;
    final requestEpId = epId!;
    final result = await VideoHttp.pgcLikeCoinFav(epId: requestEpId);
    if (!canApply() || epId != requestEpId) return;
    if (result case Success(:final response)) {
      final hasLike = response.like == 1;
      final hasFav = response.favorite == 1;
      late final stat = pgcItem.stat;
      if (hasLike) {
        stat?.like = max(1, stat.like);
      }
      if (hasFav) {
        stat?.favorite = max(1, stat.favorite);
      }
      this.hasLike.value = hasLike;
      coinNum.value = response.coinNumber!;
      this.hasFav.value = hasFav;
    } else {
      result.toast();
    }
  }

  // （取消）点赞
  @override
  Future<void> actionLikeVideo() async {
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    final newVal = !hasLike.value;
    final result = await VideoHttp.likeVideo(bvid: bvid, type: newVal);
    if (result case Success(:final response)) {
      SmartDialog.showToast(newVal ? response : '取消赞');
      pgcItem.stat?.like += newVal ? 1 : -1;
      hasLike.value = newVal;
    } else {
      result.toast();
    }
  }

  @override
  int get copyright => 1;

  // 分享视频
  @override
  void actionShareVideo(BuildContext context) {
    final videoUrl = '${HttpString.baseUrl}/bangumi/play/ep$epId';
    final playedTimePos = videoDetailCtr.playedTimePos;
    final urlWithTime = '$videoUrl$playedTimePos';
    showDialog(
      context: context,
      builder: (_) => SimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          DialogOption(
            child: const Text('复制链接', style: TextStyle(fontSize: 14)),
            onPressed: () {
              Get.back();
              Utils.copyText(videoUrl);
            },
          ),
          DialogOption(
            child: const Text('其它app打开', style: TextStyle(fontSize: 14)),
            onPressed: () {
              Get.back();
              PiliAndroidHelper.openUrl(urlWithTime);
            },
          ),
          if (PlatformUtils.isMobile)
            DialogOption(
              child: const Text('分享视频', style: TextStyle(fontSize: 14)),
              onPressed: () {
                final item = pgcItem.episodes?.firstWhereOrNull(
                  (item) => item.epId == epId,
                );
                Get.back();
                ShareUtils.shareText(
                  '${pgcItem.title}${item != null ? ' ${item.showTitle}' : ''}'
                  ' - $urlWithTime',
                );
              },
            ),
          if (isLogin)
            DialogOption(
              child: const Text('分享至动态', style: TextStyle(fontSize: 14)),
              onPressed: () {
                Get.back();
                final item = pgcItem.episodes?.firstWhereOrNull(
                  (item) => item.epId == epId,
                );
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (context) => RepostPanel(
                    rid: epId,
                    /*
                    1：番剧 // 4097
                    2：电影 // 4098
                    3：纪录片 // 4101
                    4：国创 // 4100
                    5：电视剧 // 4099
                    6：漫画
                    7：综艺 // 4099
                  */
                    dynType: switch (pgcItem.type) {
                      1 => 4097,
                      2 => 4098,
                      3 => 4101,
                      4 => 4100,
                      5 || 7 => 4099,
                      _ => -1,
                    },
                    pic: pgcItem.cover,
                    title:
                        '${pgcItem.title}${item != null ? '\n${item.showTitle}' : ''}',
                    uname: '',
                    replyInfo: (
                      oid: videoDetailCtr.aid,
                      replyType: videoDetailCtr.videoType.replyType,
                    ),
                  ),
                );
              },
            ),
          if (isLogin)
            DialogOption(
              child: const Text('分享至消息', style: TextStyle(fontSize: 14)),
              onPressed: () {
                Get.back();
                try {
                  final item = pgcItem.episodes!.firstWhere(
                    (item) => item.epId == epId,
                  );
                  final title =
                      item.shareCopy ??
                      '${pgcItem.title} ${item.showTitle ?? item.longTitle}';
                  PageUtils.pmShare(
                    context,
                    content: {
                      "id": epId!.toString(),
                      "title": title,
                      "url": item.shareUrl,
                      "headline": title,
                      "source": 16,
                      "thumb": item.cover,
                      "source_desc": BiliUtils.pgcType2Label(pgcItem.type),
                    },
                  );
                } catch (e) {
                  SmartDialog.showToast(e.toString());
                }
              },
            ),
        ],
      ),
    );
  }

  // 修改分P或番剧分集
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    PgcEpisodeType? episodeType,
    bool fromAudioPage = false,
    Duration? audioPosition,
    bool manual = false,
  }) async {
    this.episodeType = episodeType ?? PgcEpisodeType.episode;
    // Allocate the token before cid lookup so a slow, older selection cannot
    // become current merely because its asynchronous lookup completed last.
    final currentIntroGeneration = nextIntroRequestGeneration();
    try {
      final int epId = episode.epId ?? episode.id!;
      final String bvid = episode.bvid ?? this.bvid;
      final int aid = episode.aid ?? IdUtils.bv2av(bvid);
      final int? cid =
          episode.cid ?? await SearchHttp.ab2c(aid: aid, bvid: bvid);
      if (!isCurrentIntroRequest(currentIntroGeneration)) {
        return false;
      }
      if (cid == null) {
        return false;
      }
      final String? cover = episode.cover;

      if (manual) {
        videoDetailCtr.plPlayerController.markManualEpisodeChange();
      }

      // 重新获取视频资源
      this.epId = epId;
      this.bvid = bvid;

      videoDetailCtr.plPlayerController.pause();
      if (!fromAudioPage) {
        videoDetailCtr.makeHeartBeat();
      }
      videoDetailCtr
        ..onReset()
        ..epId = epId
        ..bvid = bvid
        ..aid = aid
        ..cid.value = cid;
      if (fromAudioPage && audioPosition != null) {
        videoDetailCtr
          ..playedTime = audioPosition
          ..defaultST = audioPosition;
      }
      final queryVideoUrl = videoDetailCtr.queryVideoUrl(
        fromSwitch: true,
        isCurrentSwitch: () => isCurrentIntroRequest(currentIntroGeneration),
      );
      if (fromAudioPage) {
        await queryVideoUrl;
        if (!isCurrentIntroRequest(currentIntroGeneration)) {
          return false;
        }
      }
      if (cover != null && cover.isNotEmpty) {
        videoDetailCtr.cover.value = cover;
      }

      // 重新请求评论
      if (videoDetailCtr.showReply) {
        try {
          final replyCtr = Get.find<VideoReplyController>(tag: heroTag)
            ..aid = aid;
          if (replyCtr.loadingState.value is! Loading) {
            replyCtr.onReload();
          }
        } catch (_) {}
      }

      if (isPgc && isLogin) {
        queryPgcLikeCoinFav(
          isCurrent: () => isCurrentIntroRequest(currentIntroGeneration),
        );
      }

      hasLater.value = videoDetailCtr.sourceType == SourceType.watchLater;
      this.cid.value = cid;
      queryOnlineTotal(
        isCurrent: () => isCurrentIntroRequest(currentIntroGeneration),
      );
      queryVideoIntroForSwitch(currentIntroGeneration, episode as EpisodeItem);
      return true;
    } catch (e, s) {
      if (kDebugMode) debugPrint('pgc onChangeEpisode: $e');
      Utils.reportError(e, s, 'PgcIntroController.onChangeEpisode');
      return false;
    }
  }

  // 追番
  Future<void> pgcAdd() async {
    final result = await VideoHttp.pgcAdd(seasonId: pgcItem.seasonId);
    if (result case Success(:final response)) {
      isFollowed.value = true;
      followStatus.value = 2;
      SmartDialog.showToast(response);
    } else {
      result.toast();
    }
  }

  // 取消追番
  Future<void> pgcDel() async {
    final result = await VideoHttp.pgcDel(seasonId: pgcItem.seasonId);
    if (result case Success(:final response)) {
      isFollowed.value = false;
      SmartDialog.showToast(response);
    } else {
      result.toast();
    }
  }

  Future<void> pgcUpdate(int status) async {
    final result = await VideoHttp.pgcUpdate(
      seasonId: pgcItem.seasonId.toString(),
      status: status,
    );
    if (result case Success(:final response)) {
      followStatus.value = status;
      SmartDialog.showToast(response);
    } else {
      result.toast();
    }
  }

  @override
  bool prevPlay({bool manual = false}) {
    final episodes = currentEpisodes;
    if (episodes == null || episodes.isEmpty) {
      return false;
    }
    int currentIndex = episodes.indexWhere(
      (e) => e.cid == videoDetailCtr.cid.value,
    );
    if (currentIndex == -1) {
      return false;
    }
    int prevIndex = currentIndex - 1;
    PlayRepeat playRepeat = videoDetailCtr.plPlayerController.playRepeat;
    if (prevIndex < 0) {
      if (playRepeat == PlayRepeat.listCycle) {
        prevIndex = episodes.length - 1;
      } else {
        return false;
      }
    }
    onChangeEpisode(episodes[prevIndex], manual: manual);
    return true;
  }

  /// 列表循环或者顺序播放时，自动播放下一个；自动连播时，播放相关视频
  @override
  bool nextPlay({bool manual = false}) {
    try {
      final episodes = currentEpisodes;
      if (episodes == null || episodes.isEmpty) {
        return false;
      }

      PlayRepeat playRepeat = videoDetailCtr.plPlayerController.playRepeat;

      int currentIndex = episodes.indexWhere(
        (e) => e.cid == videoDetailCtr.cid.value,
      );
      if (currentIndex == -1) {
        return false;
      }
      int nextIndex = currentIndex + 1;
      // 列表循环
      if (nextIndex >= episodes.length) {
        if (playRepeat == PlayRepeat.listCycle) {
          nextIndex = 0;
        } else if (playRepeat == PlayRepeat.autoPlayRelated) {
          return false;
        } else {
          return false;
        }
      }
      onChangeEpisode(episodes[nextIndex], manual: manual);
      return true;
    } catch (_) {
      return false;
    }
  }

  List<EpisodeItem>? get currentEpisodes =>
      episodeType == PgcEpisodeType.section
      ? pgcItem.sections?.elementAtOrNull(sectionIndex)?.episodes
      : pgcItem.episodes;

  // 一键三连
  @override
  Future<void> actionTriple() async {
    feedBack();
    if (!isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    if (hasLike.value && hasCoin && hasFav.value) {
      // 已点赞、投币、收藏
      SmartDialog.showToast('已三连');
      return;
    }
    final result = await VideoHttp.pgcTriple(epId: epId!, seasonId: seasonId);
    if (result case Success(:final response)) {
      late final stat = pgcItem.stat;
      if (response.like == 1 && !hasLike.value) {
        stat?.like++;
        hasLike.value = true;
      }
      if (response.coin == 1 && !hasCoin) {
        stat?.coin += 2;
        coinNum.value = 2;
        GlobalData().afterCoin(2);
      }
      if (response.favorite == 1 && !hasFav.value) {
        stat?.favorite++;
        hasFav.value = true;
      }
      if (!hasCoin) {
        SmartDialog.showToast('投币失败');
      } else {
        SmartDialog.showToast('三连成功');
      }
    } else {
      result.toast();
    }
  }

  Future<void> queryIsFollowed() async {
    // try {
    //   final result = await Request().get(
    //     'https://www.bilibili.com/bangumi/play/ss$seasonId',
    //   );
    //   dom.Document document = html_parser.parse(result.data);
    //   dom.Element? scriptElement =
    //       document.querySelector('script#__NEXT_DATA__');
    //   if (scriptElement != null) {
    //     dynamic scriptContent = jsonDecode(scriptElement.text);
    //     isFollowed.value =
    //         scriptContent['props']['pageProps']['followState']['isFollowed'];
    //     followStatus.value =
    //         scriptContent['props']['pageProps']['followState']['followStatus'];
    //   }
    // } catch (_) {}

    // ViewGrpc.view(bvid: bvid).then((res) {
    //   if (res.isSuccess) {
    //     ViewPgcAny view = ViewPgcAny.fromBuffer(res.data.supplement.value);
    //     final userStatus = view.ogvData.userStatus;
    //     isFollowed.value = userStatus.follow == 1;
    //     followStatus.value = userStatus.followStatus;
    //   }
    // });

    final res = await PgcHttp.seasonStatus(seasonId!);
    if (res case Success(:final response)) {
      isFollowed.value = response['follow'] == 1;
      followStatus.value = response['follow_status'];
    }
  }

  @override
  void queryVideoIntro([EpisodeItem? episode]) {
    _queryVideoIntro(episode: episode);
  }

  void queryVideoIntroForSwitch(int generation, [EpisodeItem? episode]) {
    _queryVideoIntro(
      episode: episode,
      isCurrent: () => isCurrentIntroRequest(generation),
    );
  }

  void _queryVideoIntro({EpisodeItem? episode, bool Function()? isCurrent}) {
    bool isCurrentIntro() => isCurrent?.call() ?? true;
    if (!isCurrentIntro()) {
      return;
    }
    episode ??= pgcItem.episodes!.firstWhere((e) => e.cid == cid.value);
    if (!isCurrentIntro()) {
      return;
    }
    videoDetail
      ..value.title = episode.showTitle
      ..refresh();
    if (!isCurrentIntro()) {
      return;
    }
    videoPlayerServiceHandler?.onVideoDetailChange(
      episode,
      cid.value,
      heroTag,
      artist: pgcItem.title,
    );
  }

  Future<void> onFavPugv(bool isFav) async {
    final res = isFav
        ? await FavHttp.delFavPugv(seasonId!)
        : await FavHttp.addFavPugv(seasonId!);
    if (res.isSuccess) {
      this.isFav.value = !isFav;
      SmartDialog.showToast('${isFav ? '取消' : ''}收藏成功');
    } else {
      res.toast();
    }
  }
}
