import 'package:PiliMax/common/skeleton/video_card_h.dart';
import 'package:PiliMax/common/sliver_single_child_delegate.dart';
import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/common/widgets/flutter/refresh_indicator.dart'
    show displacement;
import 'package:PiliMax/common/widgets/image/network_img_layer.dart';
import 'package:PiliMax/common/widgets/loading_widget/http_error.dart';
import 'package:PiliMax/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliMax/common/widgets/refresh_indicator.dart';
import 'package:PiliMax/common/widgets/scroll_physics.dart'
    show platformAlwaysClampingPhysics;
import 'package:PiliMax/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models/common/image_preview_type.dart';
import 'package:PiliMax/models/common/image_type.dart';
import 'package:PiliMax/models/common/member/user_info_type.dart';
import 'package:PiliMax/models/member/info.dart';
import 'package:PiliMax/models_new/space/space_archive/item.dart';
import 'package:PiliMax/models_new/video/video_detail/episode.dart';
import 'package:PiliMax/pages/fan/view.dart';
import 'package:PiliMax/pages/follow/view.dart';
import 'package:PiliMax/pilimax/forks/pages/member_video/widgets/video_card_h_member_video.dart';
import 'package:PiliMax/pages/video/controller.dart';
import 'package:PiliMax/pages/video/introduction/ugc/controller.dart';
import 'package:PiliMax/pages/video/member/controller.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/utils/bili_utils.dart';
import 'package:PiliMax/utils/extension/theme_ext.dart';
import 'package:PiliMax/utils/num_utils.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/request_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class HorizontalMemberPage extends StatefulWidget {
  const HorizontalMemberPage({
    super.key,
    required this.mid,
    required this.videoDetailController,
    required this.ugcIntroController,
  });

  final int mid;
  final VideoDetailController videoDetailController;
  final UgcIntroController ugcIntroController;

  @override
  State<HorizontalMemberPage> createState() => _HorizontalMemberPageState();
}

