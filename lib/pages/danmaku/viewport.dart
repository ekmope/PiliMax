import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/widgets.dart';

/// Both video and live use the mask-region fork. The player supplies the
/// nominal video size, but the overlay may be inset or resized during PiP.
class DanmakuViewport<T> extends StatelessWidget {
  const DanmakuViewport({
    super.key,
    required this.size,
    required this.option,
    required this.createdController,
  });

  static const topInset = 4.0;

  final Size size;
  final DanmakuOption option;
  final ValueChanged<DanmakuController<T>> createdController;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) => DanmakuScreen<T>(
      size: constraints.constrain(size),
      option: option,
      createdController: createdController,
    ),
  );
}
