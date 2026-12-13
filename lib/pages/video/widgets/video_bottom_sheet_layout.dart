// ignore_for_file: library_private_types_in_public_api, prefer_initializing_formals

import 'dart:math' as math;

import 'package:PiliMax/utils/extension/size_ext.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox, BoxHitTestResult;
import 'package:flutter/widgets.dart';

class VideoBottomSheetLayout extends SingleChildRenderObjectWidget {
  const VideoBottomSheetLayout({
    super.key,
    required this.maxWidth,
    required super.child,
  });

  final double maxWidth;

  @override
  _RenderVideoBottomSheetLayout createRenderObject(BuildContext context) =>
      _RenderVideoBottomSheetLayout(
        maxWidth: maxWidth,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderVideoBottomSheetLayout renderObject,
  ) {
    renderObject.maxWidth = maxWidth;
  }
}

class _RenderVideoBottomSheetLayout extends RenderProxyBox {
  _RenderVideoBottomSheetLayout({
    required double maxWidth,
  }) : _maxWidth = maxWidth;

  double _maxWidth;
  set maxWidth(double value) {
    if (_maxWidth == value) return;
    _maxWidth = value;
    markNeedsLayout();
  }

  Offset _offset = Offset.zero;

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;
    final isPortrait = size.isPortrait;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    final childWidth = isPortrait
        ? maxWidth
        : math.min(_maxWidth, maxWidth * 0.5);
    final childHeight = isPortrait ? maxHeight * 0.7 : maxHeight;

    child!.layout(
      BoxConstraints.tightFor(width: childWidth, height: childHeight),
      parentUsesSize: true,
    );
    _offset = Offset(maxWidth - childWidth, maxHeight - childHeight);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    context.paintChild(child!, offset + _offset);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintOffset(
      offset: _offset,
      position: position,
      hitTest: (BoxHitTestResult result, Offset transformed) =>
          child!.hitTest(result, position: transformed),
    );
  }

  @override
  void applyPaintTransform(covariant RenderObject child, Matrix4 transform) {
    transform.translateByDouble(_offset.dx, _offset.dy, 0.0, 1.0);
  }
}
