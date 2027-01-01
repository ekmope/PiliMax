import 'package:PiliMax/models/dynamics/article_content_model.dart';
import 'package:PiliMax/pages/article/widgets/opus_content.dart';
import 'package:PiliMax/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

ArticleContentModel _paragraph(List<Map<String, Object?>> nodes) =>
    ArticleContentModel.fromJson({
      'para_type': 1,
      'text': {'nodes': nodes},
    });

TextSpan? _findTextSpan(InlineSpan span, String text) {
  if (span is! TextSpan) return null;
  if (span.text == text) return span;
  for (final child in span.children ?? const <InlineSpan>[]) {
    final match = _findTextSpan(child, text);
    if (match != null) return match;
  }
  return null;
}

Future<TextSpan> _renderAndFind(
  WidgetTester tester, {
  required Brightness brightness,
  required List<Map<String, Object?>> nodes,
  required String target,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: CustomScrollView(
          slivers: [
            OpusContent(
              opus: [_paragraph(nodes)],
              images: () => const [],
              maxWidth: 500,
              opusId: 'test-opus',
              reverse: false,
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final richText = tester
      .widgetList<RichText>(find.byType(RichText))
      .firstWhere(
        (widget) => widget.text.toPlainText().contains(target),
      );
  final result = _findTextSpan(richText.text, target);
  expect(result, isNotNull);
  return result!;
}

void main() {
  setUpAll(() {
    ThemeUtils.themeMode = ThemeMode.light;
    ThemeUtils.lightTheme = ThemeData.light();
    ThemeUtils.darkTheme = ThemeData.dark();
  });
  for (final brightness in Brightness.values) {
    testWidgets('uses the $brightness Opus word color', (tester) async {
      final span = await _renderAndFind(
        tester,
        brightness: brightness,
        nodes: [
          {
            'type': 'TEXT_NODE_TYPE_WORD',
            'word': {
              'words': '主题文字',
              'color': '#0055AA',
              'dark_color': '#E23D3D',
            },
          },
        ],
        target: '主题文字',
      );

      expect(
        span.style?.color,
        brightness == Brightness.dark
            ? const Color(0xFFE23D3D)
            : const Color(0xFF0055AA),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('renders link nodes and leaves incomplete links non-tappable', (
    tester,
  ) async {
    final valid = await _renderAndFind(
      tester,
      brightness: Brightness.light,
      nodes: [
        {
          'type': 'TEXT_NODE_TYPE_LINK',
          'link': {
            'show_text': '打开页面',
            'link': 'https://example.com/watch?v=1',
            'style': {'font_level': 'small', 'bold': true},
          },
        },
      ],
      target: '打开页面',
    );
    expect(valid.recognizer, isNotNull);
    expect(valid.style?.fontSize, 13);
    expect(valid.style?.fontWeight, FontWeight.bold);

    final incomplete = await _renderAndFind(
      tester,
      brightness: Brightness.light,
      nodes: [
        {
          'type': 'TEXT_NODE_TYPE_LINK',
          'link': {'show_text': '暂不可跳转'},
        },
      ],
      target: '暂不可跳转',
    );
    expect(incomplete.recognizer, isNull);
    expect(tester.takeException(), isNull);
  });
}
