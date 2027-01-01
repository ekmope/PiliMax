import 'dart:async';
import 'dart:io';

import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/common/widgets/badge.dart';
import 'package:PiliMax/common/widgets/dialog/dialog.dart';
import 'package:PiliMax/pilimax/forks/common/widgets/flutter/popup_menu.dart';
import 'package:PiliMax/common/widgets/image/network_img_layer.dart';
import 'package:PiliMax/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliMax/common/widgets/select_mask.dart';
import 'package:PiliMax/pilimax/common/widgets/video_card/video_detail_hero.dart';
import 'package:PiliMax/pilimax/common/widgets/video_card/video_hero_tag.dart';
import 'package:PiliMax/models/common/badge_type.dart';
import 'package:PiliMax/models/common/video/source_type.dart';
import 'package:PiliMax/models/common/video/video_type.dart';
import 'package:PiliMax/models_new/download/bili_download_entry_info.dart';
import 'package:PiliMax/pilimax/models_new/download/download_collection.dart';
import 'package:PiliMax/pilimax/pages/download/utils/cache_update.dart';
import 'package:PiliMax/pages/common/multi_select/base.dart';
import 'package:PiliMax/pages/download/downloading/view.dart';
import 'package:PiliMax/pages/audio/view.dart';
import 'package:PiliMax/pilimax/pages/audio/offline_audio_queue.dart';
import 'package:PiliMax/services/download/download_service.dart';
import 'package:PiliMax/utils/duration_utils.dart';
import 'package:PiliMax/utils/extension/num_ext.dart';
import 'package:PiliMax/utils/image_utils.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/utils/path_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;

class DetailItem extends StatelessWidget {
  const DetailItem({
    super.key,
    required this.entry,
    this.progress,
    required this.downloadService,
    this.onDelete,
    this.onDeleteRequested,
    required this.showTitle,
    this.isCurr = false,
    this.playContext,
    this.audioEntries,
    this.deleteLabel = '删除',
    this.deleteConfirmText,
    this.customOnLongPress,
    this.extraMoreItemsBuilder,
    this.enableTap = true,
    this.showMoreButton = true,
    //
    required this.controller,
    this.checked,
    this.onSelect,
  });

  final BiliDownloadEntryInfo entry;
  final ChangeNotifier? progress;
  final DownloadService downloadService;
  final VoidCallback? onDelete;
  final Future<void> Function(BuildContext context)? onDeleteRequested;
  final bool showTitle;
  final bool isCurr;
  final DownloadVideoPlayContext? playContext;
  final Iterable<BiliDownloadEntryInfo>? audioEntries;

  Future<void> _listenOffline(BuildContext context) async {
    final queue = OfflineAudioQueue.from(audioEntries ?? [entry], entry);
    if (queue == null) {
      SmartDialog.showToast('缓存音频文件不存在或不完整');
      return;
    }
    await AudioPage.toOfflineAudio(queue);
    if (!context.mounted) return;
    if (queue.openVideoOnExit case final selected?) {
      if (OfflineAudioQueue.source(selected) == null) return;
      await PageUtils.toVideoPage(
        aid: selected.avid,
        cid: selected.cid,
        title: selected.showTitle,
        cover: selected.cover,
        heroTag: identical(entry, selected) ? _heroTag : selected.heroTag,
        extraArguments: {
          'sourceType': SourceType.file,
          'entry': selected,
          'dirPath': selected.entryDirPath,
          ...?playContext?.toArguments(),
        },
      );
    }
    if (context.mounted) _refreshProgress(context);
  }

  void _refreshProgress(BuildContext context) {
    if (!context.mounted) return;
    Future.delayed(const Duration(milliseconds: 400), () {
      if (context.mounted) {
        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
        progress?.notifyListeners();
      }
    });
  }

  final String deleteLabel;
  final String? deleteConfirmText;
  final VoidCallback? customOnLongPress;
  final List<PopupMenuEntry<void>> Function(BuildContext context)?
  extraMoreItemsBuilder;
  final bool enableTap;
  final bool showMoreButton;
  //
  final MultiSelectBase controller;
  final bool? checked;
  final ValueChanged<BiliDownloadEntryInfo>? onSelect;

