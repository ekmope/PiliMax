import 'package:flutter/widgets.dart'
    show ScrollController, ScrollPosition, Curves;

extension ScrollControllerExt on ScrollController {
  // Attachment precedes layout. A page may be attached while its viewport or
  // scroll extents are still unavailable; skipping scrolling must not abort
  // the caller's refresh or navigation work.
  ScrollPosition? get _readyPosition {
    if (positions.length != 1) return null;
    final position = positions.single;
    if (!position.hasPixels ||
        !position.hasViewportDimension ||
        !position.hasContentDimensions) {
      return null;
    }
    if (!position.pixels.isFinite ||
        !position.viewportDimension.isFinite ||
        position.viewportDimension <= 0 ||
        !position.minScrollExtent.isFinite ||
        !position.maxScrollExtent.isFinite ||
        position.minScrollExtent > position.maxScrollExtent) {
      return null;
    }
    return position;
  }

  void animToTop() => animTo(0);

  void animTo(
    double offset, {
    Duration duration = const Duration(milliseconds: 500),
  }) {
    final position = _readyPosition;
    if (position == null || !offset.isFinite) return;
    if (duration <= Duration.zero ||
        (offset - position.pixels).abs() >= position.viewportDimension * 7) {
      position.jumpTo(offset);
    } else {
      position.animateTo(
        offset,
        duration: duration,
        curve: Curves.easeInOut,
      );
    }
  }

  void jumpToTop() {
    _readyPosition?.jumpTo(0);
  }
}
