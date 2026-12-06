import 'package:PiliMax/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliMax/pages/sponsor_block/block_mixin.dart';
import 'package:PiliMax/utils/duration_utils.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

typedef _SegmentAction = ({LocalAdSegment segment, bool skip});

Future<void> showLocalAdSegmentsDialog(
  BuildContext context, {
  required List<LocalAdSegment> Function() segments,
  required bool Function() isLoading,
  required bool Function() refreshFailed,
  required Future<void> Function() onRefresh,
  required int? Function() durationMs,
  required bool Function() isCurrent,
  required bool Function(LocalAdSegment) canJump,
  required Future<void> Function(LocalAdSegment) onPreview,
  required Future<void> Function(LocalAdSegment) onSkip,
}) async {
  final action = await showDialog<_SegmentAction>(
    context: context,
    builder: (context) => Obx(() {
      final loading = isLoading();
      final failed = refreshFailed();
      final current = isCurrent();
      final currentSegments = current ? segments() : const <LocalAdSegment>[];
      final duration = current ? durationMs() : null;
      final markerColor = Pref.localAdMarkerColor;
      final autoSkip = Pref.localAdAutoSkip;
      final colorScheme = ColorScheme.of(context);

      return AlertDialog(
        title: const Text('本地广告片段'),
        scrollable: true,
        content: SizedBox(
          width: 360,
          child: !current
              ? const Text('视频已切换')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (currentSegments.isNotEmpty) ...[
                      if (duration != null && duration > 0) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: ColoredBox(
                            color: colorScheme.surfaceContainerHighest,
                            child: SegmentProgressBar(
                              height: 6,
                              segments: [
                                for (final item in currentSegments)
                                  Segment(
                                    start: (item.segment.$1 / duration).clamp(
                                      0.0,
                                      1.0,
                                    ),
                                    end: (item.segment.$2 / duration).clamp(
                                      0.0,
                                      1.0,
                                    ),
                                    color: markerColor,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      for (final item in currentSegments)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.circle,
                            size: 10,
                            color: markerColor,
                          ),
                          title: Text(
                            '${_formatSegmentTime(item.segment.$1)} 至 ${_formatSegmentTime(item.segment.$2)}',
                          ),
                          subtitle: Text(
                            '${item.evidenceLabel} · '
                            '${autoSkip && item.candidate.autoEligible && !item.hasSkipped ? '自动跳过一次' : '手动跳过'}',
                          ),
                          onTap: canJump(item)
                              ? () => Navigator.pop(context, (
                                  segment: item,
                                  skip: false,
                                ))
                              : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: '跳至片段起点',
                                icon: const Icon(Icons.skip_previous_rounded),
                                onPressed: canJump(item)
                                    ? () => Navigator.pop(context, (
                                        segment: item,
                                        skip: false,
                                      ))
                                    : null,
                              ),
                              IconButton(
                                tooltip: '跳至片段结束',
                                icon: const Icon(Icons.skip_next_rounded),
                                onPressed: canJump(item)
                                    ? () => Navigator.pop(context, (
                                        segment: item,
                                        skip: true,
                                      ))
                                    : null,
                              ),
                            ],
                          ),
                        ),
                    ],
                    if (loading) ...[
                      const Text('正在识别广告片段…'),
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(),
                    ] else if (failed)
                      Text(
                        currentSegments.isEmpty
                            ? '部分识别数据暂不可用，请重试'
                            : '部分识别数据刷新失败，已保留可用片段',
                      )
                    else if (currentSegments.isEmpty)
                      const Text('当前视频未识别到可跳过的广告片段'),
                  ],
                ),
        ),
        actions: [
          if (current)
            TextButton.icon(
              onPressed: loading ? null : onRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('刷新片段'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      );
    }),
  );
  if (action == null || !isCurrent()) return;
  if (action.skip) {
    await onSkip(action.segment);
  } else {
    await onPreview(action.segment);
  }
}

String _formatSegmentTime(int milliseconds) => DurationUtils.formatDuration(
  milliseconds % 1000 == 0 ? milliseconds ~/ 1000 : milliseconds / 1000,
);
