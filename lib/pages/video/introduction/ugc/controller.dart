import 'dart:async';
import 'dart:math';

import 'package:PiliMax/common/widgets/button/icon_button.dart';
import 'package:PiliMax/common/widgets/scroll_physics.dart';
import 'package:PiliMax/http/api.dart';
import 'package:PiliMax/http/constants.dart';
import 'package:PiliMax/pilimax/forks/http/init.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/member.dart';
import 'package:PiliMax/http/search.dart';
import 'package:PiliMax/http/user.dart';
import 'package:PiliMax/http/video.dart';
import 'package:PiliMax/models/common/video/source_type.dart';
import 'package:PiliMax/models_new/media_list/media_list.dart';
import 'package:PiliMax/models_new/member_card_info/data.dart';
import 'package:PiliMax/models_new/relation/data.dart';
import 'package:PiliMax/models_new/video/video_ai_conclusion/model_result.dart';
import 'package:PiliMax/models_new/video/video_detail/dimension.dart';
import 'package:PiliMax/models_new/video/video_detail/data.dart';
import 'package:PiliMax/models_new/video/video_detail/episode.dart';
import 'package:PiliMax/models_new/video/video_detail/page.dart';
import 'package:PiliMax/models_new/video/video_detail/section.dart';
import 'package:PiliMax/models_new/video/video_detail/staff.dart';
import 'package:PiliMax/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliMax/models_new/video/video_detail/ugc_season.dart';
import 'package:PiliMax/pilimax/pages/ai_chat/controller.dart';
import 'package:PiliMax/pages/common/common_intro_controller.dart';
import 'package:PiliMax/pages/dynamics_repost/view.dart';
import 'package:PiliMax/pilimax/forks/pages/video/related/controller.dart';
import 'package:PiliMax/pages/video/reply/controller.dart';
import 'package:PiliMax/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliMax/services/logger.dart';
import 'package:PiliMax/services/service_locator.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/utils/android/android_helper.dart';
import 'package:PiliMax/utils/device_utils.dart';
import 'package:PiliMax/utils/extension/size_ext.dart';
import 'package:PiliMax/utils/extension/string_ext.dart';
import 'package:PiliMax/utils/feed_back.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:PiliMax/utils/id_utils.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/utils/request_utils.dart';
import 'package:PiliMax/utils/share_utils.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class UgcIntroController extends CommonIntroController with ReloadMixin {
  UgcIntroController({
    Future<LoadingState<VideoDetailData>>? initialVideoIntro,
  }) : // Keep the public constructor argument name stable for call sites.
       // ignore: prefer_initializing_formals
       _initialVideoIntro = initialVideoIntro;

  Future<LoadingState<VideoDetailData>>? _initialVideoIntro;
  int _introRequestsInFlight = 0;
  Future<void>? _pendingRelatedContinuation;
  String? _pendingRelatedBvid;
  late final RxBool expand;
  final RxBool status = true.obs;

  // up主粉丝数
  final Rx<MemberCardInfoData> userStat = MemberCardInfoData().obs;
  // 关注状态 默认未关注
  late final Rx<RelationData> followStatus = Rx(RelationData());
  late final RxMap staffRelations = {}.obs;

  bool isEnteringPip = false;

  // 是否点踩
  final RxBool hasDislike = false.obs;

  late final showArgueMsg = Pref.showArgueMsg;
  late final enableAi = Pref.enableAi;
  late final horizontalMemberPage = Pref.horizontalMemberPage;

  AiConclusionResult? aiConclusionResult;

  late final Map<int?, bool> seasonFavState = {};

  // State consumed by the controller-driven episode panel. Keep these values
  // derived from the current detail/CID so panel highlights cannot drift from
  // the player during asynchronous episode switches.
  int _partIndex = 0;
  int _sectionIndex = 0;
  int _seasonIndex = 0;
  int? _seasonCid;

  int get partIndex => _partIndex;
  int get sectionIndex => _sectionIndex;
  int get seasonIndex => _seasonIndex;
  int? get seasonCid => _seasonCid;

  final ValueNotifier<int> indexNotifier = ValueNotifier<int>(0);

  @override
  void onInit() {
    super.onInit();
    final alwaysExpandIntroPanel = Pref.alwaysExpandIntroPanel;
    expand = RxBool(alwaysExpandIntroPanel);
    if (!alwaysExpandIntroPanel && Pref.expandIntroPanelH) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!expand.value && !DeviceUtils.size.isPortrait) {
          expand.toggle();
        }
      });
    }
    videoDetail.value.title = Get.arguments['title'] ?? '';
  }

  // 获取视频简介&分p
  @override
  Future<void> queryVideoIntro() => _queryVideoIntro();

  Future<void> queryVideoIntroForSwitch(int generation) {
    return _queryVideoIntro(isCurrent: () => isCurrentIntroRequest(generation));
  }

  Future<void> _queryVideoIntro({bool Function()? isCurrent}) async {
    final requestBvid = bvid;
    bool isCurrentIntro() =>
        !isClosed && bvid == requestBvid && (isCurrent?.call() ?? true);
    if (!isCurrentIntro()) {
      return;
    }
    queryVideoTags(isCurrent: isCurrentIntro);
    final initialVideoIntro = _initialVideoIntro;
    _initialVideoIntro = null;
    late final LoadingState<VideoDetailData> res;
    _introRequestsInFlight++;
    try {
      res =
          await (initialVideoIntro ?? VideoHttp.videoIntro(bvid: requestBvid));
    } catch (_) {
      if (isCurrentIntro()) {
        status.value = false;
      }
      return;
    } finally {
      _introRequestsInFlight--;
    }
    if (!isCurrentIntro() || bvid != requestBvid) {
      return;
    }
    if (res case Success(:final response)) {
      if (response.redirectUrl != null &&
          videoDetailCtr.epId == null &&
          videoDetailCtr.seasonId == null) {
        if (!isClosed && isCurrentIntro()) {
          PageUtils.viewPgcFromUri(response.redirectUrl!, off: true);
        }
        return;
      }
      if (!isCurrentIntro()) {
        return;
      }
      videoPlayerServiceHandler?.onVideoDetailChange(
        response,
        cid.value,
        heroTag,
      );
      final currentDetail = videoDetail.value;
      if (currentDetail.bvid != response.bvid) {
        final selectedSeasonCid = videoDetailCtr.seasonCid;
        final selectedEpisodeExists =
            response.ugcSeason?.sections?.any(
              (section) =>
                  section.episodes?.any(
                    (episode) => episode.cid == selectedSeasonCid,
                  ) ??
                  false,
            ) ??
            false;
        if (!selectedEpisodeExists) {
          videoDetailCtr.seasonCid = null;
        }
      }
      if (currentDetail.ugcSeason?.id == response.ugcSeason?.id) {
        // keep reversed season
        response.ugcSeason = currentDetail.ugcSeason;
      }
      if (currentDetail.cid == response.cid) {
        // keep reversed pages
        response
          ..pages = videoDetail.value.pages
          ..listOrder = videoDetail.value.listOrder;
      }
      videoDetail.value = response;
      try {
        if (videoDetailCtr.cover.value.isEmpty ||
            (videoDetailCtr.videoUrl.isNullOrEmpty &&
                !videoDetailCtr.isQuerying)) {
          videoDetailCtr.cover.value = response.pic ?? '';
        }
        if (videoDetailCtr.showReply) {
          try {
            Get.find<VideoReplyController>(tag: heroTag)
              ..count.value = response.stat?.reply ?? 0
              ..intro = response.desc?.trim();
          } catch (_) {}
        }
      } catch (_) {}
      final pages = response.pages;
      if (pages != null && pages.isNotEmpty && cid.value == 0) {
        cid.value = pages.first.cid!;
        videoDetailCtr.cid.value = cid.value;
      }
      updateIndex(data: response, force: true);
      queryUserStat(response.staff, isCurrent: isCurrentIntro);
    } else {
      if (!isCurrentIntro()) {
        return;
      }
      res.toast();
      status.value = false;
    }

    if (!isCurrentIntro()) {
      return;
    }
    if (isLogin) {
      queryAllStatus(isCurrent: isCurrentIntro);
      queryFollowStatus(isCurrent: isCurrentIntro);
    }
  }

  void updateIndex({VideoDetailData? data, bool force = false}) {
    if (isClosed) return;
    data ??= videoDetail.rawValue;

    final pages = data.pages;
    final currentCid = cid.value;
    _partIndex = pages == null || pages.length < 2
        ? 0
        : max(0, pages.indexWhere((item) => item.cid == currentCid));

    final sections = data.ugcSeason?.sections ?? const <SectionItem>[];
    final explicitSeasonCid = videoDetailCtr.seasonCid;

    (int, int)? findSeasonPosition(int? seasonCid) {
      if (seasonCid == null) return null;
      for (
        var sectionIndex = 0;
        sectionIndex < sections.length;
        sectionIndex++
      ) {
        final episodes = sections[sectionIndex].episodes ?? const [];
        final seasonIndex = episodes.indexWhere(
          (episode) => episode.cid == seasonCid,
        );
        if (seasonIndex >= 0) return (sectionIndex, seasonIndex);
      }
      return null;
    }

    final pageSeasonCid = pages?.isNotEmpty == true
        ? data.listOrder.isDesc
              ? pages!.last.cid
              : pages!.first.cid
        : null;
    final int? defaultSeasonCid =
        pageSeasonCid ?? (currentCid != 0 ? currentCid : data.cid);
    final explicitPosition = findSeasonPosition(explicitSeasonCid);
    final nextSeasonCid = explicitPosition != null
        ? explicitSeasonCid
        : defaultSeasonCid;
    final position = explicitPosition ?? findSeasonPosition(nextSeasonCid);
    final nextSectionIndex = position?.$1 ?? 0;
    final nextSeasonIndex = position?.$2 ?? 0;

    if (force ||
        _seasonCid != nextSeasonCid ||
        _sectionIndex != nextSectionIndex ||
        _seasonIndex != nextSeasonIndex) {
      _seasonCid = nextSeasonCid;
      _sectionIndex = nextSectionIndex;
      _seasonIndex = nextSeasonIndex;
      if (videoDetailCtr.seasonIndex.value != nextSectionIndex) {
        videoDetailCtr.seasonIndex.value = nextSectionIndex;
      }
    }

    indexNotifier.value++;
  }

  // 获取up主粉丝数
  Future<void> queryUserStat(
    List<Staff>? staff, {
    bool Function()? isCurrent,
  }) async {
    bool canApply() => !isClosed && (isCurrent?.call() ?? true);
    if (!canApply()) return;
    if (staff != null && staff.isNotEmpty) {
      final res = await Request().get(
        Api.relations,
        queryParameters: {'fids': staff.map((item) => item.mid).join(',')},
      );
      if (!canApply()) return;
      if (res.data['code'] == 0) {
        staffRelations.addAll({'status': true, ...?res.data['data']});
      }
    } else {
      final mid = videoDetail.value.owner?.mid;
      if (mid == null) {
        return;
      }
      final res = await MemberHttp.memberCardInfo(mid: mid);
      if (!canApply()) return;
      if (res case Success(:final response)) {
        userStat.value = response;
      }
    }
  }

  Future<void> queryAllStatus({bool Function()? isCurrent}) async {
    bool canApply() => !isClosed && (isCurrent?.call() ?? true);
    if (!canApply()) return;
    final requestBvid = bvid;
    final result = await VideoHttp.videoRelation(bvid: requestBvid);
    if (!canApply() || bvid != requestBvid) return;
    if (result case Success(:final response)) {
      late final stat = videoDetail.value.stat;
      if (response.like!) {
        stat?.like = max(1, stat.like);
      }
      if (response.favorite!) {
        stat?.favorite = max(1, stat.favorite);
      }
      hasLike.value = response.like!;
      hasDislike.value = response.dislike!;
      coinNum.value = response.coin!;
      hasFav.value = response.favorite!;
    }
  }

  // 一键三连
  @override
  Future<void> actionTriple() async {
    await runWithActionLoading(IntroAction.triple, () async {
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
      final result = await VideoHttp.ugcTriple(bvid: bvid);
      if (result case Success(:final response)) {
        late final stat = videoDetail.value.stat;
        if (response.like == true && !hasLike.value) {
          stat?.like++;
          hasLike.value = true;
        }
        if (response.coin == true && !hasCoin) {
          stat?.coin += 2;
          coinNum.value = 2;
          GlobalData().afterCoin(2);
        }
        if (response.fav == true && !hasFav.value) {
          stat?.favorite++;
          hasFav.value = true;
        }
        hasDislike.value = false;
        if (!hasCoin) {
          SmartDialog.showToast('投币失败');
        } else {
          SmartDialog.showToast('三连成功');
        }
      } else {
        result.toast();
      }
    });
  }

  // （取消）点赞
  @override
  Future<void> actionLikeVideo() async {
    await runWithActionLoading(IntroAction.like, () async {
      if (!isLogin) {
        SmartDialog.showToast('账号未登录');
        return;
      }
      if (videoDetail.value.stat == null) {
        return;
      }
      final newVal = !hasLike.value;
      final result = await VideoHttp.likeVideo(bvid: bvid, type: newVal);
      if (result case Success(:final response)) {
        SmartDialog.showToast(newVal ? response : '取消赞');
        videoDetail.value.stat?.like += newVal ? 1 : -1;
        hasLike.value = newVal;
        if (newVal) {
          hasDislike.value = false;
        }
      } else {
        result.toast();
      }
    });
  }

  Future<void> actionDislikeVideo() async {
    await runWithActionLoading(IntroAction.dislike, () async {
      if (!isLogin) {
        SmartDialog.showToast('账号未登录');
        return;
      }
      final res = await VideoHttp.dislikeVideo(
        bvid: bvid,
        type: !hasDislike.value,
      );
      if (res.isSuccess) {
        if (!hasDislike.value) {
          SmartDialog.showToast('点踩成功');
          hasDislike.value = true;
          if (hasLike.value) {
            videoDetail.value.stat?.like--;
            hasLike.value = false;
          }
        } else {
          SmartDialog.showToast('取消踩');
          hasDislike.value = false;
        }
      } else {
        res.toast();
      }
    });
  }

  @override
  int get copyright => videoDetail.value.copyright ?? 1;

  @override
  (Object, int) get getFavRidType => (IdUtils.bv2av(bvid), 2);

  @override
  StatDetail? getStat() => videoDetail.value.stat;

  // 分享视频
  @override
  void actionShareVideo(BuildContext context) {
    final videoDetail = this.videoDetail.value;
    final playedTimePos = videoDetailCtr.playedTimePos;
    String videoUrl = '${HttpString.baseUrl}/video/$bvid';
    showDialog(
      context: context,
      builder: (_) => SimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          ListTile(
            dense: true,
            title: const Text('复制链接', style: TextStyle(fontSize: 14)),
            onTap: () {
              Get.back();
              Utils.copyText(videoUrl);
            },
            trailing: playedTimePos.isNotEmpty
                ? iconButton(
                    tooltip: '精确分享',
                    icon: const Icon(Icons.timer_outlined),
                    onPressed: () {
                      Get.back();
                      Utils.copyText('$videoUrl$playedTimePos');
                    },
                  )
                : null,
          ),
          ListTile(
            dense: true,
            title: const Text('其它app打开', style: TextStyle(fontSize: 14)),
            onTap: () {
              Get.back();
              PiliAndroidHelper.openUrl(videoUrl);
            },
          ),
          if (PlatformUtils.isMobile)
            ListTile(
              dense: true,
              title: const Text('分享视频', style: TextStyle(fontSize: 14)),
              onTap: () {
                Get.back();
                ShareUtils.shareText(
                  '${videoDetail.title} '
                  'UP主: ${videoDetail.owner!.name!}'
                  ' - $videoUrl',
                );
              },
            ),
          if (isLogin)
            ListTile(
              dense: true,
              title: const Text('分享至动态', style: TextStyle(fontSize: 14)),
              onTap: () {
                Get.back();
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (context) => RepostPanel(
                    rid: videoDetail.aid,
                    dynType: 8,
                    pic: videoDetail.pic,
                    title: videoDetail.title,
                    uname: videoDetail.owner?.name,
                    replyInfo: (
                      oid: videoDetailCtr.aid,
                      replyType: videoDetailCtr.videoType.replyType,
                    ),
                    mentionItem: videoDetail.owner?.mentionItem,
                  ),
                );
              },
            ),
          if (isLogin)
            ListTile(
              dense: true,
              title: const Text('分享至消息', style: TextStyle(fontSize: 14)),
              onTap: () {
                Get.back();
                try {
                  PageUtils.pmShare(
                    context,
                    content: {
                      "id": videoDetail.aid!.toString(),
                      "title": videoDetail.title!,
                      "headline": videoDetail.title!,
                      "source": 5,
                      "thumb": videoDetail.pic!,
                      "author": videoDetail.owner!.name!,
                      "author_id": videoDetail.owner!.mid!.toString(),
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

  // 查询关注状态
  Future<void> queryFollowStatus({bool Function()? isCurrent}) async {
    bool canApply() => !isClosed && (isCurrent?.call() ?? true);
    if (!canApply()) return;
    final videoDetail = this.videoDetail.value;
    if (videoDetail.owner == null || videoDetail.staff?.isNotEmpty == true) {
      return;
    }
    final res = await UserHttp.userRelation(videoDetail.owner!.mid!);
    if (!canApply()) return;
    if (res case Success(:final response)) {
      if (response.special == 1) response.attribute = -10;
      followStatus.value = response;
    }
  }

  // 关注/取关up
  Future<void> actionRelationMod(BuildContext context) async {
    await runWithActionLoading(IntroAction.relation, () async {
      if (!isLogin) {
        SmartDialog.showToast('账号未登录');
        return;
      }
      final videoDetail = this.videoDetail.value;
      if (videoDetail.staff?.isNotEmpty == true) {
        return;
      }
      int? mid = videoDetail.owner?.mid;
      if (mid == null) {
        return;
      }
      int attr = followStatus.value.attribute ?? 0;
      if (attr == 128) {
        final res = await VideoHttp.relationMod(mid: mid, act: 6, reSrc: 11);
        if (res.isSuccess) {
          followStatus
            ..value.attribute = 0
            ..refresh();
        }
        return;
      } else {
        await RequestUtils.actionRelationMod(
          context: context,
          mid: mid,
          isFollow: attr != 0,
          followStatus: followStatus.value,
          requestLoading: (value) =>
              setActionLoading(IntroAction.relation, value),
          afterMod: (attribute) {
            followStatus
              ..value.attribute = attribute
              ..refresh();
            Future.delayed(
              const Duration(milliseconds: 500),
              queryFollowStatus,
            );
          },
        );
      }
    });
  }

  Future<int> _resolveMediaListHistoryCid(
    MediaListItemModel episode,
    String bvid,
    int fallbackCid,
    bool Function() isCurrent,
  ) async {
    final pages = episode.pages;
    if (pages == null || pages.length <= 1) {
      return fallbackCid;
    }

    bool containsCid(int cid) => pages.any((page) => page.id == cid);
    if (!containsCid(fallbackCid)) {
      return fallbackCid;
    }

    try {
      final res = await VideoHttp.playInfo(bvid: bvid, cid: fallbackCid);
      if (!isCurrent()) {
        return fallbackCid;
      }
      if (res case Success(:final response)) {
        final lastPlayCid = response.lastPlayCid;
        if (lastPlayCid != null &&
            lastPlayCid > 0 &&
            containsCid(lastPlayCid)) {
          return lastPlayCid;
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('resolve media list history cid failed: $e');
      }
    }
    return fallbackCid;
  }

  bool _shouldRestoreHistoryPartForListTarget(BaseEpisodeItem episode) {
    if (episode is! MediaListItemModel) {
      return false;
    }
    final pages = episode.pages;
    if (pages == null || pages.length <= 1) {
      return false;
    }

    final targetBvid = episode.bvid;
    if (targetBvid != null && targetBvid.isNotEmpty) {
      return targetBvid != bvid;
    }
    final targetAid = episode.aid;
    return targetAid != null && targetAid != videoDetailCtr.aid;
  }

  // 修改分P或番剧分集
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    bool isStein = false,
    bool fromAudioPage = false,
    Duration? audioPosition,
    bool manual = false,
    bool preferHistoryPart = true,
    Duration? seekTo,
  }) async {
    // Allocate the token before any await (including cid resolution). Otherwise
    // an older tap whose lookup finishes later can become the newest request.
    final currentIntroGeneration = nextIntroRequestGeneration();
    try {
      final String bvid = episode.bvid ?? this.bvid;
      final int aid = episode.aid ?? IdUtils.bv2av(bvid);
      int? cid = episode.cid;
      Dimension? dimension;
      if (cid == null) {
        if (await SearchHttp.ab2cWithDimension(aid: aid, bvid: bvid)
            case final res?) {
          cid = res.cid;
          dimension = res.dimension;
        }
        if (!isCurrentIntroRequest(currentIntroGeneration)) {
          return false;
        }
      }
      if (cid == null) {
        return false;
      }

      if (manual) {
        videoDetailCtr.plPlayerController.markManualEpisodeChange();
      }

      if (!fromAudioPage &&
          preferHistoryPart &&
          episode is MediaListItemModel) {
        cid = await _resolveMediaListHistoryCid(
          episode,
          bvid,
          cid,
          () => isCurrentIntroRequest(currentIntroGeneration),
        );
        if (!isCurrentIntroRequest(currentIntroGeneration)) {
          return false;
        }
      }

      final String? cover = episode.cover;

      // 重新获取视频资源
      if (videoDetailCtr.isPlayAll) {
        if (videoDetailCtr.mediaList.indexWhere((item) => item.bvid == bvid) ==
            -1) {
          if (dimension == null && episode is EpisodeItem) {
            dimension = episode.page?.dimension;
          }
          PageUtils.toVideoPage(
            bvid: bvid,
            cid: cid,
            cover: cover,
            dimension: dimension,
            title: episode.title,
          );
          return false;
        }
      }

      aiConclusionResult = null;
      videoDetailCtr.plPlayerController.pause();
      if (!fromAudioPage) {
        videoDetailCtr
          ..makeHeartBeat()
          ..updateMediaListHistory(aid);
      }
      videoDetailCtr
        ..onReset(isStein: isStein)
        ..bvid = bvid
        ..aid = aid
        ..cid.value = cid;
      if (fromAudioPage && audioPosition != null) {
        videoDetailCtr
          ..playedTime = audioPosition
          ..defaultST = audioPosition;
      }
      if (seekTo != null) videoDetailCtr.defaultST = seekTo;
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

      if (this.bvid != bvid) {
        reload = true;

        if (cover != null && cover.isNotEmpty) {
          videoDetailCtr.cover.value = cover;
        }

        // 重新请求相关视频
        if (videoDetailCtr.plPlayerController.showRelatedVideo) {
          try {
            Get.find<RelatedController>(tag: heroTag)
              ..bvid = bvid
              ..queryData();
          } catch (_) {}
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

        hasLater.value = videoDetailCtr.sourceType == SourceType.watchLater;
        this.bvid = bvid;
        queryVideoIntroForSwitch(currentIntroGeneration);
      } else {
        if (episode is Part) {
          final videoDetail = this.videoDetail.value;
          videoPlayerServiceHandler?.onVideoDetailChange(
            episode,
            cid,
            heroTag,
            artist: videoDetail.owner?.name,
            cover: videoDetail.pic,
          );
        }
      }

      this.cid.value = cid;
      if (episode is EpisodeItem) {
        videoDetailCtr.seasonCid = episode.cid;
      }
      updateIndex();
      queryOnlineTotal(
        isCurrent: () => isCurrentIntroRequest(currentIntroGeneration),
      );
      return true;
    } catch (e, s) {
      if (kDebugMode) debugPrint('ugc onChangeEpisode: $e');
      Utils.reportError(e, s, 'UgcIntroController.onChangeEpisode');
      return false;
    }
  }

  bool _resourcesDisposed = false;

  @override
  void onClose() {
    if (kDebugMode) {
      logger.i(
        '[UgcIntroController] onClose() called, isEnteringPip: $isEnteringPip',
      );
    }
    if (isEnteringPip) {
      cancelTimer();
      return;
    }
    if (_resourcesDisposed) return;
    _resourcesDisposed = true;
    _pendingRelatedContinuation = null;
    _pendingRelatedBvid = null;
    indexNotifier.dispose();
    super.onClose();
  }

  void resumeAfterPip() {
    startTimer();
    if (videoTags.value == null) {
      unawaited(queryVideoTags());
    }
    if (_introRequestsInFlight == 0 && videoDetail.value.bvid != bvid) {
      status.value = true;
      unawaited(queryVideoIntro());
    }
  }

  bool _isShuffleMode(bool isPart) {
    final videoDetail = this.videoDetail.value;
    if (isPart) return videoDetail.listOrder.isShuffle;
    if (videoDetailCtr.isPlayAll) return videoDetailCtr.listOrder.isShuffle;
    if (videoDetail.ugcSeason != null) {
      return videoDetail
          .ugcSeason!
          .sections![videoDetailCtr.seasonIndex.value]
          .listOrder
          .isShuffle;
    }
    return false;
  }

  /// 播放上一个
  @override
  bool prevPlay({bool skipPart = false, bool manual = false}) {
    final List<BaseEpisodeItem> episodes = <BaseEpisodeItem>[];
    bool isPart = false;

    final videoDetail = this.videoDetail.value;

    if (!skipPart && (videoDetail.pages?.length ?? 0) > 1) {
      isPart = true;
      episodes.addAll(videoDetail.pages!);
    } else if (videoDetailCtr.isPlayAll) {
      episodes.addAll(videoDetailCtr.mediaList);
    } else if (videoDetail.ugcSeason != null) {
      final UgcSeason ugcSeason = videoDetail.ugcSeason!;
      final List<SectionItem> sections = ugcSeason.sections!;
      for (int i = 0; i < sections.length; i++) {
        final List<EpisodeItem> episodesList = sections[i].episodes!;
        episodes.addAll(episodesList);
      }
    }

    if (episodes.isEmpty) {
      return false;
    }

    final int currentIndex = episodes.indexWhere(
      (e) =>
          e.cid ==
          (skipPart
              ? videoDetail.listOrder.isDesc
                    ? videoDetail.pages!.last.cid
                    : videoDetail.pages!.first.cid
              : this.cid.value),
    );

    if (currentIndex == -1) {
      return false;
    }

    int prevIndex = currentIndex - 1;
    final PlayRepeat playRepeat = videoDetailCtr.plPlayerController.playRepeat;

    // 列表循环
    if (prevIndex < 0) {
      if (isPart &&
          (videoDetailCtr.isPlayAll || videoDetail.ugcSeason != null)) {
        return prevPlay(skipPart: true, manual: manual);
      }
      if (_isShuffleMode(isPart)) {
        return false;
      }
      if (playRepeat == PlayRepeat.listCycle) {
        prevIndex = episodes.length - 1;
      } else {
        return false;
      }
    }

    int? cid = episodes[prevIndex].cid;
    while (cid == null) {
      prevIndex--;
      if (prevIndex < 0) {
        return false;
      }
      cid = episodes[prevIndex].cid;
    }

    if (cid != this.cid.value) {
      final episode = episodes[prevIndex];
      onChangeEpisode(
        episode,
        manual: manual,
        preferHistoryPart: _shouldRestoreHistoryPartForListTarget(episode),
      );
      return true;
    } else {
      return false;
    }
  }

  /// 列表循环或者顺序播放时，自动播放下一个
  @override
  bool nextPlay({bool skipPart = false, bool manual = false}) {
    try {
      final List<BaseEpisodeItem> episodes = <BaseEpisodeItem>[];
      bool isPart = false;
      final videoDetail = this.videoDetail.value;

      // part -> playall -> season
      if (!skipPart && (videoDetail.pages?.length ?? 0) > 1) {
        isPart = true;
        final List<Part> pages = videoDetail.pages!;
        episodes.addAll(pages);
      } else if (videoDetailCtr.isPlayAll) {
        episodes.addAll(videoDetailCtr.mediaList);
      } else if (videoDetail.ugcSeason != null) {
        final UgcSeason ugcSeason = videoDetail.ugcSeason!;
        final List<SectionItem> sections = ugcSeason.sections!;
        for (int i = 0; i < sections.length; i++) {
          final List<EpisodeItem> episodesList = sections[i].episodes!;
          episodes.addAll(episodesList);
        }
      }

      final PlayRepeat playRepeat =
          videoDetailCtr.plPlayerController.playRepeat;

      if (episodes.isEmpty) {
        if (playRepeat == PlayRepeat.listCycle) {
          videoDetailCtr.plPlayerController.play(
            repeat: true,
            userInitiated: manual,
          );
          return true;
        }
        if (playRepeat == PlayRepeat.autoPlayRelated &&
            videoDetailCtr.plPlayerController.showRelatedVideo) {
          return playRelated();
        }
        return false;
      }

      final int currentIndex = episodes.indexWhere(
        (e) =>
            e.cid ==
            (skipPart
                ? videoDetail.listOrder.isDesc
                      ? videoDetail.pages!.last.cid
                      : videoDetail.pages!.first.cid
                : this.cid.value),
      );

      if (currentIndex == -1) {
        return false;
      }

      int nextIndex = currentIndex + 1;

      if (!isPart &&
          videoDetailCtr.isPlayAll &&
          currentIndex == episodes.length - 2) {
        videoDetailCtr.getMediaList();
      }

      // 列表循环
      if (nextIndex >= episodes.length) {
        if (isPart &&
            (videoDetailCtr.isPlayAll || videoDetail.ugcSeason != null)) {
          return nextPlay(skipPart: true, manual: manual);
        }

        if (_isShuffleMode(isPart)) {
          return false;
        }
        if (playRepeat == PlayRepeat.listCycle) {
          nextIndex = 0;
        } else if (playRepeat == PlayRepeat.autoPlayRelated &&
            videoDetailCtr.plPlayerController.showRelatedVideo) {
          return playRelated();
        } else {
          return false;
        }
      }

      int? cid = episodes[nextIndex].cid;
      while (cid == null) {
        nextIndex++;
        if (nextIndex >= episodes.length) {
          return false;
        }
        cid = episodes[nextIndex].cid;
      }

      if (cid != this.cid.value) {
        final episode = episodes[nextIndex];
        onChangeEpisode(
          episode,
          manual: manual,
          preferHistoryPart: _shouldRestoreHistoryPartForListTarget(episode),
        );
        return true;
      } else {
        return false;
      }
    } catch (_) {
      return false;
    }
  }

  bool playRelated() {
    if (isClosed) {
      return false;
    }
    RelatedController relatedCtr;
    if (Get.isRegistered<RelatedController>(tag: heroTag)) {
      relatedCtr = Get.find<RelatedController>(tag: heroTag);
    } else {
      relatedCtr = Get.put(RelatedController(autoQuery: false), tag: heroTag)
        ..queryData().ignore();
      _continuePlayRelatedAfter(relatedCtr.ensureLoaded());
      return false;
    }

    if (relatedCtr.loadingState.value is Loading) {
      _continuePlayRelatedAfter(relatedCtr.ensureLoaded());
      return false;
    }

    if (relatedCtr.loadingState.value case Success(:final response)) {
      final firstItem = response?.firstOrNull;
      if (firstItem == null) {
        SmartDialog.showToast('暂无相关视频，停止连播');
        return false;
      }
      onChangeEpisode(
        BaseEpisodeItem(
          aid: firstItem.aid,
          bvid: firstItem.bvid,
          cid: firstItem.cid,
          cover: firstItem.cover,
        ),
      );
      return true;
    }

    return false;
  }

  void _continuePlayRelatedAfter(Future<void> loading) {
    final expectedBvid = bvid;
    if (_pendingRelatedContinuation != null &&
        _pendingRelatedBvid == expectedBvid) {
      return;
    }
    _pendingRelatedContinuation = null;
    _pendingRelatedBvid = expectedBvid;
    late final Future<void> continuation;
    continuation = loading.whenComplete(() {
      if (!identical(_pendingRelatedContinuation, continuation)) {
        return;
      }
      _pendingRelatedContinuation = null;
      _pendingRelatedBvid = null;
      if (!isClosed && bvid == expectedBvid) {
        playRelated();
      }
    });
    _pendingRelatedContinuation = continuation;
    unawaited(continuation);
  }

  // ai总结
  static Future<AiConclusionResult?> getAiConclusion(
    String bvid,
    int cid,
    int? mid,
  ) async {
    if (!Accounts.heartbeat.isLogin) {
      SmartDialog.showToast("账号未登录");
      return null;
    }
    SmartDialog.showLoading(msg: '正在获取AI总结');
    final res = await VideoHttp.aiConclusion(bvid: bvid, cid: cid, upMid: mid);
    SmartDialog.dismiss();
    if (res case Success(:final response)) {
      return response.modelResult;
    } else if (res is Error && res.code == 1) {
      SmartDialog.showToast("AI处理中，请稍后再试");
    } else {
      SmartDialog.showToast("当前视频暂不支持AI视频总结");
    }
    return null;
  }

  Future<void> aiConclusion() async {
    final requestedBvid = bvid;
    final requestedCid = cid.value;
    final result = await getAiConclusion(
      requestedBvid,
      requestedCid,
      videoDetail.value.owner?.mid,
    );
    if (!isClosed &&
        bvid == requestedBvid &&
        cid.value == requestedCid &&
        videoDetailCtr.bvid == requestedBvid &&
        videoDetailCtr.cid.value == requestedCid) {
      aiConclusionResult = result;
    }
  }
}
