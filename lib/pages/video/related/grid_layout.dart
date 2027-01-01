import 'dart:math' as math;

const relatedMinCardWidth = 300.0;

/// Returns a related-video grid column count while keeping cards readable.
///
/// [preferredSmallCardWidth] preserves the app's configured card density. The
/// 300 logical-pixel floor prevents two columns from becoming cramped, and
/// grows with accessibility text scaling.
int relatedVideoColumnCount({
  required double width,
  required double preferredSmallCardWidth,
  required double textScale,
  double coverAndTextWidth = 0,
}) {
  if (!width.isFinite || width <= 0) return 1;
  final preferredWidth =
      preferredSmallCardWidth.isFinite && preferredSmallCardWidth > 0
      ? preferredSmallCardWidth
      : 240.0;
  final effectiveTextScale = textScale.isFinite
      ? math.max(1.0, textScale).toDouble()
      : 1.0;
  final preferredColumns = (width / (preferredWidth * 2)).ceil();
  final minimum = math.max(
    relatedMinCardWidth * effectiveTextScale,
    coverAndTextWidth.isFinite ? coverAndTextWidth : 0.0,
  );
  final readableColumns = (width / minimum).floor();
  return math.max(1, math.min(preferredColumns, readableColumns)).toInt();
}
