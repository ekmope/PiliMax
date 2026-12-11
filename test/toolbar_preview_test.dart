import 'dart:async';

import 'package:PiliMax/pages/setting/pages/toolbar_settings.dart';
import 'package:PiliMax/pages/setting/widgets/toolbar_preview.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> mount(
    WidgetTester tester, {
    required ToolbarScene scene,
    required ToolbarPreferences preferences,
    required Future<void> Function(ToolbarPreferences) onSave,
    Size size = const Size(900, 1000),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: ToolbarSettingsPage(
          initialScene: scene,
          initial: preferences,
          onSave: onSave,
        ),
      ),
    );
  }

  for (final scene in ToolbarScene.values) {
    testWidgets('${scene.name} previews visible and hidden actual icons', (
      tester,
    ) async {
      final preferences = ToolbarPreferences.defaults()
          .set(scene, ToolbarItem.audio, false)
          .set(scene, ToolbarItem.more, true);
      await mount(
        tester,
        scene: scene,
        preferences: preferences,
        onSave: (_) async {},
      );
      final preview = find.byType(ToolbarPreview);
      for (final item in scene.items) {
        expect(
          find.descendant(
            of: preview,
            matching: find.byKey(
              ValueKey('toolbar-preview-item-${scene.name}-${item.name}'),
            ),
          ),
          findsOneWidget,
        );
      }
      expect(find.byTooltip('听音频：已隐藏'), findsOneWidget);
      expect(find.byTooltip('更多：已显示'), findsOneWidget);
      expect(
        find.descendant(
          of: preview,
          matching: find.byIcon(Icons.visibility_off_outlined),
        ),
        findsWidgets,
      );
      expect(
        find.text('第二排互动按钮'),
        scene == ToolbarScene.videoFullscreen ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('preview tap updates checkbox and only the active scene', (
    tester,
  ) async {
    var saved = ToolbarPreferences.defaults()
        .set(ToolbarScene.videoNormal, ToolbarItem.audio, false)
        .set(ToolbarScene.liveNormal, ToolbarItem.audio, false);
    await mount(
      tester,
      scene: ToolbarScene.videoNormal,
      preferences: saved,
      onSave: (value) async => saved = value,
    );
    final audio = find.byKey(
      const ValueKey('toolbar-preview-item-videoNormal-audio'),
    );
    await tester.ensureVisible(audio);
    await tester.tap(audio);
    await tester.pumpAndSettle();
    expect(saved.shows(ToolbarScene.videoNormal, ToolbarItem.audio), isTrue);
    expect(saved.shows(ToolbarScene.liveNormal, ToolbarItem.audio), isFalse);
    final checkbox = find.byKey(
      const ValueKey('toolbar-item-videoNormal-audio'),
    );
    await tester.ensureVisible(checkbox);
    expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    await tester.ensureVisible(audio);
    expect(find.byTooltip('听音频：已隐藏'), findsOneWidget);
    expect(saved.shows(ToolbarScene.videoNormal, ToolbarItem.audio), isFalse);
  });

  testWidgets(
    'preview is disabled while saving and retains selection on failure',
    (
      tester,
    ) async {
      final write = Completer<void>();
      var writes = 0;
      await mount(
        tester,
        scene: ToolbarScene.liveNormal,
        preferences: ToolbarPreferences.defaults().set(
          ToolbarScene.liveNormal,
          ToolbarItem.audio,
          false,
        ),
        onSave: (_) {
          writes++;
          return write.future;
        },
      );
      final audio = find.byKey(
        const ValueKey('toolbar-preview-item-liveNormal-audio'),
      );
      await tester.tap(audio);
      await tester.pump();
      await tester.tap(audio);
      expect(writes, 1);
      write.completeError(StateError('cannot write'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('听音频：已隐藏'), findsOneWidget);
      await tester.ensureVisible(find.text('保存失败，请重试'));
      expect(find.text('保存失败，请重试'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scene in ToolbarScene.values) {
    testWidgets(
      '${scene.name} preview supports narrow large text without overflow',
      (
        tester,
      ) async {
        await mount(
          tester,
          scene: scene,
          preferences: ToolbarPreferences.defaults(),
          onSave: (_) async {},
          size: const Size(320, 640),
          textScale: 2,
        );
        final more = find.byKey(
          ValueKey('toolbar-preview-item-${scene.name}-more'),
        );
        await tester.scrollUntilVisible(
          more,
          200,
          scrollable: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getSize(more).height, greaterThanOrEqualTo(48));
        await tester.tap(more);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
