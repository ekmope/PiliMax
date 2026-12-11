import 'dart:io';

import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/services/settings_transfer_service.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_layout.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('pilimax-toolbar-store-');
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

  test(
    'saving another scene keeps legacy fullscreen rules dynamic',
    () async {
      await GStorage.setting.put(SettingBoxKey.showFSActionItem, false);
      final oldLayout = Pref.fullscreenLayout;
      await Pref.saveToolbarPreferences(
        Pref.toolbarPreferences.set(.liveNormal, .more, false),
      );
      expect(Pref.fullscreenLayout.toJson(), oldLayout.toJson());
      expect(Pref.toolbarPreferences.shows(.videoFullscreen, .like), isFalse);
      expect(Pref.toolbarPreferences.shows(.liveNormal, .more), isFalse);
      expect(Pref.hasFullscreenLayout, isFalse);
      expect(
        Pref.toolbarPreferences.groups[ToolbarScene.videoFullscreen],
        isEmpty,
      );
      await GStorage.setting.putAll({
        SettingBoxKey.showFsLockBtn: false,
        SettingBoxKey.showFsScreenshotBtn: false,
        SettingBoxKey.showFsLockBtnRight: true,
        SettingBoxKey.showBatteryLevel: false,
        SettingBoxKey.enableOnlineTotal: true,
        SettingBoxKey.enableDmCount: true,
        SettingBoxKey.showFSActionItem: true,
      });
      final updated = Pref.fullscreenLayout;
      expect(updated.shows(PlayerLayoutControl.lock), isFalse);
      expect(updated.shows(PlayerLayoutControl.screenshot), isFalse);
      expect(updated.items(.right), contains(PlayerLayoutControl.lock));
      expect(updated.shows(PlayerLayoutControl.battery), isFalse);
      expect(updated.shows(PlayerLayoutControl.online), isTrue);
      expect(updated.shows(PlayerLayoutControl.dmCount), isTrue);
      expect(updated.shows(PlayerLayoutControl.like), isTrue);
      expect(Pref.toolbarPreferences.shows(.videoFullscreen, .like), isTrue);
      expect(Pref.hasFullscreenLayout, isFalse);
    },
  );

  test(
    'explicit fullscreen tool choice does not freeze unrelated legacy rules',
    () async {
      await Pref.saveToolbarPreferences(
        Pref.toolbarPreferences.set(.videoFullscreen, .like, false),
      );
      expect(Pref.hasFullscreenLayout, isFalse);
      await GStorage.setting.putAll({
        SettingBoxKey.showFSActionItem: true,
        SettingBoxKey.showFsLockBtn: false,
      });
      expect(Pref.fullscreenLayout.shows(PlayerLayoutControl.like), isFalse);
      expect(Pref.fullscreenLayout.shows(PlayerLayoutControl.coin), isTrue);
      expect(Pref.fullscreenLayout.shows(PlayerLayoutControl.lock), isFalse);
      expect(Pref.toolbarPreferences.groups[ToolbarScene.videoFullscreen], {
        ToolbarItem.like: false,
      });
    },
  );

  test(
    'toolbar and old editor share visibility while preserving layout',
    () async {
      final layout = FullscreenLayout.defaults(isMobile: true)
          .toggle(PlayerLayoutControl.clock)
          .move(PlayerLayoutControl.lock, PlayerLayoutRegion.right, 0)
          .move(PlayerLayoutControl.share, PlayerLayoutRegion.actions, 0);
      await Pref.saveFullscreenLayout(layout);
      await Pref.saveToolbarPreferences(
        Pref.toolbarPreferences.set(.liveNormal, .cast, false),
      );
      expect(Pref.fullscreenLayout.toJson(), layout.toJson());
      await Pref.saveToolbarPreferences(
        Pref.toolbarPreferences.set(.videoFullscreen, .pip, false),
      );
      expect(Pref.fullscreenLayout.shows(PlayerLayoutControl.pip), isFalse);
      expect(Pref.fullscreenLayout.items(.right), layout.items(.right));
      expect(Pref.fullscreenLayout.items(.actions), layout.items(.actions));
      expect(Pref.fullscreenLayout.shows(PlayerLayoutControl.clock), isFalse);
      await Pref.saveFullscreenLayout(
        Pref.fullscreenLayout.toggle(PlayerLayoutControl.pip),
      );
      expect(Pref.toolbarPreferences.shows(.videoFullscreen, .pip), isTrue);
    },
  );

  test(
    'combined editor save keeps new buttons and legacy nine consistent',
    () async {
      final layout = FullscreenLayout.defaults(isMobile: true)
          .toggle(PlayerLayoutControl.favorite);
      final toolbar = Pref.toolbarPreferences
          .set(.videoFullscreen, .more, false)
          .set(.liveFullscreen, .more, false);
      await Pref.saveFullscreenLayoutAndToolbar(layout, toolbar);
      expect(
        Pref.toolbarPreferences.shows(.videoFullscreen, .favorite),
        isFalse,
      );
      expect(Pref.toolbarPreferences.shows(.videoFullscreen, .more), isFalse);
      expect(Pref.toolbarPreferences.shows(.liveFullscreen, .more), isFalse);
    },
  );

  test(
    'settings export and import preserve four groups and ignore unknown ids',
    () async {
      var toolbar = Pref.toolbarPreferences;
      for (final scene in ToolbarScene.values) {
        toolbar = toolbar.set(scene, .more, scene.index.isEven);
      }
      await Pref.saveToolbarPreferences(toolbar);
      final export = SettingsTransferService.buildExportMap(
        setting: GStorage.setting.toMap(),
        video: {},
        localCache: {},
      );
      final imported = SettingsTransferService.normalize(export);
      await GStorage.setting.clear();
      await GStorage.setting.putAll(imported.setting);
      expect(Pref.toolbarPreferences.toJson(), toolbar.toJson());
    },
  );
}
