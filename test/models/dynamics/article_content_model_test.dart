import 'package:PiliMax/models/dynamics/article_content_model.dart';
import 'package:flutter/foundation.dart' show Brightness;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses link nodes and uses style font level', () {
    final node = Node.fromJson({
      'type': 'TEXT_NODE_TYPE_LINK',
      'link': {
        'show_text': '打开链接',
        'link': 'https://example.com/watch?v=1',
        'style': {'font_level': 'small', 'bold': true},
      },
    });

    expect(node.link?.showText, '打开链接');
    expect(node.link?.link, 'https://example.com/watch?v=1');
    expect(node.link?.style?.bold, isTrue);
    expect(node.link?.effectiveFontSize, 13);
  });

  test('parses regular and CSS variable fallback colors safely', () {
    final word = Word.fromJson({
      'words': '主题色',
      'color': ' #13579B ',
      'dark_color': 'var(--Re6, #E23D3D)',
    });

    expect(word.color, 0xFF13579B);
    expect(word.darkColor, 0xFFE23D3D);
    expect(word.adaptiveColor(Brightness.light), 0xFF13579B);
    expect(word.adaptiveColor(Brightness.dark), 0xFFE23D3D);
  });

  test('dark color falls back to regular color when omitted', () {
    final word = Word.fromJson({'color': '#123456'});
    expect(word.adaptiveColor(Brightness.dark), 0xFF123456);
  });

  test('invalid colors and CSS variables without fallback are ignored', () {
    final word = Word.fromJson({
      'color': 'var(--primary)',
      'dark_color': 'var(--Re6, not-a-color)',
    });

    expect(word.color, isNull);
    expect(word.darkColor, isNull);
    expect(word.adaptiveColor(Brightness.dark), isNull);
  });

  test(
    'style font level overrides node font level unless font size is set',
    () {
      final styleLevel = Word.fromJson({
        'font_level': 'small',
        'style': {'font_level': 'xxLarge'},
      });
      final explicitSize = Word.fromJson({
        'font_size': 19,
        'font_level': 'small',
        'style': {'font_level': 'xxLarge'},
      });

      expect(styleLevel.effectiveFontSize, 24);
      expect(explicitSize.effectiveFontSize, 19);
    },
  );

  test('missing link fields stay nullable', () {
    final link = Link.fromJson(const {});
    expect(link.showText, isNull);
    expect(link.link, isNull);
    expect(link.style, isNull);
    expect(link.effectiveFontSize, 16);
  });
}
