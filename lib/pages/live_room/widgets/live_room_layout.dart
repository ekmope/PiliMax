import 'dart:math' as math;

import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/common/widgets/slotted_helper.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, RenderObjectVisitor;
import 'package:material_ui/material_ui.dart';

enum _LiveRoomSlot { chat, appBar, player, input, background }

enum _LiveRoomLayoutType { portraitVertical, portraitHorizontal, landscape }

const _inputHeight = 70.0;
const _maxChatWidth = 400.0;

class LiveRoomLayout
    extends SlottedMultiChildRenderObjectWidget<_LiveRoomSlot, RenderBox> {
  const LiveRoomLayout({
    super.key,
    required this.chat,
    required this.appBar,
    required this.player,
    required this.input,
    required this.background,
    required this.padding,
    required this.isVertical,
    required this.isPortrait,
    required this.isFullScreen,
    this.hasExternalAppBar = false,
  });

  final Widget chat;
  final Widget appBar;
  final Widget player;
  final Widget input;
  final Widget background;
  final EdgeInsets padding;
  final bool isVertical;
  final bool isPortrait;
  final bool isFullScreen;
  final bool hasExternalAppBar;

  @override
  Iterable<_LiveRoomSlot> get slots => _LiveRoomSlot.values;

  @override
  Widget? childForSlot(_LiveRoomSlot slot) => switch (slot) {
    .chat => chat,
    .appBar => appBar,
    .player => player,
    .input => input,
    .background => background,
  };

  @override
  _RenderLiveRoomLayout createRenderObject(BuildContext context) =>
      _RenderLiveRoomLayout(
        padding: padding,
        isVertical: isVertical,
        isPortrait: isPortrait,
        isFullScreen: isFullScreen,
        hasExternalAppBar: hasExternalAppBar,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderLiveRoomLayout renderObject,
  ) {
    renderObject
      ..padding = padding
      ..isVertical = isVertical
      ..isPortrait = isPortrait
      ..isFullScreen = isFullScreen
      ..hasExternalAppBar = hasExternalAppBar;
  }
}

class _RenderLiveRoomLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_LiveRoomSlot, RenderBox> {
  RenderBox get chat => childForSlot(.chat)!;
  RenderBox get appBar => childForSlot(.appBar)!;
  RenderBox get player => childForSlot(.player)!;
  RenderBox get input => childForSlot(.input)!;
  RenderBox get background => childForSlot(.background)!;

  _RenderLiveRoomLayout({
    required this._padding,
    required this._isVertical,
    required this._isPortrait,
    required this._isFullScreen,
    required this._hasExternalAppBar,
  });

  EdgeInsets _padding;
  set padding(EdgeInsets value) {
    if (_padding == value) return;
    _padding = value;
    markNeedsLayout();
  }

  bool _isVertical;
  set isVertical(bool value) {
    if (_isVertical == value) return;
    _isVertical = value;
    markNeedsLayout();
  }

  bool _isPortrait;
  set isPortrait(bool value) {
    if (_isPortrait == value) return;
    _isPortrait = value;
    markNeedsLayout();
  }

  bool _isFullScreen;
  set isFullScreen(bool value) {
    if (_isFullScreen == value) return;
    _isFullScreen = value;
    markNeedsLayout();
  }

  bool _hasExternalAppBar;
  set hasExternalAppBar(bool value) {
    if (_hasExternalAppBar == value) return;
    _hasExternalAppBar = value;
    markNeedsLayout();
  }

  Size _appBarSize = Size.zero;

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    size = constraints.biggest;

    background.layout(constraints);
    setOffset(background, .zero);

    final appBarHeight = _hasExternalAppBar
        ? 0.0
        : _isFullScreen
        ? (_isPortrait ? _padding.top : 0.0)
        : _padding.top + kToolbarHeight;
    _appBarSize = Size(maxWidth, appBarHeight);
    appBar.layout(BoxConstraints.tight(_appBarSize));
    setOffset(appBar, .zero);

    final layoutType = !_isPortrait
        ? _LiveRoomLayoutType.landscape
        : _isVertical
        ? _LiveRoomLayoutType.portraitVertical
        : _LiveRoomLayoutType.portraitHorizontal;

