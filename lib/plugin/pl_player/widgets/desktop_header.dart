// ignore_for_file: library_private_types_in_public_api

import 'package:flutter/gestures.dart'
    show PanGestureRecognizer, HitTestTarget, HitTestEntry;
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/widgets.dart';

class DesktopHeader extends SingleChildRenderObjectWidget {
  const DesktopHeader({
    super.key,
    required this.onPanStart,
    required super.child,
  });

  final VoidCallback? onPanStart;

  @override
  _RenderDesktopHeader createRenderObject(BuildContext context) =>
      _RenderDesktopHeader(onPanStart: onPanStart);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderDesktopHeader renderObject,
  ) {
    renderObject.onPanStart = onPanStart;
  }
}

class _RenderDesktopHeader extends RenderProxyBox {
  _RenderDesktopHeader({required VoidCallback? onPanStart})
    : _onPanStart = onPanStart {
    if (onPanStart != null) _initGestureRecognizer();
  }

  VoidCallback? _onPanStart;
  set onPanStart(VoidCallback? value) {
    if (_onPanStart == value) return;
    _onPanStart = value;
    if (value == null) {
      _disposeGestureRecognizer();
    } else {
      _initGestureRecognizer();
    }
  }

  PanGestureRecognizer? _panGestureRecognizer;

  void _initGestureRecognizer() {
    _panGestureRecognizer ??= PanGestureRecognizer()
      ..onStart = (_) => _onPanStart?.call();
  }

  void _disposeGestureRecognizer() {
    _panGestureRecognizer
      ?..onStart = null
      ..dispose();
    _panGestureRecognizer = null;
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry<HitTestTarget> entry) {
    if (event is PointerDownEvent) {
      _panGestureRecognizer?.addPointer(event);
    }
  }

  @override
  bool hitTestSelf(Offset position) => _onPanStart != null;

  @override
  void dispose() {
    _onPanStart = null;
    _disposeGestureRecognizer();
    super.dispose();
  }
}
