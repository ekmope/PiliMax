// ignore_for_file: deprecated_member_use

import 'dart:io' show Directory;

import 'package:PiliMax/utils/extension/theme_ext.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'pilimax-font-weight-test-',
    );
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.buvid, 'test-buvid');
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('custom weight controls bold text and normal restores bold', () async {
    for (final weight in <FontWeight?>[null, .w100, .w400, .w900, null]) {
      await GStorage.setting.put(SettingBoxKey.appFontWeightV2, weight?.index);
      final theme = ThemeUtils.getThemeData(
        colorScheme: const .light(),
        isDynamic: false,
      );
      ThemeUtils.lightTheme = theme;
      ThemeUtils.themeMode = .light;
      expect(Pref.appFontWeight, weight ?? FontWeight.normal);
      final expected = weight == null || weight == .normal
          ? FontWeight.bold
          : weight;
      expect(theme.bold, expected);
      expect(ThemeUtils.theme.bold, expected);
    }
  });

  testWidgets('theme extension reaches child widgets', (tester) async {
    final theme = ThemeUtils.getThemeData(
      colorScheme: const .light(),
      isDynamic: false,
    );
    await tester.pumpWidget(MaterialApp(theme: theme, home: const Material()));
    expect(Theme.of(tester.element(find.byType(Material))).bold, theme.bold);
  });
}
