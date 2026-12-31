import 'dart:math';

import 'package:PiliMax/utils/extension/theme_ext.dart';
import 'package:PiliMax/common/widgets/badge.dart';
import 'package:PiliMax/common/widgets/button/icon_button.dart';
import 'package:PiliMax/common/widgets/dialog/dialog.dart';
import 'package:PiliMax/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliMax/common/widgets/image/image_save.dart';
import 'package:PiliMax/common/widgets/image/network_img_layer.dart';
import 'package:PiliMax/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliMax/common/widgets/stat/stat.dart';
import 'package:PiliMax/models/common/badge_type.dart';
import 'package:PiliMax/models/common/stat_type.dart';
import 'package:PiliMax/models_new/media_list/media_list.dart';
import 'package:PiliMax/models_new/video/video_detail/episode.dart';
import 'package:PiliMax/pages/common/slide/common_slide_page.dart';
import 'package:PiliMax/pilimax/models/common/list_order.dart';
import 'package:PiliMax/utils/duration_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/utils/scroll_offset_helper.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

class MediaListPanel extends CommonSlidePage {
  const MediaListPanel({
    super.key,
    required this.mediaList,
    required this.onChangeEpisode,
    this.panelTitle,
    required this.bvid,
    required this.loadMoreMedia,
    required this.count,
    required this.listOrder,
    required this.onReverse,
    required this.loadPrevious,
    this.onDelete,
  });

  final RxList<MediaListItemModel> mediaList;
  final Future<bool> Function(BaseEpisodeItem episode, {bool manual})
  onChangeEpisode;
  final String? panelTitle;
  final String bvid;
  final VoidCallback loadMoreMedia;
  final int? count;
  final ListOrder listOrder;
  final VoidCallback onReverse;
  final RefreshCallback? loadPrevious;
  final void Function(MediaListItemModel item, int index)? onDelete;

  @override
  State<MediaListPanel> createState() => _MediaListPanelState();
}

