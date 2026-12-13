// ignore_for_file: library_private_types_in_public_api, prefer_initializing_formals

import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderProxyBox, BoxHitTestResult;
import 'package:flutter/widgets.dart';

const _screenshotPadding = 5.0;
const _screenshotMargin = 12.0;

class ScreenshotLayout extends SingleChildRenderObjectWidget {
  const ScreenshotLayout({
    super.key,
    required super.child,
    required this.color,
  });

  final Color color;

  @override
  _RenderScreenshotLayout createRenderObject(BuildContext context) =>
      _RenderScreenshotLayout(color: color);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderScreenshotLayout renderObject,
  ) {
    renderObject.color = color;
  }
}

class _RenderScreenshotLayout extends RenderProxyBox {
  _RenderScreenshotLayout({required Color color}) : _color = color;

  Color _color;
  set color(Color value) {
    if (_color == value) return;
    _color = value;
    markNeedsPaint();
  }

  Offset _offset = Offset.zero;

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;
    final childWidth = math.min(size.width / 3, 350.0);
    child!.layout(
      BoxConstraints(maxWidth: childWidth),
      parentUsesSize: true,
    );
    _offset = Offset(
      size.width - child!.size.width - _screenshotMargin,
      (size.height - child!.size.height) / 2,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final childRect = _offset & child!.size;
    context.canvas.drawRect(
      childRect.inflate(_screenshotPadding).shift(offset),
      Paint()..color = _color,
    );
    context.paintChild(child!, offset + _offset);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintOffset(
      offset: _offset,
      position: position,
      hitTest: (BoxHitTestResult result, Offset transformed) {
        final withinImage =
            transformed.dx >= 0.0 &&
            transformed.dx < child!.size.width &&
            transformed.dy >= 0.0 &&
            transformed.dy < child!.size.height;
        if (withinImage) {
          return child!.hitTest(result, position: transformed);
        }
        return transformed.dx >= -_screenshotPadding &&
            transformed.dx <= child!.size.width + _screenshotPadding &&
            transformed.dy >= -_screenshotPadding &&
            transformed.dy <= child!.size.height + _screenshotPadding;
      },
    );
  }

  @override
  void applyPaintTransform(covariant RenderObject child, Matrix4 transform) {
    transform.translateByDouble(_offset.dx, _offset.dy, 0.0, 1.0);
  }
}
