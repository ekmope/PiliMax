import 'package:PiliMax/plugin/pl_player/models/fullscreen_layout.dart';

enum ToolbarScene {
  videoNormal('视频非全屏'),
  videoFullscreen('视频全屏'),
  liveNormal('直播非全屏'),
  liveFullscreen('直播全屏');

  const ToolbarScene(this.label);
  final String label;

  bool get isLive => this == liveNormal || this == liveFullscreen;
  bool get isFullscreen => this == videoFullscreen || this == liveFullscreen;

  /// Contextual defaults used by the settings preview. Native platform facts
  /// are provided by its caller; tests do not alter dart:io.Platform.
  bool defaultVisible(
    ToolbarItem item, {
    required bool isDesktop,
    required bool isPortrait,
  }) {
    if (!items.contains(item)) return false;
    return switch (item) {
      ToolbarItem.pin => isDesktop,
      ToolbarItem.sendDm =>
        isFullscreen || isDesktop || (!isLive && !isPortrait),
      ToolbarItem.toggleDm => isFullscreen || isDesktop || !isPortrait,
      ToolbarItem.cast =>
        isLive ? isDesktop || !isPortrait : this != videoFullscreen,
      ToolbarItem.audio => this != videoFullscreen,
      _ => true,
    };
  }

  List<ToolbarItem> get items => [
    if (!isLive) ...[
      ToolbarItem.localAd,
      ToolbarItem.sponsorSubmit,
      ToolbarItem.sponsorInfo,
    ],
    ToolbarItem.audio,
    ToolbarItem.cast,
    ToolbarItem.sendDm,
    if (!isLive) ...[ToolbarItem.toggleDm, ToolbarItem.dmSettings],
    ToolbarItem.pip,
    ToolbarItem.pin,
    if (isLive) ...[ToolbarItem.background, ToolbarItem.sleep],
    ToolbarItem.more,
    if (this == videoFullscreen) ...[
      ToolbarItem.like,
      ToolbarItem.coin,
      ToolbarItem.favorite,
      ToolbarItem.download,
      ToolbarItem.share,
    ],
  ];
}

/// Navigation, titles, side controls and information are deliberately absent.
enum ToolbarItem {
  localAd('本地广告入口'),
  sponsorSubmit('提交片段'),
  sponsorInfo('片段信息'),
  audio('听音频'),
  cast('投屏'),
  sendDm('发弹幕'),
  toggleDm('弹幕开关'),
  dmSettings('弹幕设置'),
  pip('画中画'),
  pin('窗口置顶'),
  more('更多'),
  background('后台播放'),
  sleep('定时关闭'),
  like('点赞'),
  coin('投币'),
  favorite('收藏'),
  download('缓存'),
  share('分享');

  const ToolbarItem(this.label);
  final String label;

  static ToolbarItem? fromName(Object? name) {
    for (final item in values) {
      if (item.name == name) return item;
    }
    return null;
  }
}

/// Only these legacy controls belong to the approved toolbar scope.
const toolbarLayoutControls = <ToolbarItem, PlayerLayoutControl>{
  ToolbarItem.pin: PlayerLayoutControl.pin,
  ToolbarItem.sponsorSubmit: PlayerLayoutControl.sponsorSubmit,
  ToolbarItem.sponsorInfo: PlayerLayoutControl.sponsorInfo,
  ToolbarItem.pip: PlayerLayoutControl.pip,
  ToolbarItem.like: PlayerLayoutControl.like,
  ToolbarItem.coin: PlayerLayoutControl.coin,
  ToolbarItem.favorite: PlayerLayoutControl.favorite,
  ToolbarItem.download: PlayerLayoutControl.download,
  ToolbarItem.share: PlayerLayoutControl.share,
};

