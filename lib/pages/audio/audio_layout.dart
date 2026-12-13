// ignore_for_file: library_private_types_in_public_api, cascade_invocations

import 'dart:math' as math;

import 'package:PiliMax/common/widgets/slotted_helper.dart';
import 'package:PiliMax/utils/extension/size_ext.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter/widgets.dart';

enum _AudioLayoutSlot { info, controls }

class AudioLayout
    extends SlottedMultiChildRenderObjectWidget<_AudioLayoutSlot, RenderBox> {
  const AudioLayout({
    super.key,
    required this.info,
    required this.controls,
  });

  final Widget info;
  final Widget controls;

  @override
  Iterable<_AudioLayoutSlot> get slots => _AudioLayoutSlot.values;

  @override
  Widget? childForSlot(_AudioLayoutSlot slot) => switch (slot) {
    .info => info,
    .controls => controls,
  };

  @override
  _RenderAudioLayout createRenderObject(BuildContext context) =>
      _RenderAudioLayout();
}

class _RenderAudioLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_AudioLayoutSlot, RenderBox> {
  RenderBox get info => childForSlot(.info)!;
  RenderBox get controls => childForSlot(.controls)!;

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    final isPortrait = size.isPortrait;

    final info = this.info;
    final controls = this.controls;
    if (isPortrait) {
      const gap = 10.0;
      final controlsSize =
          (controls..layout(constraints.loosen(), parentUsesSize: true)).size;
      final infoHeight = math.max(0.0, maxHeight - controlsSize.height - gap);
      info.layout(
        BoxConstraints.tightFor(width: maxWidth, height: infoHeight),
      );
      setOffset(info, .zero);
      setOffset(controls, Offset(0.0, maxHeight - controlsSize.height));
    } else {
      final infoWidth = maxWidth / 2;
      info.layout(
        BoxConstraints.tightFor(width: infoWidth, height: maxHeight),
      );
      setOffset(info, .zero);

      final controlsSize =
          (controls..layout(
                BoxConstraints(
                  maxWidth: maxWidth - infoWidth,
                  maxHeight: maxHeight,
                ),
                parentUsesSize: true,
              ))
              .size;
      setOffset(
        controls,
        Offset(infoWidth, (maxHeight - controlsSize.height) / 2),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    context.paintChild(info, getOffset(info) + offset);
    context.paintChild(controls, getOffset(controls) + offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (onHitTest(controls, result, position: position)) return true;
    return onHitTest(info, result, position: position);
  }
}