    double inputHeight = 0.0;
    switch (layoutType) {
      case _LiveRoomLayoutType.portraitVertical:
        if (!_isFullScreen) {
          inputHeight = _inputHeight + _padding.bottom;
          input.layout(
            BoxConstraints.tightFor(width: maxWidth, height: inputHeight),
          );
          setOffset(input, Offset(0.0, maxHeight - inputHeight));
        }

        final playerHeight = maxHeight - _appBarSize.height - inputHeight;
        player.layout(
          BoxConstraints.tightFor(width: maxWidth, height: playerHeight),
        );
        setOffset(player, Offset(0.0, _appBarSize.height));

        if (!_isFullScreen) {
          final chatHeight = maxHeight * 0.32;
          chat.layout(
            BoxConstraints.tightFor(width: maxWidth, height: chatHeight),
          );
          setOffset(
            chat,
            Offset(0.0, maxHeight - inputHeight - 55.0 - chatHeight),
          );
        }

      case _LiveRoomLayoutType.portraitHorizontal:
        final playerHeight = _isFullScreen
            ? maxHeight - _appBarSize.height
            : maxWidth / Style.aspectRatio16x9;
        player.layout(
          BoxConstraints.tightFor(width: maxWidth, height: playerHeight),
        );
        setOffset(player, Offset(0.0, _appBarSize.height));

        if (!_isFullScreen) {
          inputHeight = _inputHeight + _padding.bottom;
          input.layout(
            BoxConstraints.tightFor(width: maxWidth, height: inputHeight),
          );
          setOffset(input, Offset(0.0, maxHeight - inputHeight));

          final chatTop = _appBarSize.height + playerHeight;
          chat.layout(
            BoxConstraints.tightFor(
              width: maxWidth,
              height: math.max(
                0.0,
                maxHeight - chatTop - inputHeight,
              ),
            ),
          );
          setOffset(chat, Offset(0.0, chatTop));
        }

      case _LiveRoomLayoutType.landscape:
        double playerWidth;
        double playerHeight;
        double rightWidth;
        if (_isFullScreen) {
          playerWidth = maxWidth;
          playerHeight = maxHeight;
          rightWidth = 0.0;
        } else {
          final availableScreenHeight =
              maxHeight +
              (_hasExternalAppBar ? _padding.top + kToolbarHeight : 0.0);
          playerWidth =
              clampDouble(
                availableScreenHeight / maxWidth * 1.08,
                0.56,
                0.7,
              ) *
              maxWidth;
          rightWidth = math.max(
            0.0,
            math.min(
              _maxChatWidth,
              maxWidth - playerWidth - _padding.horizontal,
            ),
          );
          playerWidth = maxWidth - rightWidth - _padding.horizontal;
          playerHeight = maxHeight - _appBarSize.height;
        }

        player.layout(
          BoxConstraints.tightFor(
            width: playerWidth,
            height: playerHeight,
          ),
        );
        setOffset(
          player,
          Offset(
            _isFullScreen ? 0.0 : _padding.left,
            _appBarSize.height,
          ),
        );

        if (!_isFullScreen) {
          inputHeight = _inputHeight + _padding.bottom;
          input.layout(
            BoxConstraints.tightFor(width: rightWidth, height: inputHeight),
          );
          final sidePanelLeft = _padding.left + playerWidth;
          setOffset(input, Offset(sidePanelLeft, maxHeight - inputHeight));

          final chatTop = _appBarSize.height;
          chat.layout(
            BoxConstraints.tightFor(
              width: rightWidth,
              height: math.max(0.0, maxHeight - chatTop - inputHeight),
            ),
          );
          setOffset(chat, Offset(sidePanelLeft, chatTop));
        }
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void paintChild(RenderBox child) {
      context.paintChild(child, getOffset(child) + offset);
    }

    if (!_isFullScreen) {
      paintChild(background);
      paintChild(input);
    }
    paintChild(player);
    if (_appBarSize.height > 0) paintChild(appBar);
    if (!_isFullScreen) paintChild(chat);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_isFullScreen) {
      return onHitTest(player, result, position: position);
    }
    for (final child in children) {
      if (onHitTest(child, result, position: position)) return true;
    }
    return false;
  }

  @override
  void visitChildren(RenderObjectVisitor visitor) {
    if (_isFullScreen) {
      visitor(player);
      if (_appBarSize.height > 0) visitor(appBar);
      return;
    }
    super.visitChildren(visitor);
  }
}
// ignore_for_file: library_private_types_in_public_api