  String get _heroTag => VideoHeroTag.forItem(
    scope: 'download-detail',
    item: entry,
    contentId: entry.heroTag,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.colorScheme.outline;
    final cid = entry.source?.cid ?? entry.pageData?.cid;
    final canDel = onDelete != null || onDeleteRequested != null;
    final enableMultiSelect = controller.enableMultiSelect.value;
    void onLongPress() {
      if (enableMultiSelect) {
        return;
      }
      customOnLongPress?.call();
    }

    final coverFile = File(
      path.join(entry.entryDirPath, PathUtils.coverName),
    );
    final hasLocalCover = coverFile.existsSync();

    Widget buildCover(BoxConstraints constraints, {required bool forFlight}) {
      final maxWidth = constraints.maxWidth;
      final maxHeight = constraints.maxHeight;
      int? cacheWidth, cacheHeight;
      if (entry.pageData?.cacheWidth ?? false) {
        cacheWidth = maxWidth.cacheSize(context);
      } else {
        cacheHeight = maxHeight.cacheSize(context);
      }
      if (hasLocalCover) {
        return Image.file(
          coverFile,
          width: maxWidth,
          height: maxHeight,
          fit: BoxFit.cover,
          cacheWidth: cacheWidth,
          cacheHeight: cacheHeight,
          colorBlendMode: NetworkImgLayer.reduce ? BlendMode.modulate : null,
          color: NetworkImgLayer.reduce ? NetworkImgLayer.reduceLuxColor : null,
        );
      }
      return NetworkImgLayer(
        clip: false,
        src: entry.cover,
        width: maxWidth,
        height: maxHeight,
        cacheWidth: entry.pageData?.cacheWidth,
        fadeInDuration: forFlight
            ? Duration.zero
            : const Duration(milliseconds: 120),
        fadeOutDuration: forFlight
            ? Duration.zero
            : const Duration(milliseconds: 120),
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: VideoDetailTransitionSource(
        tag: _heroTag,
        layout: VideoTransitionSourceLayout.horizontalRow,
        child: InkWell(
          onTap: enableTap
              ? () async {
                  if (!canDel) {
                    Get.to(const DownloadingPage());
                    return;
                  }
                  if (enableMultiSelect) {
                    (onSelect ?? controller.onSelect).call(entry);
                    return;
                  }
                  if (entry.isCompleted) {
                    await PageUtils.toVideoPage(
                      aid: entry.avid,
                      cid: cid!,
                      cover: entry.cover,
                      title: entry.showTitle,
                      isVertical: switch (entry.pageData) {
                        final pageData?
                            when pageData.width > 0 && pageData.height > 0 =>
                          pageData.isVertical,
                        _ => null,
                      },
                      heroTag: _heroTag,
                      extraArguments: {
                        'sourceType': SourceType.file,
                        'entry': entry,
                        'dirPath': entry.entryDirPath,
                        ...?playContext?.toArguments(),
                      },
                    );
                    if (context.mounted) _refreshProgress(context);
                  } else {
                    downloadService.toggleDownload(entry);
                  }
                }
              : null,
          onLongPress: enableTap && customOnLongPress != null
              ? onLongPress
              : null,
          onSecondaryTap:
              !enableTap || PlatformUtils.isMobile || customOnLongPress == null
              ? null
              : onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Style.safeSpace,
              vertical: 5,
            ),
            child: Row(
              spacing: 10,
              children: [
                VideoDetailHero.source(
                  clipStaticChild: true,
                  flightChild: AspectRatio(
                    aspectRatio: Style.aspectRatio,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return buildCover(constraints, forFlight: true);
                      },
                    ),
                  ),
                  flightOverlays: <VideoDetailHeroFlightOverlay>[
                    if (entry.audioOnly || entry.videoQuality != null)
                      VideoDetailHeroFlightOverlay(
                        right: 6.0,
                        top: 6.0,
                        child: PBadge(
                          isStack: false,
                          text: entry.qaBadgeText,
                          type: PBadgeType.gray,
                        ),
                      ),
                    if (progress != null)
                      VideoDetailHeroFlightOverlay(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: ListenableBuilder(
                          listenable: progress!,
                          builder: (_, _) {
                            final watchProgress = GStorage.watchProgress.get(
                              cid.toString(),
                            );
                            if (watchProgress == null) {
                              return const SizedBox.shrink();
                            }
                            return VideoProgressIndicator(
                              color: theme.colorScheme.primary,
                              backgroundColor:
                                  theme.colorScheme.secondaryContainer,
                              progress: watchProgress / entry.totalTimeMilli,
                            );
                          },
                        ),
                      ),
                    if (progress != null)
                      VideoDetailHeroFlightOverlay(
                        right: 6,
                        bottom: 7,
                        child: ListenableBuilder(
                          listenable: progress!,
                          builder: (_, _) {
                            final watchProgress = GStorage.watchProgress.get(
                              cid.toString(),
                            );
                            return PBadge(
                              isStack: false,
                              text: watchProgress == null
                                  ? DurationUtils.formatDuration(
                                      entry.totalTimeMilli ~/ 1000,
                                    )
                                  : watchProgress >= entry.totalTimeMilli - 400
                                  ? '已看完'
                                  : '${DurationUtils.formatDuration(watchProgress ~/ 1000)}/'
                                        '${DurationUtils.formatDuration(entry.totalTimeMilli ~/ 1000)}',
                              type: PBadgeType.gray,
                            );
                          },
                        ),
                      )
                    else if (entry.totalTimeMilli != 0)
                      VideoDetailHeroFlightOverlay(
                        right: 6,
                        bottom: 7,
                        child: PBadge(
                          isStack: false,
                          text: DurationUtils.formatDuration(
                            entry.totalTimeMilli ~/ 1000,
                          ),
                          type: PBadgeType.gray,
                        ),
                      ),
                  ],
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AspectRatio(
                        aspectRatio: Style.aspectRatio,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            return buildCover(constraints, forFlight: false);
                          },
                        ),
                      ),
                      if (entry.audioOnly || entry.videoQuality != null)
                        PBadge(
                          text: entry.qaBadgeText,
                          right: 6.0,
                          top: 6.0,
                          type: PBadgeType.gray,
                        ),
                      if (progress != null)
                        ListenableBuilder(
                          listenable: progress!,
                          builder: (_, _) {
                            final progress = GStorage.watchProgress.get(
                              cid.toString(),
                            );
                            if (progress != null) {
                              return Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Column(
                                  crossAxisAlignment: .end,
                                  children: [
                                    Padding(
                                      padding: const .only(
                                        right: 6,
                                        bottom: 3,
                                      ),
                                      child: PBadge(
                                        isStack: false,
                                        text:
                                            progress >=
                                                entry.totalTimeMilli - 400
                                            ? '已看完'
                                            : '${DurationUtils.formatDuration(
                                                    progress ~/ 1000,
                                                  )}/'
                                                  '${DurationUtils.formatDuration(
                                                    entry.totalTimeMilli ~/ 1000,
                                                  )}',
                                        type: .gray,
                                      ),
                                    ),
                                    VideoProgressIndicator(
                                      color: theme.colorScheme.primary,
                                      backgroundColor:
                                          theme.colorScheme.secondaryContainer,
                                      progress: progress / entry.totalTimeMilli,
                                    ),
                                  ],
                                ),
                              );
                            }
                            return PBadge(
                              text: DurationUtils.formatDuration(
                                entry.totalTimeMilli ~/ 1000,
                              ),
                              right: 6.0,
                              bottom: 7.0,
                              type: PBadgeType.gray,
                            );
                          },
                        )
                      else if (entry.totalTimeMilli != 0)
                        PBadge(
                          text: DurationUtils.formatDuration(
                            entry.totalTimeMilli ~/ 1000,
                          ),
                          right: 6,
                          bottom: 7,
                          type: PBadgeType.gray,
                        ),
                      Positioned.fill(
                        child: selectMask(
                          theme.colorScheme,
                          checked ?? entry.checked,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Column(
                        spacing: 5,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          VideoDetailTransitionTitle(
                            text: showTitle ? entry.title : entry.showTitle,
                            style: TextStyle(
                              fontSize: theme.textTheme.bodyMedium!.fontSize,
                              height: 1.42,
                              letterSpacing: 0.3,
                            ),
                            maxLines: showTitle
                                ? entry.ep != null
                                      ? 1
                                      : 2
                                : 2,
                            textAlign: TextAlign.start,
                            overflow: TextOverflow.ellipsis,
                            child: Text(
                              showTitle ? entry.title : entry.showTitle,
                              textAlign: TextAlign.start,
                              style: TextStyle(
                                fontSize: theme.textTheme.bodyMedium!.fontSize,
                                height: 1.42,
                                letterSpacing: 0.3,
                              ),
                              maxLines: showTitle
                                  ? entry.ep != null
                                        ? 1
                                        : 2
                                  : 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (showTitle) ...[
                            if (entry.pageData?.part case final part?)
                              if (part != entry.title)
                                Text(
                                  part,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            if (entry.ep?.showTitle case final showTitle?)
                              Text(
                                showTitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ],
                      ),
                      if (entry.isCompleted) ...[
                        Positioned(
                          left: 0,
                          right: showMoreButton ? 29 : 0,
                          bottom: 0,
                          child: Text(
                            '${entry.totalBytes.formatSize}${entry.ownerName != null ? '  ${entry.ownerName}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.6,
                              color: outline,
                            ),
                          ),
                        ),
                        if (showMoreButton)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: _buildMoreBtn(context, theme),
                          ),
                      ] else
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: isCurr
                              ? activeProgress(theme)
                              : entryProgress(theme),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget activeProgress(ThemeData theme) {
    final status = entry.status;
    final color = status != DownloadStatus.pause
        ? theme.colorScheme.primary
        : theme.colorScheme.outline;
    return progressWidget(
      statusMsg: status.message,
      progressStr:
          status == DownloadStatus.downloading || status == DownloadStatus.pause
          ? '${entry.downloadedBytes.formatSize}/${entry.totalBytes.formatSize}'
          : '',
      progress: entry.totalBytes == 0
          ? 0
          : entry.downloadedBytes / entry.totalBytes,
      color: color,
      highlightColor: theme.highlightColor,
    );
  }

  Widget entryProgress(ThemeData theme) => progressWidget(
    statusMsg: entry.status.message,
    progressStr: entry.totalBytes == 0
        ? ''
        : '${entry.downloadedBytes.formatSize}/${entry.totalBytes.formatSize}',
    progress: entry.totalBytes == 0
        ? 0
        : entry.downloadedBytes / entry.totalBytes,
    color: theme.colorScheme.outline,
    highlightColor: theme.highlightColor,
  );

  Widget progressWidget({
    required String statusMsg,
    required String progressStr,
    required double progress,
    required Color color,
    required Color highlightColor,
  }) {
    return Column(
      spacing: 6,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              statusMsg,
              style: TextStyle(fontSize: 12, height: 1, color: color),
            ),
            Text(
              progressStr,
              style: TextStyle(fontSize: 12, height: 1, color: color),
            ),
          ],
        ),
        LinearProgressIndicator(
          // ignore: deprecated_member_use
          year2023: true,
          minHeight: 2.5,
          borderRadius: Style.mdRadius,
          color: color,
          backgroundColor: highlightColor,
          value: progress,
        ),
      ],
    );
  }

  Widget _buildMoreBtn(BuildContext context, ThemeData theme) {
    final canDel = onDelete != null || onDeleteRequested != null;
    return SizedBox(
      width: 29,
      height: 29,
      child: Builder(
        builder: (menuContext) => IconButton(
          constraints: const BoxConstraints.tightFor(width: 29, height: 29),
          padding: EdgeInsets.zero,
          icon: Icon(
            Icons.more_vert_outlined,
            color: theme.colorScheme.outline,
            size: 18,
          ),
          onPressed: () {
            showStaticPositionMenu<void>(
              context: menuContext,
              items: [
                PopupMenuItem(
                  height: 38,
                  child: const Text('查看详情页', style: TextStyle(fontSize: 13)),
                  onTap: () {
                    if (entry.ep case final ep?) {
                      if (ep.from == VideoType.pugv.name) {
                        PageUtils.viewPugv(
                          seasonId: entry.seasonId,
                          epId: ep.episodeId,
                          heroTag: _heroTag,
                          cover: entry.cover,
                          title: entry.showTitle,
                        );
                      } else {
                        PageUtils.viewPgc(
                          seasonId: entry.seasonId,
                          epId: ep.episodeId,
                          heroTag: _heroTag,
                          cover: entry.cover,
                          title: entry.showTitle,
                        );
                      }
                      return;
                    }
                    PageUtils.toVideoPage(
                      aid: entry.avid,
                      bvid: entry.bvid,
                      cid: entry.cid,
                      epId: entry.ep?.episodeId,
                      title: entry.title,
                      cover: entry.cover,
                      heroTag: _heroTag,
                    );
                  },
                ),
                if (canDel && entry.isCompleted)
                  PopupMenuItem(
                    height: 38,
                    child: const Text('听音频', style: TextStyle(fontSize: 13)),
                    onTap: () => _listenOffline(context),
                  ),
                if (PlatformUtils.isDesktop)
                  PopupMenuItem(
                    height: 38,
                    child: const Text(
                      '打开本地文件夹',
                      style: TextStyle(fontSize: 13),
                    ),
                    onTap: () async {
                      try {
                        final String executable;
                        if (Platform.isWindows) {
                          executable = 'explorer';
                        } else if (Platform.isMacOS) {
                          executable = 'open';
                        } else if (Platform.isLinux) {
                          executable = 'xdg-open';
                        } else {
                          throw UnimplementedError();
                        }
                        if (Platform.isLinux) {
                          await Process.start(executable, [
                            entry.entryDirPath,
                          ], mode: ProcessStartMode.detached);
                        } else {
                          await Process.run(executable, [entry.entryDirPath]);
                        }
                      } catch (e) {
                        SmartDialog.showToast(e.toString());
                      }
                    },
                  ),
                if (entry.ownerId case final mid?)
                  PopupMenuItem(
                    height: 38,
                    child: Text(
                      '访问${entry.ownerName != null ? '：${entry.ownerName}' : '用户主页'}',
                      style: const TextStyle(fontSize: 13),
                    ),
                    onTap: () => Get.toNamed('/member?mid=$mid'),
                  ),
                if (canDel && Platform.isAndroid)
                  PopupMenuItem(
                    height: 38,
                    child: const Text('导出', style: TextStyle(fontSize: 13)),
                    onTap: () async {
                      if (!await ImageUtils.checkPermissionDependOnSdkInt()) {
                        return;
                      }
                      final title = entry.showTitle;
                      SmartDialog.show(
                        tag: 'export',
                        clickMaskDismiss: false,
                        builder: (_) => _ExportDialog(title: title),
                        maskColor: Colors.black.withValues(alpha: 0.35),
                      );
                      try {
                        final dest = await DownloadService.exportEntry(entry, (
                          progress,
                        ) {
                          _ExportDialog.progressNotifier.value = progress;
                        });
                        SmartDialog.showToast('已导出到 $dest');
                      } catch (e) {
                        SmartDialog.showToast('导出失败: $e');
                      } finally {
                        SmartDialog.dismiss(tag: 'export');
                      }
                    },
                  ),
                ...?extraMoreItemsBuilder?.call(menuContext),
                if (canDel) const PopupMenuDivider(height: 8),
                if (canDel)
                  PopupMenuItem(
                    height: 38,
                    child: Text(
                      deleteLabel,
                      style: const TextStyle(fontSize: 13),
                    ),
                    onTap: () {
                      if (onDeleteRequested != null) {
                        onDeleteRequested!(menuContext);
                        return;
                      }
                      showConfirmDialog(
                        context: menuContext,
                        title: Text(deleteConfirmText ?? '确定删除该视频？'),
                        onConfirm: onDelete,
                      );
                    },
                  ),
                if (canDel && entry.isCompleted)
                  PopupMenuItem(
                    height: 38,
                    child: const Text('更新缓存信息', style: TextStyle(fontSize: 13)),
                    onTap: () => showDownloadUpdateMenu(
                      context: context,
                      downloadService: downloadService,
                      entries: [entry],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ExportDialog extends StatelessWidget {
  _ExportDialog({required this.title}) {
    progressNotifier.value = 0;
  }

  static final progressNotifier = ValueNotifier<double>(0);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '正在导出',
                style: TextStyle(
                  fontSize: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              ValueListenableBuilder<double>(
                valueListenable: progressNotifier,
                builder: (_, progress, _) {
                  return Column(
                    children: [
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(2),
                        trackGap: 0,
                        stopIndicatorRadius: 0,
                        color: theme.colorScheme.primary,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${(progress * 100).toStringAsFixed(0)}%',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
