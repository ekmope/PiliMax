import 'package:PiliMax/common/skeleton/skeleton.dart';
import 'package:PiliMax/pilimax/common/widgets/video_card/video_card_h_layout_metrics.dart';
import 'package:material_ui/material_ui.dart';

class VideoCardHSkeleton extends StatelessWidget {
  const VideoCardHSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onInverseSurface;
    return Skeleton(
      child: SizedBox(
        height: VideoCardHLayoutMetrics.itemHeight,
        child: VideoCardHRow(
          cover: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: VideoCardHLayoutMetrics.thumbnailBorderRadius,
            ),
          ),
          details: (_) => Padding(
            padding: const .fromLTRB(0, 4, 6, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: Container(
                    color: color,
                    width: 40,
                    height: 13,
                  ),
                ),
                Flexible(
                  child: Container(
                    color: color,
                    width: 40,
                    height: 13,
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
