import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/common/widgets/badge.dart';
import 'package:PiliMax/common/widgets/image/image_save.dart';
import 'package:PiliMax/common/widgets/image/network_img_layer.dart';
import 'package:PiliMax/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliMax/common/widgets/stat/stat.dart';
import 'package:PiliMax/pilimax/common/widgets/video_card/video_card_h_layout_metrics.dart';
import 'package:PiliMax/pilimax/common/widgets/video_card/video_detail_hero.dart';
import 'package:PiliMax/pilimax/common/widgets/video_card/watch_later_button.dart';
import 'package:PiliMax/common/widgets/video_popup_menu.dart';
import 'package:PiliMax/http/search.dart';
import 'package:PiliMax/models/common/stat_type.dart';
import 'package:PiliMax/models/horizontal_video_model.dart';
import 'package:PiliMax/models_new/video/video_detail/dimension.dart';
import 'package:PiliMax/utils/date_utils.dart';
import 'package:PiliMax/utils/duration_utils.dart';
import 'package:PiliMax/utils/num_utils.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

// 视频卡片 - 水平布局
class VideoCardH extends StatefulWidget {
  static final RxSet<String> clickedBvids = <String>{}.obs;

  const VideoCardH({
    super.key,
    required this.videoItem,
    this.onTap,
    this.onTapWithHeroTag,
    this.onViewLater,
    this.onRemove,
    this.heroTag,
    this.adaptive = false,
  });
  final HorizontalVideoModel videoItem;
  final VoidCallback? onTap;
  final ValueChanged<String>? onTapWithHeroTag;
  final ValueChanged<int>? onViewLater;
  final VoidCallback? onRemove;
  final String? heroTag;
  final bool adaptive;

  @override
  State<VideoCardH> createState() => _VideoCardHState();
}

Future<void> pushVideoH(HorizontalVideoModel videoItem) async {
  if (videoItem.isPugv ?? false) {
    PageUtils.viewPugv(seasonId: videoItem.seasonId);
    return;
  }

  if (videoItem.isLive ?? false) {
    if (videoItem.roomId case final roomId?) {
      PageUtils.toLiveRoom(roomId);
    }
    return;
  }

  if (videoItem.redirectUrl?.isNotEmpty == true &&
      PageUtils.viewPgcFromUri(videoItem.redirectUrl!)) {
    return;
  }

  int? cid = videoItem.cid;
  Dimension? dimension = videoItem.dimension;
  if (cid == null) {
    if (await SearchHttp.ab2cWithDimension(
          aid: videoItem.aid,
          bvid: videoItem.bvid,
        )
        case final res?) {
      cid = res.cid;
      dimension = res.dimension;
    }
  }
  if (cid != null) {
    PageUtils.toVideoPage(
      bvid: videoItem.bvid,
      cid: cid,
      cover: videoItem.cover,
      title: videoItem.title,
      dimension: dimension,
    );
  }
}

class _VideoCardHState extends State<VideoCardH> {
  bool _isHovering = false;
  String? _cachedHeroTag;

  HorizontalVideoModel get videoItem => widget.videoItem;
  Object? get _heroKey => videoItem.bvid ?? videoItem.aid ?? videoItem.cid;
  Object? get _widgetHeroKey {
    final key = widget.key;
    return key is ValueKey<Object?> ? key.value : key;
  }

  Object? _widgetHeroKeyOf(Widget widget) {
    final key = widget.key;
    return key is ValueKey<Object?> ? key.value : key;
  }

  String get _heroTag {
    if (widget.heroTag case final heroTag?) {
      return heroTag;
    }
    return _cachedHeroTag ??=
        'video-card-h-$_heroKey-${_widgetHeroKey ?? identityHashCode(this)}';
  }

  VoidCallback? get onTap => widget.onTap;
  ValueChanged<String>? get onTapWithHeroTag => widget.onTapWithHeroTag;
  VoidCallback? get onRemove => widget.onRemove;