/// Explicit per-scene visibility overrides. Missing entries retain contextual
/// defaults (orientation, platform, source capabilities) at the rendering site.
class ToolbarPreferences {
  ToolbarPreferences._(
    Map<ToolbarScene, Map<ToolbarItem, bool>> groups, [
    this._legacyFullscreen,
  ]) : groups = Map.unmodifiable({
         for (final scene in ToolbarScene.values)
           scene: Map<ToolbarItem, bool>.unmodifiable(groups[scene] ?? {}),
       });

  final Map<ToolbarScene, Map<ToolbarItem, bool>> groups;
  final FullscreenLayout? _legacyFullscreen;

  factory ToolbarPreferences.defaults() => ToolbarPreferences._({});

  factory ToolbarPreferences.fromJson(
    Object? data, {
    required FullscreenLayout legacyFullscreen,
  }) {
    final groups = <ToolbarScene, Map<ToolbarItem, bool>>{};
    if (data is! Map || data['version'] != 1 || data['groups'] is! Map) {
      return ToolbarPreferences._(groups, legacyFullscreen);
    }
    final rawGroups = data['groups'] as Map;
    for (final scene in ToolbarScene.values) {
      final raw = rawGroups[scene.name];
      if (raw is! Map) continue;
      final values = <ToolbarItem, bool>{...groups[scene] ?? {}};
      for (final entry in raw.entries) {
        final item = ToolbarItem.fromName(entry.key);
        if (item != null && scene.items.contains(item) && entry.value is bool) {
          values[item] = entry.value as bool;
        }
      }
      groups[scene] = values;
    }
    return ToolbarPreferences._(groups, legacyFullscreen);
  }

  bool hasOverride(ToolbarScene scene, ToolbarItem item) =>
      groups[scene]!.containsKey(item);

  bool shows(
    ToolbarScene scene,
    ToolbarItem item, {
    bool defaultVisible = true,
  }) {
    if (!scene.items.contains(item)) return false;
    if (groups[scene]![item] case final visible?) return visible;
    if (scene == ToolbarScene.videoFullscreen) {
      final control = toolbarLayoutControls[item];
      if (control != null) {
        return _legacyFullscreen?.shows(control) ?? defaultVisible;
      }
    }
    return defaultVisible;
  }

  ToolbarPreferences set(ToolbarScene scene, ToolbarItem item, bool visible) {
    if (!scene.items.contains(item)) return this;
    return ToolbarPreferences._(
      {
        ...groups,
        scene: {...groups[scene]!, item: visible},
      },
      _legacyFullscreen,
    );
  }

  ToolbarPreferences resetScene(ToolbarScene scene) => ToolbarPreferences._(
    {
      ...groups,
      scene: {
        // Reset the legacy fullscreen visibility too, not just its overrides.
        if (scene == ToolbarScene.videoFullscreen)
          for (final item in toolbarLayoutControls.keys) item: true,
      },
    },
    _legacyFullscreen,
  );

  ToolbarPreferences withFullscreenLayout(FullscreenLayout layout) =>
      ToolbarPreferences._(
        {
          ...groups,
          ToolbarScene.videoFullscreen: {
            ...groups[ToolbarScene.videoFullscreen]!,
            for (final entry in toolbarLayoutControls.entries)
              entry.key: layout.shows(entry.value),
          },
        },
        _legacyFullscreen,
      );

  /// Preserve ordering, side/bottom controls and information preferences.
  FullscreenLayout applyToFullscreen(FullscreenLayout layout) {
    var result = layout;
    for (final entry in toolbarLayoutControls.entries) {
      final visible = groups[ToolbarScene.videoFullscreen]![entry.key];
      if (visible != null && result.shows(entry.value) != visible) {
        result = result.toggle(entry.value);
      }
    }
    return result;
  }

  Map<String, Object> toJson() => {
    'version': 1,
    'groups': {
      for (final scene in ToolbarScene.values)
        scene.name: {
          for (final entry in groups[scene]!.entries)
            entry.key.name: entry.value,
        },
    },
  };
}
