// ignore_for_file: constant_identifier_names

import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_mode.dart'
    show kScreenRatio;
import 'package:flutter/rendering.dart' show BoxConstraints;

enum VideoLayoutType { V, HLV, HLH, SH, HS, SV }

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
