import 'dart:io';

import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_layout.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp(
      'pilimax-toolbar-import-',
    );
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.video = await Hive.openBox<dynamic>('video');
    GStorage.localCache = await Hive.openBox<dynamic>('localcache');
  });
  setUp(() => GStorage.setting.clear());
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('合并与替换导入均保留本机授权、目录和无效项原值', () async {
    for (final replace in [false, true]) {
      final local = {
        SettingBoxKey.webdavUri: 'https://local.example.invalid',
        SettingBoxKey.webdavPassword: 'local-only',
        SettingBoxKey.aiApiUrl: 'https://local.example.invalid/api',
        SettingBoxKey.badCertificateCallback: false,
        SettingBoxKey.downloadPath: 'local-download',
        SettingBoxKey.customFontPath: 'local-font',
        SettingBoxKey.msgBadgeMode: 1,
        SettingBoxKey.banWordForZone: 'valid',
      };
      await GStorage.setting.putAll(local);
      final report = await GStorage.importAllJsonSettings({
        'setting': {
          for (final key in local.keys) key: 'foreign',
          SettingBoxKey.badCertificateCallback: true,
          SettingBoxKey.msgBadgeMode: 999,
          SettingBoxKey.banWordForZone: 1,
          SettingBoxKey.showHotRcmd: false,
        },
        'localCache': {'unknown': 1},
      }, replaceExisting: replace);
      for (final entry in local.entries) {
        expect(GStorage.setting.get(entry.key), entry.value);
      }
      expect(GStorage.setting.get(SettingBoxKey.showHotRcmd), isFalse);
      expect(
        report.skippedInvalidFilterKeys,
        contains(SettingBoxKey.banWordForZone),
      );
      expect(report.skippedUnknownLocalCacheKeys, contains('unknown'));
      expect(report.message(), contains('跳过'));
    }
  });

  Future<ToolbarPreferences> seed() async {
    var toolbar = Pref.toolbarPreferences
        .set(.videoNormal, .more, false)
        .set(.liveNormal, .audio, false)
        .set(.liveFullscreen, .cast, false)
        .set(.videoFullscreen, .more, false)
        .set(.videoFullscreen, .audio, true);
    for (final item in toolbarLayoutControls.keys) {
      toolbar = toolbar.set(.videoFullscreen, item, false);
    }
    await Pref.saveToolbarPreferences(toolbar);
    return toolbar;
  }

  void expectOtherChoicesPreserved(ToolbarPreferences before) {
    final after = Pref.toolbarPreferences;
    for (final scene in [
      ToolbarScene.videoNormal,
      ToolbarScene.liveNormal,
      ToolbarScene.liveFullscreen,
    ]) {
      expect(after.groups[scene], before.groups[scene]);
    }
    expect(after.shows(.videoFullscreen, .more), isFalse);
    expect(after.shows(.videoFullscreen, .audio), isTrue);
  }

  test(
    'real merge imports old layout over mapped toolbar overrides only',
    () async {
      final before = await seed();
      final imported = FullscreenLayout.defaults(isMobile: true)
          .toggle(PlayerLayoutControl.coin)
          .toggle(PlayerLayoutControl.pip)
          .toggle(PlayerLayoutControl.lock)
          .toggle(PlayerLayoutControl.clock)
          .move(PlayerLayoutControl.share, PlayerLayoutRegion.actions, 0)
          .move(PlayerLayoutControl.lock, PlayerLayoutRegion.right, 0);
      await GStorage.importAllJsonSettings({
        'setting': {SettingBoxKey.fullscreenLayout: imported.toJson()},
      });
      for (final entry in toolbarLayoutControls.entries) {
        expect(
          Pref.toolbarPreferences.shows(.videoFullscreen, entry.key),
          imported.shows(entry.value),
        );
      }
      expect(Pref.fullscreenLayout.toJson(), imported.toJson());
      expectOtherChoicesPreserved(before);
    },
  );

  for (final visible in [false, true]) {
    test(
      'real merge imports legacy action switch=$visible only for five actions',
      () async {
        final before = await seed();
        await GStorage.importAllJsonSettings({
          'setting': {SettingBoxKey.showFSActionItem: visible},
        });
        for (final entry in toolbarLayoutControls.entries) {
          expect(
            Pref.toolbarPreferences.shows(.videoFullscreen, entry.key),
            entry.value.region == PlayerLayoutRegion.actions ? visible : false,
          );
        }
        expectOtherChoicesPreserved(before);
      },
    );
  }

  test(
    'explicit four-group import wins over accompanying legacy layout',
    () async {
      await seed();
      final importedToolbar = ToolbarPreferences.defaults()
          .set(.videoFullscreen, .pip, false)
          .set(.liveNormal, .more, true);
      await GStorage.importAllJsonSettings({
        'setting': {
          SettingBoxKey.fullscreenLayout: FullscreenLayout.defaults(
            isMobile: true,
          ).toJson(),
          SettingBoxKey.playerToolbar: importedToolbar.toJson(),
        },
      });
      expect(Pref.toolbarPreferences.groups, importedToolbar.groups);
      expect(Pref.toolbarPreferences.shows(.videoFullscreen, .pip), isFalse);
    },
  );

  test(
    'unrelated and invalid-layout merges preserve existing toolbar data',
    () async {
      final before = await seed();
      await GStorage.importAllJsonSettings({
        'setting': {
          SettingBoxKey.fullscreenLayout: {'version': 999, 'hidden': []},
          SettingBoxKey.showFsLockBtn: false,
        },
      });
      expect(Pref.toolbarPreferences.toJson(), before.toJson());
    },
  );

  test('replace import does not preserve previous toolbar groups', () async {
    await seed();
    final layout = FullscreenLayout.defaults(isMobile: true)
        .toggle(PlayerLayoutControl.coin);
    await GStorage.importAllJsonSettings({
      'setting': {SettingBoxKey.fullscreenLayout: layout.toJson()},
    }, replaceExisting: true);
    expect(GStorage.setting.containsKey(SettingBoxKey.playerToolbar), isFalse);
    expect(Pref.toolbarPreferences.groups[ToolbarScene.videoNormal], isEmpty);
    expect(Pref.toolbarPreferences.groups[ToolbarScene.liveNormal], isEmpty);
    expect(
      Pref.toolbarPreferences.groups[ToolbarScene.liveFullscreen],
      isEmpty,
    );
    expect(Pref.toolbarPreferences.shows(.videoFullscreen, .coin), isFalse);
  });
}
