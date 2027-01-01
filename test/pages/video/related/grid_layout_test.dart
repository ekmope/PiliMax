import 'package:PiliMax/pages/video/related/grid_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('relatedVideoColumnCount', () {
    test('waits until a two-column layout has readable card widths', () {
      expect(
        relatedVideoColumnCount(
          width: 599,
          preferredSmallCardWidth: 240,
          textScale: 1,
        ),
        1,
      );
      expect(
        relatedVideoColumnCount(
          width: 600,
          preferredSmallCardWidth: 240,
          textScale: 1,
        ),
        2,
      );
    });

    test('raises the minimum width with accessibility text scaling', () {
      expect(
        relatedVideoColumnCount(
          width: 600,
          preferredSmallCardWidth: 240,
          textScale: 1.5,
        ),
        1,
      );
      expect(
        relatedVideoColumnCount(
          width: 900,
          preferredSmallCardWidth: 240,
          textScale: 1.5,
        ),
        2,
      );
    });

    test('reserves the wider measured cover and metadata area', () {
      expect(
        relatedVideoColumnCount(
          width: 650,
          preferredSmallCardWidth: 240,
          textScale: 1,
          coverAndTextWidth: 330,
        ),
        1,
      );
      expect(
        relatedVideoColumnCount(
          width: 660,
          preferredSmallCardWidth: 240,
          textScale: 1,
          coverAndTextWidth: 330,
        ),
        2,
      );
    });

    test('uses one column for invalid or undersized constraints', () {
      expect(
        relatedVideoColumnCount(
          width: double.nan,
          preferredSmallCardWidth: 240,
          textScale: 1,
        ),
        1,
      );
      expect(
        relatedVideoColumnCount(
          width: 200,
          preferredSmallCardWidth: 0,
          textScale: 1,
        ),
        1,
      );
    });
  });
}
