// ignore_for_file: constant_identifier_names

import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_mode.dart'
    show kScreenRatio;
import 'package:flutter/rendering.dart' show BoxConstraints, EdgeInsets;

enum VideoLayoutType { V, HLV, HLH, SH, HS, SV }

/// Android can deliver landscape bounds before the portrait status bar inset
/// clears. Keep the Scaffold and the player's height on the same insets. The
/// controls still read the real cutout insets from their own MediaQuery.
final class VideoPageViewport {
  const VideoPageViewport({
    required this.height,
    required this.padding,
    required bool removeSafeArea,
    required bool android,
    required bool landscape,
    required bool fullscreen,
    bool enteringFullscreen = false,
  }) : fullscreen = fullscreen || (android && landscape && enteringFullscreen),
       hideAppBar =
           removeSafeArea ||
           (android && landscape && (fullscreen || enteringFullscreen));

  final double height;
  final EdgeInsets padding;
  final bool fullscreen;
  final bool hideAppBar;

  double get top => hideAppBar ? 0 : padding.top;
  double get bodyHeight => height - top;
  double get splitHeight => hideAppBar ? height : height - padding.vertical;
}

VideoLayoutType defineVideoLayoutType(
  BoxConstraints constraints, {
  required bool horizontalScreen,
  required bool isVertical,
}) {
  if (!horizontalScreen) return .V;

  final maxWidth = constraints.maxWidth;
  final maxHeight = constraints.maxHeight;
  if (maxWidth <= 0 || maxHeight <= 0) return .V;

  final ratio = maxWidth / maxHeight;
  if (ratio >= kScreenRatio) {
    if (isVertical) return .HLV;
    return ratio > 2.2 ? .SH : .HLH;
  }

  if (maxWidth / Style.aspectRatio16x9 < 0.4 * maxHeight) return .V;
  return isVertical ? .SV : .HS;
}
