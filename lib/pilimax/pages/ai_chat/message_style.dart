import 'package:PiliMax/utils/extension/theme_ext.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

MarkdownStyleSheet aiMessageStyle(ThemeData theme) {
  final colorScheme = theme.colorScheme;
  TextStyle heading(double size, double height) => TextStyle(
    inherit: false,
    fontSize: size,
    fontWeight: theme.bold,
    color: colorScheme.onSurface,
    height: height,
  );
  return MarkdownStyleSheet(
    p: TextStyle(
      inherit: false,
      fontSize: 15,
      fontWeight: theme.textTheme.bodyMedium?.fontWeight,
      height: 1.6,
      color: colorScheme.onSurfaceVariant,
    ),
    strong: TextStyle(fontWeight: theme.bold),
    h1: heading(20, 1.5),
    h2: heading(18, 1.5),
    h3: heading(16, 1.4),
    h4: heading(15, 1.4),
    h5: heading(15, 1.4),
    h6: heading(15, 1.4),
    a: TextStyle(
      color: colorScheme.primary,
      inherit: false,
    ),
    blockquote: TextStyle(
      inherit: false,
      fontSize: 15,
      height: 1.6,
      color: colorScheme.onSurfaceVariant,
    ),
    blockquoteDecoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          color: colorScheme.primary,
          width: 3,
        ),
      ),
    ),
    blockquotePadding: const EdgeInsets.only(left: 12),
    code: TextStyle(
      inherit: false,
      fontSize: 13,
      color: colorScheme.primary,
      backgroundColor: colorScheme.surfaceContainerHigh,
    ),
    codeblockDecoration: BoxDecoration(
      color: colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
    ),
    codeblockPadding: const EdgeInsets.all(12),
    listBullet: TextStyle(
      inherit: false,
      fontSize: 14,
      color: colorScheme.primary,
    ),
    listIndent: 24,
    blockSpacing: 8,
    tableHead: TextStyle(
      inherit: false,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: colorScheme.onSurface,
    ),
    tableBody: TextStyle(
      inherit: false,
      fontSize: 14,
      height: 1.5,
      color: colorScheme.onSurfaceVariant,
    ),
    tableHeadAlign: TextAlign.center,
    tableBorder: TableBorder.all(
      color: colorScheme.outlineVariant,
    ),
    tableCellsPadding: const EdgeInsets.symmetric(
      horizontal: 10,
      vertical: 6,
    ),
    tableHeadCellsPadding: const EdgeInsets.symmetric(
      horizontal: 10,
      vertical: 8,
    ),
    tableHeadCellsDecoration: BoxDecoration(
      color: colorScheme.surfaceContainerHigh,
    ),
    tableCellsDecoration: const BoxDecoration(),
    tablePadding: const EdgeInsets.only(bottom: 4),
    checkbox: TextStyle(
      inherit: false,
      fontSize: 14,
      color: colorScheme.primary,
    ),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(
        top: BorderSide(
          color: colorScheme.outlineVariant,
          width: 1,
        ),
      ),
    ),
  );
}