class _MediaListPanelState extends State<MediaListPanel>
    with SingleTickerProviderStateMixin, CommonSlideMixin, ScrollOffsetMixin {
  @override
  final scrollController = ScrollController();

  @override
  late final int itemIndex;

  @override
  int get itemCount => widget.mediaList.length;

  @override
  double get scrollBottomPadding =>
      MediaQuery.viewPaddingOf(context).bottom + 100;

  @override
  void initState() {
    super.initState();
    final bvid = widget.bvid;
    itemIndex = max(
      0,
      widget.mediaList.indexWhere((item) => item.bvid == bvid),
    );
    if (itemIndex > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => jumpToCurrent());
    }
  }

  @override
  void dispose() {
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget buildPage(ThemeData theme) {
    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          AppBar(
            primary: false,
            toolbarHeight: 45,
            automaticallyImplyLeading: false,
            titleSpacing: 16,
            title: Text(widget.panelTitle ?? '稍后再看'),
            backgroundColor: Colors.transparent,
            actions: [
              iconButton(
                iconSize: 20,
                tooltip: widget.listOrder.label,
                icon: switch (widget.listOrder) {
                  ListOrder.desc => const Icon(MdiIcons.sortDescending),
                  ListOrder.shuffle => const Icon(Icons.shuffle),
                  _ => const Icon(MdiIcons.sortAscending),
                },
                onPressed: () {
                  Get.back();
                  widget.onReverse();
                },
              ),
              iconButton(
                iconSize: 20,
                tooltip: '关闭',
                icon: const Icon(Icons.close),
                onPressed: Get.back,
              ),
              const SizedBox(width: 14),
            ],
            shape: Border(
              bottom: BorderSide(
                color: theme.colorScheme.outline.withValues(alpha: 0.1),
              ),
            ),
          ),
          Expanded(child: enableSlide ? slideList(theme) : buildList(theme)),
        ],
      ),
    );
  }

  @override
  Widget buildList(ThemeData theme) {
    return widget.loadPrevious != null
        ? refreshIndicator(
            onRefresh: widget.loadPrevious!,
            child: _buildList(theme),
          )
        : _buildList(theme);
  }

  Widget _buildList(ThemeData theme) {
    final showDelBtn = widget.onDelete != null && widget.mediaList.length > 1;
    return CustomScrollView(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.only(
            top: 7,
            bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
          ),
          sliver: Obx(
            () => SliverFixedExtentList.builder(
              itemExtent: 112,
              itemCount: widget.mediaList.length,
              itemBuilder: (context, index) {
                if (index == widget.mediaList.length - 1 &&
                    (widget.count == null ||
                        widget.mediaList.length < widget.count!)) {
                  widget.loadMoreMedia();
                }
                final item = widget.mediaList[index];
                final isCurr = item.bvid == widget.bvid;
                return _buildItem(theme, index, item, isCurr, showDelBtn);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildItem(
    ThemeData theme,
    int index,
    MediaListItemModel item,
    bool isCurr,
    bool showDelBtn,
  ) {
    void onLongPress() => imageSaveDialog(
      title: item.title,
      cover: item.cover,
      aid: item.aid,
      bvid: item.bvid,
      view: item.cntInfo?.play,
      danmaku: item.cntInfo?.danmaku,
      ownerName: item.upper?.name,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: SizedBox(
        height: 110,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () {
              if (item.type != 2) {
                SmartDialog.showToast('不支持播放该类型视频');
                return;
              }
              Get.back();
              widget.onChangeEpisode(item, manual: true);
            },
            onLongPress: onLongPress,
            onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          NetworkImgLayer(
                            src: item.cover,
                            width: 160,
                            height: 100,
                          ),
                          if (item.badge?.isNotEmpty == true)
                            PBadge(
                              text: item.badge,
                              right: 6.0,
                              top: 6.0,
                              type: switch (item.badge) {
                                '充电专属' => PBadgeType.error,
                                _ => PBadgeType.primary,
                              },
                            ),
                          PBadge(
                            text: DurationUtils.formatDuration(item.duration),
                            right: 6.0,
                            bottom: 6.0,
                            type: PBadgeType.gray,
                          ),
                        ],
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: isCurr ? theme.bold : null,
                                color: isCurr
                                    ? theme.colorScheme.primary
                                    : null,
                              ),
                            ),
                            if (item.type == 24 &&
                                item.intro?.isNotEmpty == true) ...[
                              const SizedBox(height: 3),
                              Text(
                                item.intro!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: theme.colorScheme.outline,
                                ),
                              ),
                            ],
                            const Spacer(),
                            Text(
                              item.upper!.name!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.outline,
                              ),
                            ),
                            if (item.type == 2) ...[
                              const SizedBox(height: 3),
                              if (item.progress != null &&
                                  item.progress != 0 &&
                                  item.duration != null &&
                                  item.duration! > 0) ...[
                                VideoProgressIndicator(
                                  color: theme.colorScheme.primary,
                                  backgroundColor:
                                      theme.colorScheme.secondaryContainer,
                                  progress: item.progress == -1
                                      ? 1.0
                                      : item.progress! / item.duration!,
                                ),
                                const SizedBox(height: 3),
                              ],
                              Row(
                                spacing: 8,
                                children: [
                                  StatWidget(
                                    type: StatType.play,
                                    value: item.cntInfo!.play,
                                  ),
                                  StatWidget(
                                    type: StatType.danmaku,
                                    value: item.cntInfo!.danmaku,
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (showDelBtn && !isCurr)
                  Positioned(
                    right: 12,
                    bottom: -6,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => showConfirmDialog(
                        context: context,
                        title: const Text('确定移除该视频？'),
                        onConfirm: () => widget.onDelete!(item, index),
                      ),
                      onLongPress: () => widget.onDelete!(item, index),
                      child: Padding(
                        padding: const EdgeInsets.all(9),
                        child: Icon(
                          Icons.clear,
                          size: 18,
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
