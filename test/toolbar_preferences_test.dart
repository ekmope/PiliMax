import 'package:PiliMax/plugin/pl_player/models/fullscreen_layout.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final legacy = FullscreenLayout.defaults(isMobile: true)
      .toggle(PlayerLayoutControl.pip)
      .toggle(PlayerLayoutControl.like)
      .toggle(PlayerLayoutControl.clock)
      .move(PlayerLayoutControl.lock, PlayerLayoutRegion.right, 0)
      .move(PlayerLayoutControl.share, PlayerLayoutRegion.actions, 0);

  ToolbarPreferences migrated([Object? data]) =>
      ToolbarPreferences.fromJson(data, legacyFullscreen: legacy);

  test(
    'settings defaults honor scene, orientation and explicit platform facts',
    () {
      bool visible(
        ToolbarScene scene,
        ToolbarItem item, {
        bool desktop = false,
        bool portrait = true,
      }) =>
          scene.defaultVisible(item, isDesktop: desktop, isPortrait: portrait);

      expect(visible(.videoNormal, .cast), isTrue);
      expect(visible(.videoNormal, .audio), isTrue);
      expect(visible(.videoNormal, .sendDm), isFalse);
      expect(visible(.videoNormal, .toggleDm), isFalse);
      expect(visible(.videoNormal, .sendDm, portrait: false), isTrue);
      expect(visible(.videoNormal, .toggleDm, portrait: false), isTrue);
      expect(visible(.videoNormal, .sendDm, desktop: true), isTrue);
      expect(visible(.videoFullscreen, .cast, portrait: false), isFalse);
      expect(visible(.videoFullscreen, .audio, desktop: true), isFalse);
      expect(visible(.videoFullscreen, .sendDm), isTrue);
      expect(visible(.liveNormal, .cast), isFalse);
      expect(visible(.liveNormal, .cast, portrait: false), isTrue);
      expect(visible(.liveNormal, .sendDm, portrait: false), isFalse);
      expect(visible(.liveNormal, .sendDm, desktop: true), isTrue);
      expect(visible(.liveFullscreen, .sendDm), isTrue);
      expect(visible(.liveFullscreen, .cast), isFalse);
      expect(visible(.videoNormal, .pin), isFalse);
      expect(visible(.videoNormal, .pin, desktop: true), isTrue);
    },
  );

  test(
    'migrates only toolbar visibility from legacy fullscreen preferences',
    () {
      final prefs = migrated();
      expect(prefs.shows(.videoFullscreen, .pip), isFalse);
      expect(prefs.shows(.videoFullscreen, .like), isFalse);
      expect(prefs.shows(.videoNormal, .pip), isTrue);
      expect(prefs.shows(.liveFullscreen, .pip), isTrue);
      expect(prefs.applyToFullscreen(legacy).toJson(), legacy.toJson());
    },
  );

  test('legacy defaults never become serialized overrides after another scene changes', () {
    final prefs = migrated().set(.liveNormal, .more, false);
    expect(prefs.groups[ToolbarScene.videoFullscreen], isEmpty);
    final nextLegacy = legacy.toggle(PlayerLayoutControl.pip);
    final restored = ToolbarPreferences.fromJson(
      prefs.toJson(),
      legacyFullscreen: nextLegacy,
    );
    expect(restored.shows(.videoFullscreen, .pip), isTrue);
    expect(restored.shows(.liveNormal, .more), isFalse);
    expect(
      restored.applyToFullscreen(nextLegacy).toJson(),
      nextLegacy.toJson(),
    );
  });

  test('explicit selections override layout defaults, never another scene', () {
    final prefs = migrated()
        .set(.videoNormal, .cast, true)
        .set(.videoFullscreen, .cast, false)
        .set(.liveNormal, .cast, false)
        .set(.liveFullscreen, .cast, true);
    expect(prefs.shows(.videoNormal, .cast, defaultVisible: false), isTrue);
    expect(prefs.shows(.videoFullscreen, .cast), isFalse);
    expect(prefs.shows(.liveNormal, .cast), isFalse);
    expect(prefs.shows(.liveFullscreen, .cast), isTrue);
    expect(migrated().hasOverride(.videoNormal, .cast), isFalse);
    expect(
      migrated().shows(.videoNormal, .cast, defaultVisible: false),
      isFalse,
    );
  });

  test(
    'unsupported scene items and excluded navigation cannot enter storage',
    () {
      final prefs = migrated();
      expect(prefs.set(.liveNormal, .like, false), same(prefs));
      expect(prefs.shows(.videoNormal, .like), isFalse);
      for (final name in ['back', 'home', 'title', 'lock', 'screenshot']) {
        expect(ToolbarItem.fromName(name), isNull);
      }
    },
  );

  test(
    'unknown identifiers and malformed imported values preserve defaults',
    () {
      final prefs = migrated({
        'version': 1,
        'groups': {
          'videoNormal': {'more': false, 'home': false, 'cast': 'false'},
          'videoFullscreen': {'pip': 'invalid', 'like': true},
          'liveNormal': ['more'],
          'unknownScene': {'more': false},
        },
      });
      expect(prefs.shows(.videoNormal, .more), isFalse);
      expect(prefs.hasOverride(.videoNormal, .cast), isFalse);
      expect(prefs.shows(.videoFullscreen, .pip), isFalse);
      expect(prefs.shows(.videoFullscreen, .like), isTrue);
      expect(prefs.hasOverride(.liveNormal, .more), isFalse);
      expect(prefs.toJson().toString(), isNot(contains('home')));
      expect(prefs.toJson().toString(), isNot(contains('unknownScene')));
    },
  );

  test('invalid versions and payloads fall back to the legacy layout', () {
    for (final data in [
      null,
      [],
      123,
      {'version': 99},
      {'version': 1},
    ]) {
      expect(migrated(data).toJson(), migrated().toJson());
    }
  });

  test('resetting one group preserves all other groups and side layout', () {
    final original = migrated()
        .set(.videoFullscreen, .more, false)
        .set(.videoNormal, .more, false)
        .set(.liveNormal, .audio, false);
    final reset = original.resetScene(.videoFullscreen);
    expect(reset.shows(.videoFullscreen, .more), isTrue);
    expect(reset.shows(.videoFullscreen, .pip), isTrue);
    expect(reset.shows(.videoFullscreen, .like), isTrue);
    expect(reset.shows(.videoNormal, .more), isFalse);
    expect(reset.shows(.liveNormal, .audio), isFalse);
    final applied = reset.applyToFullscreen(legacy);
    expect(applied.items(PlayerLayoutRegion.right), legacy.items(.right));
    expect(applied.items(PlayerLayoutRegion.actions), legacy.items(.actions));
    expect(applied.shows(PlayerLayoutControl.clock), isFalse);
  });

  test(
    'fullscreen editor sync preserves new controls and the other groups',
    () {
      final prefs = migrated()
          .set(.videoFullscreen, .more, false)
          .set(.liveFullscreen, .more, false);
      final changed = legacy.toggle(PlayerLayoutControl.pip);
      final updated = prefs.withFullscreenLayout(changed);
      expect(updated.shows(.videoFullscreen, .pip), isTrue);
      expect(updated.shows(.videoFullscreen, .more), isFalse);
      expect(updated.shows(.liveFullscreen, .more), isFalse);
      expect(updated.applyToFullscreen(changed).toJson(), changed.toJson());
    },
  );

  test('round trip keeps all four groups independent and immutable', () {
    var prefs = migrated();
    for (final scene in ToolbarScene.values) {
      prefs = prefs.set(scene, .more, scene.index.isEven);
    }
    final restored = migrated(prefs.toJson());
    expect(restored.toJson(), prefs.toJson());
    expect(restored.groups.clear, throwsUnsupportedError);
    expect(
      restored.groups[ToolbarScene.videoNormal]!.clear,
      throwsUnsupportedError,
    );
    expect(restored.groups.length, 4);
  });
}
