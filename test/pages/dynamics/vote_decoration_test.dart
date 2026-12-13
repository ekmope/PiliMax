import 'dart:ui' as ui;
import 'dart:typed_data' show ByteData;

import 'package:PiliMax/pages/dynamics/widgets/vote_decoration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<ByteData> _paint({required double percentage}) async {
  const size = Size(100, 40);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  VoteDecoration(
      color: const Color(0xFF1255AA),
      percentage: percentage,
      border: const Border.fromBorderSide(
        BorderSide(color: Colors.transparent, width: 0),
      ),
      borderRadius: const BorderRadius.all(Radius.circular(8)),
    ).createBoxPainter(() {})
    ..paint(
      canvas,
      Offset.zero,
      const ImageConfiguration(size: size, textDirection: TextDirection.ltr),
    )
    ..dispose();
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return data!;
}

int _alphaAt(ByteData image, int x, int y, {int width = 100}) =>
    image.getUint8((y * width + x) * 4 + 3);

void main() {
  test('narrow progress retains the corner radius and clips its end', () async {
    final image = await _paint(percentage: 0.05);

    expect(_alphaAt(image, 4, 0), lessThan(128));
    expect(_alphaAt(image, 4, 20), 255);
    expect(_alphaAt(image, 5, 20), 0);
  });

  test(
    'zero progress draws no fill and full progress fills the center',
    () async {
      final empty = await _paint(percentage: 0);
      final complete = await _paint(percentage: 1);

      expect(_alphaAt(empty, 50, 20), 0);
      expect(_alphaAt(complete, 50, 20), 255);
    },
  );

  test('out-of-range progress remains clamped', () async {
    final overfilled = await _paint(percentage: 2);

    expect(_alphaAt(overfilled, 99, 20), 255);
  });
}
