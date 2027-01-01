import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Geometry shared by horizontal video cards and their paint-only placeholders.
abstract final class VideoCardHLayoutMetrics {
  static const double itemHeight = 110;
  static const double mainAxisSpacing = 2;
  static const double horizontalPadding = 12;
  static const double verticalPadding = 5;
  static const double thumbnailWidth = 160;
  static const double thumbnailHeight = 100;
  static const double contentGap = 10;
  static const double thumbnailRadius = 10;

  static const Size thumbnailSize = Size(thumbnailWidth, thumbnailHeight);
  static const EdgeInsets contentPadding = EdgeInsets.symmetric(
    horizontal: horizontalPadding,
    vertical: verticalPadding,
  );
  static const BorderRadius thumbnailBorderRadius = BorderRadius.all(
    Radius.circular(thumbnailRadius),
  );

  /// The normal 110-pixel row keeps a 160 by 100 cover. Taller related rows
  /// can grow with the text, but must leave room for the title and popup menu.
  static Size coverSize(double rowWidth, double rowHeight) {
    final available = math.max(
      0.0,
      rowWidth - 2 * horizontalPadding - contentGap,
    );
    final height = rowHeight.isFinite
        ? math.max(0.0, rowHeight - 2 * verticalPadding)
        : thumbnailHeight;
    const ratio = thumbnailWidth / thumbnailHeight;
    final textWidth = math.min(available * .6, math.max(86.0, available / 3));
    final width = math.min(height * ratio, available - textWidth);
    return Size(width, width / ratio);
  }
}

/// Reserve the same bounds for the loaded cover and its skeleton.
class VideoCardHRow extends StatelessWidget {
  const VideoCardHRow({
    super.key,
    required this.cover,
    required this.details,
  });

  final Widget cover;
  final Widget Function(double width) details;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = VideoCardHLayoutMetrics.coverSize(
        constraints.maxWidth,
        constraints.maxHeight,
      );
      final gap = size.isEmpty ? 0.0 : VideoCardHLayoutMetrics.contentGap;
      return Padding(
        padding: VideoCardHLayoutMetrics.contentPadding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.fromSize(size: size, child: cover),
            SizedBox(width: gap),
            Expanded(
              child: details(
                math.max(
                  0,
                  constraints.maxWidth -
                      VideoCardHLayoutMetrics.contentPadding.horizontal -
                      size.width -
                      gap,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