class _HorizontalMemberPageState extends State<HorizontalMemberPage> {
  late final HorizontalMemberPageController _controller;
  late final account = Accounts.main;
  late String _bvid;
  late final _isRefreshing = RxBool(false);

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      HorizontalMemberPageController(
        mid: widget.mid,
        currAid: widget.videoDetailController.aid.toString(),
      ),
      tag: widget.videoDetailController.heroTag,
    );
    _bindVideo();
  }

  @override
  void didUpdateWidget(HorizontalMemberPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.mid != widget.mid ||
        _controller.currAid != widget.videoDetailController.aid.toString() ||
        _bvid != widget.videoDetailController.bvid) {
      _bindVideo();
    }
  }

  void _bindVideo() {
    final video = widget.videoDetailController;
    _bvid = video.bvid;
    _isRefreshing.value = false;
    _controller.bindVideo(author: widget.mid, aid: video.aid.toString());
    if (_controller.loadingState.value
        case Success<List<SpaceArchiveItem>?> res) {
      final index = res.response?.indexWhere((e) => e.bvid == _bvid) ?? -1;
      if (index != -1) {
        final bvid = _bvid;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              bvid != _bvid ||
              !_controller.scrollController.hasClients) {
            return;
          }
          _controller.scrollController.jumpTo(112.0 * index);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Obx(
      () => _buildUserPage(theme, _controller.userState.value),
    );
  }

  Future<void> _loadPrevAndKeepPos() async {
    assert(_controller.hasPrev);
    _isRefreshing.value = true;
    final bvid = _bvid;
    final lastCount = _controller.loadingState.value.dataOrNull?.length;
    await _controller.onRefresh();
    if (mounted && bvid == _bvid) {
      _isRefreshing.value = false;
      final newCount = _controller.loadingState.value.dataOrNull?.length;
      if (lastCount != null &&
          newCount != null &&
          newCount > lastCount &&
          _controller.scrollController.hasClients) {
        _controller.scrollController.jumpTo((newCount - lastCount) * 112);
      }
    }
  }

  bool onNotification(ScrollEndNotification notification) {
    if (notification.metrics.pixels == 0 &&
        _controller.hasPrev &&
        !_controller.isLoading) {
      _loadPrevAndKeepPos();
    }
    return false;
  }

  Widget _buildUserPage(ThemeData theme, LoadingState userState) {
    return switch (userState) {
      Loading() => m3eLoading,
      Success(:final response) => Column(
        children: [
          _buildUserInfo(theme, response),
          Expanded(
            child: Stack(
              clipBehavior: .none,
              children: [
                NotificationListener<ScrollEndNotification>(
                  onNotification: onNotification,
                  child: CustomScrollView(
                    physics: platformAlwaysClampingPhysics,
                    controller: _controller.scrollController,
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.only(
                          bottom:
                              MediaQuery.viewPaddingOf(context).bottom + 100,
                        ),
                        sliver: Obx(
                          () => _buildVideoList(
                            theme,
                            _controller.loadingState.value,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: displacement + 35,
                  child: RefreshIndicator_(isRefreshing: _isRefreshing),
                ),
              ],
            ),
          ),
        ],
      ),
      Error(:final errMsg) => scrollErrorWidget(
        controller: _controller.scrollController,
        errMsg: errMsg,
        onReload: () {
          _controller.userState.value = LoadingState<MemberInfoModel>.loading();
          _controller.getUserInfo();
        },
      ),
    };
  }

  Widget _buildHeader(ThemeData theme) {
    return SliverPinnedHeader(
      backgroundColor: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ?_buildCount(),
            _buildSortBtn(theme),
          ],
        ),
      ),
    );
  }

  Widget? _buildCount() {
    final count = _controller.count;
    if (count != null) {
      return Text(
        '共$count视频',
        style: const TextStyle(fontSize: 13),
      );
    }
    return null;
  }

  Widget _buildSortBtn(ThemeData theme) {
    return TextButton.icon(
      style: Style.buttonStyle,
      onPressed: () => _controller
        ..lastAid = widget.videoDetailController.aid.toString()
        ..queryBySort(),
      icon: Icon(
        Icons.sort,
        size: 16,
        color: theme.colorScheme.secondary,
      ),
      label: Text(
        _controller.order.label,
        style: TextStyle(
          fontSize: 13,
          color: theme.colorScheme.secondary,
        ),
      ),
    );
  }

  Widget _buildVideoList(
    ThemeData theme,
    LoadingState<List<SpaceArchiveItem>?> loadingState,
  ) {
    final heroScope = 'video-member-${widget.videoDetailController.heroTag}';
    return switch (loadingState) {
      Loading() => const SliverFixedExtentList(
        delegate: SliverSingleChildDelegate(
          count: 10,
          child: VideoCardHSkeleton(),
        ),
        itemExtent: 112,
      ),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverMainAxisGroup(
                slivers: [
                  _buildHeader(theme),
                  SliverFixedExtentList.builder(
                    itemBuilder: (context, index) {
                      if (index == response.length - 1 && _controller.hasNext) {
                        _controller.onLoadMore();
                      }
                      final videoItem = response[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: VideoCardHMemberVideo(
                          key: ValueKey(
                            '$heroScope-'
                            '${videoItem.bvid ?? videoItem.param ?? videoItem.cover}-$index',
                          ),
                          videoItem: videoItem,
                          bvid: _bvid,
                          index: index,
                          heroScope: heroScope,
                          onTap: () {
                            Get.back();
                            widget.ugcIntroController.onChangeEpisode(
                              BaseEpisodeItem(
                                bvid: videoItem.bvid,
                                cid: videoItem.cid,
                                cover: videoItem.cover,
                              ),
                            );
                          },
                        ),
                      );
                    },
                    itemCount: response.length,
                    itemExtent: 112,
                  ),
                ],
              )
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _buildUserInfo(ThemeData theme, MemberInfoModel memberInfoModel) {
    return Padding(
      padding: const .only(left: 16, top: 10, right: 16, bottom: 3),
      child: Row(
        spacing: 10,
        children: [
          _buildAvatar(memberInfoModel.face!),
          Expanded(child: _buildInfo(theme, memberInfoModel)),
        ],
      ),
    );
  }

  Column _buildInfo(ThemeData theme, MemberInfoModel memberInfoModel) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          GestureDetector(
            onTap: () => Utils.copyText(memberInfoModel.name ?? ''),
            child: Text(
              memberInfoModel.name ?? '',
              style: TextStyle(
                fontSize: 16,
                fontWeight: Theme.of(context).bold,
                color:
                    (memberInfoModel.vip?.status ?? -1) > 0 &&
                        memberInfoModel.vip?.type == 2
                    ? theme.colorScheme.vipColor
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          BiliUtils.levelPicture(
            memberInfoModel.level!,
            isSeniorMember: memberInfoModel.isSeniorMember == 1,
            height: 11,
          ),
        ],
      ),
      const SizedBox(height: 4),
      Obx(
        () => Row(
          children: UserInfoType.values
              .map(
                (e) => _buildChildInfo(
                  theme: theme,
                  type: e,
                  userStat: _controller.userStat,
                  memberInfoModel: memberInfoModel,
                ),
              )
              .expand((child) sync* {
                yield SizedBox(
                  height: 10,
                  width: 20,
                  child: VerticalDivider(
                    width: 1,
                    color: theme.colorScheme.outline,
                  ),
                );
                yield child;
              })
              .skip(1)
              .toList(),
        ),
      ),
      const SizedBox(height: 8),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(
                backgroundColor: memberInfoModel.isFollowed == true
                    ? theme.colorScheme.onInverseSurface
                    : null,
                foregroundColor: memberInfoModel.isFollowed == true
                    ? theme.colorScheme.outline
                    : null,
                padding: EdgeInsets.zero,
                tapTargetSize: .shrinkWrap,
                visualDensity: const VisualDensity(vertical: -2),
              ),
              onPressed: () {
                if (widget.mid == account.mid) {
                  Get.toNamed('/editProfile');
                } else {
                  if (!account.isLogin) {
                    SmartDialog.showToast('账号未登录');
                    return;
                  }
                  RequestUtils.actionRelationMod(
                    context: context,
                    mid: widget.mid,
                    isFollow: memberInfoModel.isFollowed ?? false,
                    afterMod: (attribute) {
                      _controller
                        ..userState.value.data.isFollowed = attribute != 0
                        ..userState.refresh();
                    },
                  );
                }
              },
              child: Text(
                widget.mid == account.mid
                    ? '编辑资料'
                    : memberInfoModel.isFollowed == true
                    ? '已关注'
                    : '关注',
                maxLines: 1,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ),
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                tapTargetSize: .shrinkWrap,
                visualDensity: const VisualDensity(vertical: -2),
              ),
              onPressed: () => Get.toNamed('/member?mid=${widget.mid}'),
              child: const Text(
                '查看主页',
                maxLines: 1,
                style: TextStyle(fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _buildChildInfo({
    required ThemeData theme,
    required UserInfoType type,
    required Map userStat,
    required MemberInfoModel memberInfoModel,
  }) {
    dynamic num;
    VoidCallback? onTap;
    switch (type) {
      case UserInfoType.fan:
        num = userStat['follower'] != null
            ? NumUtils.numFormat(userStat['follower'])
            : '';
        onTap = () => FansPage.toFansPage(
          mid: widget.mid,
          name: memberInfoModel.name,
        );
      case UserInfoType.follow:
        num = userStat['following'] ?? '';
        onTap = () => FollowPage.toFollowPage(
          mid: widget.mid,
          name: memberInfoModel.name,
        );
      case UserInfoType.like:
        num = userStat['likes'] != null
            ? NumUtils.numFormat(userStat['likes'])
            : '';
    }
    return GestureDetector(
      onTap: onTap,
      child: Text(
        '$num${type.title}',
        style: TextStyle(
          fontSize: 14,
          color: theme.colorScheme.outline,
        ),
      ),
    );
  }

  Widget _buildAvatar(String face) => GestureDetector(
    onTap: () => PageUtils.imageView(
      imgList: [SourceModel(url: face)],
    ),
    child: NetworkImgLayer(
      src: face,
      type: ImageType.avatar,
      width: 70,
      height: 70,
    ),
  );
}
