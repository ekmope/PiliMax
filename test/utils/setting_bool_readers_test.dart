import 'dart:io';

import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  test('布尔设置可在空库读取，单独写入目标键时每个读取器都返回对应值', () async {
    final directory = await Directory.systemTemp.createTemp('pilimax-bools-');
    try {
      Hive.init(directory.path);
      final settings = await Hive.openBox<dynamic>('setting');
      GStorage.setting = settings;
      const androidOnly = {
        SettingBoxKey.biliSendCommAntifraud,
        SettingBoxKey.enableHttpRange,
      };
      for (final key in Pref.settingBoolKeys) {
        await settings.clear();
        final initial = Pref.settingBool(key);
        for (final value in [!initial, initial]) {
          await settings.clear();
          await settings.put(key, value);
          final effective =
              value && (Platform.isAndroid || !androidOnly.contains(key));
          expect(Pref.settingBool(key), effective, reason: key);
        }
      }
    } finally {
      await Hive.close();
      await directory.delete(recursive: true);
    }
  });
}
