import 'package:PiliMax/common/widgets/slotted_helper.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult;
import 'package:flutter/widgets.dart';

const _superChatInset = 25.0;

enum _LivePlayerSlot { player, superChat }

class LivePlayerLayout
    extends SlottedMultiChildRenderObjectWidget<_LivePlayerSlot, RenderBox> {
  const LivePlayerLayout({
    super.key,
    this.superChat,
    required this.superChatWidth,
    required this.paddingLeft,
    required this.player,
  });

  final Widget? superChat;
  final double superChatWidth;
  final double paddingLeft;
  final Widget player;

  @override
  Widget? childForSlot(_LivePlayerSlot slot) => switch (slot) {
    .player => player,
    .superChat => superChat,
  };

  @override
  _RenderLivePlayerLayout createRenderObject(BuildContext context) =>
      _RenderLivePlayerLayout(
        superChatWidth: superChatWidth,
        paddingLeft: paddingLeft,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderLivePlayerLayout renderObject,
  ) {
    renderObject
      ..superChatWidth = superChatWidth
      ..paddingLeft = paddingLeft;
  }

  @override
  Iterable<_LivePlayerSlot> get slots => _LivePlayerSlot.values;
}

class _RenderLivePlayerLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_LivePlayerSlot, RenderBox> {
  RenderBox? get superChat => childForSlot(.superChat);
  RenderBox get player => childForSlot(.player)!;

  _RenderLivePlayerLayout({
    required this._superChatWidth,
    required this._paddingLeft,
  });

  double _superChatWidth;
  set superChatWidth(double value) {
    if (_superChatWidth == value) return;
    _superChatWidth = value;
    markNeedsLayout();
  }

  double _paddingLeft;
  set paddingLeft(double value) {
    if (_paddingLeft == value) return;
    _paddingLeft = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    size = constraints.biggest;

    final player = this.player..layout(constraints);
    setOffset(player, .zero);

    final superChat = this.superChat;
    if (superChat != null) _layoutSuperChat(superChat);
  }

  void _layoutSuperChat(RenderBox superChat) {
    final superChatSize =
        (superChat..layout(
              BoxConstraints.tightFor(width: _superChatWidth),
              parentUsesSize: true,
            ))
            .size;
    setOffset(
      superChat,
      Offset(
        _superChatInset + _paddingLeft,
        size.height - superChatSize.height - _superChatInset,
      ),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    context.paintChild(player, getOffset(player) + offset);
    final superChat = this.superChat;
    if (superChat != null) {
      context.paintChild(superChat, getOffset(superChat) + offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final superChat = this.superChat;
    if (superChat != null && onHitTest(superChat, result, position: position)) {
      return true;
    }
    return onHitTest(player, result, position: position);
  }
}
// ignore_for_file: library_private_types_in_public_api