  @override
  void didUpdateWidget(covariant VideoCardH oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldItem = oldWidget.videoItem;
    final oldKey = oldItem.bvid ?? oldItem.aid ?? oldItem.cid;
    if (oldKey != _heroKey ||
        oldWidget.heroTag != widget.heroTag ||
        _widgetHeroKeyOf(oldWidget) != _widgetHeroKey) {
      _cachedHeroTag = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    void onLongPress() => imageSaveDialog(
      bvid: videoItem.bvid,
      title: videoItem.title,
      cover: videoItem.cover,
      pubdate: videoItem.pubdate,
      view: videoItem.stat.view,
      danmaku: videoItem.stat.danmu,
      like: videoItem.stat.like,
      favorite: videoItem.stat.favorite,
      ownerName: videoItem.owner.name,
    );
    final theme = Theme.of(context);

    void onPushDetail() {
      if (videoItem.isPugv ?? false) {
        PageUtils.viewPugv(
          seasonId: videoItem.seasonId,
          heroTag: _heroTag,
          cover: videoItem.cover,
          title: videoItem.title,
        );
        return;
      }

      if (videoItem.isLive ?? false) {
        if (videoItem.roomId case final roomId?) {
          PageUtils.toLiveRoom(roomId);
        }
        return;
      }

      if (videoItem.redirectUrl?.isNotEmpty == true &&
          PageUtils.viewPgcFromUri(
            videoItem.redirectUrl!,
            heroTag: _heroTag,
            cover: videoItem.cover,
            title: videoItem.title,
          )) {
        return;
      }

      PageUtils.toVideoPage(
        aid: videoItem.aid,
        bvid: videoItem.bvid,
        cid: videoItem.cid,
        cover: videoItem.cover,
        title: videoItem.title,
        dimension: videoItem.dimension,
        heroTag: _heroTag,
      );
      final String? key = videoItem.bvid ?? videoItem.aid?.toString();
      if (key != null && key.isNotEmpty) {
        VideoCardH.clickedBvids.add(key);
      }
    }

    return Material(
      type: .transparency,
      child: MouseRegion(
        onEnter: PlatformUtils.isMobile
            ? null
            : (_) => setState(() => _isHovering = true),
        onExit: PlatformUtils.isMobile
            ? null
            : (_) => setState(() => _isHovering = false),
        child: Stack(
          clipBehavior: .none,
          children: [
            VideoDetailTransitionSource(
              returnInfo: () => Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      VideoCardHLayoutMetrics.contentGap,
                      VideoCardHLayoutMetrics.verticalPadding,
                      VideoCardHLayoutMetrics.horizontalPadding,
                      VideoCardHLayoutMetrics.verticalPadding,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [content(theme, adaptive: widget.adaptive)],
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: -5.5,
                    width: VideoPopupMenu.defaultTapTargetSize,
                    height: VideoPopupMenu.defaultTapTargetSize,
                    child: Icon(
                      Icons.more_vert_outlined,
                      size: 17,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
              author: videoItem.owner.name,
              tag: _heroTag,
              layout: VideoTransitionSourceLayout.horizontalRow,
              child: InkWell(
                onLongPress: onLongPress,
                onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
                onTap: onTapWithHeroTag != null
                    ? () => onTapWithHeroTag!(_heroTag)
                    : onTap ?? onPushDetail,
                child: Padding(
                  padding: VideoCardHLayoutMetrics.contentPadding,
                  child: Row(
                    crossAxisAlignment: .start,
                    children: [
                      SizedBox(
                        height: widget.adaptive
                            ? VideoCardHLayoutMetrics.thumbnailHeight
                            : null,
                        child: VideoDetailHero.source(
                          borderRadius:
                              VideoCardHLayoutMetrics.thumbnailBorderRadius,
                          clipStaticChild: true,
                          flightChild: AspectRatio(
                            aspectRatio: Style.aspectRatio,
                            child: LayoutBuilder(
                              builder: (context, boxConstraints) =>
                                  NetworkImgLayer(
                                    clip: false,
                                    src: videoItem.cover,
                                    width: boxConstraints.maxWidth,
                                    height: boxConstraints.maxHeight,
                                    fadeInDuration: Duration.zero,
                                    fadeOutDuration: Duration.zero,
                                  ),
                            ),
                          ),
                          flightOverlays: [
                            if (videoItem.badge case final badge?)
                              VideoDetailHeroFlightOverlay(
                                top: 6,
                                right: 6,
                                child: PBadge(
                                  isStack: false,
                                  text: badge,
                                  type: switch (badge) {
                                    '充电专属' => .error,
                                    _ => .primary,
                                  },
                                ),
                              ),
                            if (videoItem.progress case final progress?
                                when progress != 0)
                              VideoDetailHeroFlightOverlay(
                                right: 6,
                                bottom: 8,
                                child: PBadge(
                                  isStack: false,
                                  text: progress == -1
                                      ? '已看完'
                                      : '${DurationUtils.formatDuration(progress)}/${DurationUtils.formatDuration(videoItem.duration)}',
                                  type: .gray,
                                ),
                              )
                            else if (videoItem.duration > 0)
                              VideoDetailHeroFlightOverlay(
                                right: 6,
                                bottom: 6,
                                child: PBadge(
                                  isStack: false,
                                  text: DurationUtils.formatDuration(
                                    videoItem.duration,
                                  ),
                                  type: .gray,
                                ),
                              ),
                            if (videoItem.progress case final progress?
                                when progress != 0)
                              VideoDetailHeroFlightOverlay(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: VideoProgressIndicator(
                                  color: theme.colorScheme.primary,
                                  backgroundColor:
                                      theme.colorScheme.secondaryContainer,
                                  progress: progress == -1
                                      ? 1
                                      : progress / videoItem.duration,
                                ),
                              ),
                          ],
                          child: AspectRatio(
                            aspectRatio: Style.aspectRatio,
                            child: LayoutBuilder(
                              builder: (context, boxConstraints) {
                                final double maxWidth = boxConstraints.maxWidth;
                                final double maxHeight =
                                    boxConstraints.maxHeight;

                                final progress = videoItem.progress;

                                return Stack(
                                  clipBehavior: .none,
                                  children: [
                                    NetworkImgLayer(
                                      clip: false,
                                      src: videoItem.cover,
                                      width: maxWidth,
                                      height: maxHeight,
                                    ),
                                    if (videoItem.badge case final badge?)
                                      PBadge(
                                        text: badge,
                                        top: 6.0,
                                        right: 6.0,
                                        type: switch (badge) {
                                          '充电专属' => .error,
                                          _ => .primary,
                                        },
                                      ),
                                    if (progress != null && progress != 0) ...[
                                      PBadge(
                                        text: progress == -1
                                            ? '已看完'
                                            : '${DurationUtils.formatDuration(progress)}/${DurationUtils.formatDuration(videoItem.duration)}',
                                        right: 6,
                                        bottom: 8,
                                        type: .gray,
                                      ),
                                      Positioned(
                                        left: 0,
                                        bottom: 0,
                                        right: 0,
                                        child: VideoProgressIndicator(
                                          color: theme.colorScheme.primary,
                                          backgroundColor: theme
                                              .colorScheme
                                              .secondaryContainer,
                                          progress: progress == -1
                                              ? 1
                                              : progress / videoItem.duration,
                                        ),
                                      ),
                                    ] else if (videoItem.duration > 0)
                                      PBadge(
                                        text: DurationUtils.formatDuration(
                                          videoItem.duration,
                                        ),
                                        right: 6.0,
                                        bottom: 6.0,
                                        type: .gray,
                                      ),
                                    if (!PlatformUtils.isMobile &&
                                        videoItem.bvid != null)
                                      Positioned(
                                        top: 4,
                                        right: 4,
                                        child: Visibility(
                                          visible: _isHovering,
                                          maintainState: true,
                                          child: QuickWatchLaterButton(
                                            target: WatchLaterTarget.from(
                                              bvid: videoItem.bvid,
                                              aid: videoItem.aid,
                                              fallback: videoItem,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: VideoCardHLayoutMetrics.contentGap),
                      content(theme, adaptive: widget.adaptive),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -5.5,
              right: 0,
              width: VideoPopupMenu.defaultTapTargetSize,
              height: VideoPopupMenu.defaultTapTargetSize,
              child: VideoPopupMenu(
                iconSize: 17,
                videoItem: videoItem,
                onRemove: onRemove,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget content(ThemeData theme, {required bool adaptive}) {
    String pubdate = DateFormatUtils.dateFormat(videoItem.pubdate!);
    if (pubdate != '') pubdate += '  ';
    return Expanded(
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Expanded(
            child: Obx(() {
              final key = videoItem.bvid ?? videoItem.aid?.toString();
              final isClicked =
                  key != null && VideoCardH.clickedBvids.contains(key);
              final titleList = videoItem.titleList;
              final titleStyle = TextStyle(
                fontSize: theme.textTheme.bodyMedium!.fontSize,
                height: 1.42,
                letterSpacing: 0.3,
                color: isClicked ? theme.colorScheme.outline : null,
              );
              final titleSpan = titleList?.isNotEmpty == true
                  ? TextSpan(
                      children: titleList!
                          .map(
                            (e) => TextSpan(
                              text: e.text,
                              style: titleStyle.copyWith(
                                color: isClicked
                                    ? theme.colorScheme.outline
                                    : e.isEm
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          )
                          .toList(),
                    )
                  : null;
              return VideoDetailTransitionTitle(
                text: titleList?.isNotEmpty == true
                    ? titleList!.map((e) => e.text).join()
                    : videoItem.title,
                textSpan: titleSpan,
                style: titleStyle,
                maxLines: 2,
                textAlign: .start,
                overflow: .ellipsis,
                child: titleSpan != null
                    ? Text.rich(overflow: .ellipsis, maxLines: 2, titleSpan)
                    : Text(
                        videoItem.title,
                        textAlign: .start,
                        style: titleStyle,
                        maxLines: 2,
                        overflow: .ellipsis,
                      ),
              );
            }),
          ),
          if (adaptive)
            _adaptiveMetadata(theme, pubdate)
          else ...[
            Text(
              "$pubdate${videoItem.owner.name}",
              maxLines: 1,
              style: TextStyle(
                fontSize: 12,
                height: 1,
                color: theme.colorScheme.outline,
                overflow: .clip,
              ),
            ),
            if (videoItem.isLive != true) ...[
              const SizedBox(height: 3),
              Row(
                spacing: 8,
                children: [
                  StatWidget(type: .play, value: videoItem.stat.view),
                  StatWidget(type: .danmaku, value: videoItem.stat.danmu),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _adaptiveMetadata(ThemeData theme, String pubdate) {
    final owner = '$pubdate${videoItem.owner.name ?? ''}'.trimRight();
    final textColor = theme.colorScheme.outline;
    final statColor = textColor.withValues(alpha: 0.8);
    return LayoutBuilder(
      builder: (context, constraints) {
        final safeWidth =
            (constraints.maxWidth - VideoPopupMenu.defaultTapTargetSize - 6)
                .clamp(0.0, constraints.maxWidth)
                .toDouble();
        final style = TextStyle(
          fontSize: 12,
          height: 1,
          color: textColor,
          overflow: TextOverflow.ellipsis,
        );

        Widget stat(StatType type, dynamic value) => Expanded(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                type.iconData,
                semanticLabel: type.label,
                size: 13,
                color: statColor,
              ),
              const SizedBox(width: 2),
              Expanded(
                child: Text(
                  NumUtils.numFormat(value),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(color: statColor),
                ),
              ),
            ],
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: safeWidth,
              child: Text(owner, maxLines: 1, style: style),
            ),
            if (videoItem.isLive != true && safeWidth >= 28) ...[
              const SizedBox(height: 3),
              SizedBox(
                width: safeWidth,
                child: Row(
                  spacing: 8,
                  children: [
                    stat(.play, videoItem.stat.view),
                    if (safeWidth >= 150) stat(.danmaku, videoItem.stat.danmu),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
