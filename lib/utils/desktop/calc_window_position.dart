import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/extension/native_geometry_ext.dart';
import 'package:PiliMax/utils/desktop/window_bounds.dart';
import 'package:collection/collection.dart';
import 'package:flutter/rendering.dart' show Offset, Size;
import 'package:nativeapi/nativeapi.dart' as nativeapi;

const _displayManager = nativeapi.DisplayManager.instance;

({nativeapi.Rectangle bounds, bool shouldMaximize}) calcWindowBounds() {
  final windowSize = Pref.windowSize;
  final display = _currentDisplay();
  final position = calcWindowPosition(windowSize, display);
  return (
    bounds: nativeapi.Rectangle(
      x: position.dx,
      y: position.dy,
      width: windowSize.width,
      height: windowSize.height,
    ),
    shouldMaximize:
        display != null &&
        shouldMaximizeRestoredWindow(
          windowSize,
          display.size.toSize(),
        ),
  );
}

nativeapi.Display? _currentDisplay() {
  final displays = _displayManager.getAll();
  final cursorPosition = _displayManager.getCursorPosition().toOffset();
  return displays.firstWhereOrNull(
        (item) => (item.position.toOffset() & item.size.toSize()).contains(
          cursorPosition,
        ),
      ) ??
      _displayManager.getPrimary();
}

Offset calcWindowPosition(Size windowSize, [nativeapi.Display? targetDisplay]) {
  final display = targetDisplay ?? _currentDisplay();
  if (display == null) return Offset.zero;

  final workArea = display.workArea.toRect();
  final savedPosition = Pref.windowPosition;
  Offset? savedOffset;
  if (savedPosition != null) {
    try {
      final dx = savedPosition[0];
      final dy = savedPosition[1];
      if (dx.isFinite && dy.isFinite) {
        savedOffset = Offset(dx, dy);
      }
    } catch (_) {}
  }

  return calcWindowOffset(
    windowSize: windowSize,
    workArea: workArea,
    savedPosition: savedOffset,
  );
}
