import 'package:PiliMax/plugin/pl_player/models/fullscreen_layout.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:PiliMax/plugin/pl_player/widgets/fullscreen_layout_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final initial = FullscreenLayout.defaults(isMobile: true)
      .toggle(PlayerLayoutControl.lock)
      .move(PlayerLayoutControl.share, PlayerLayoutRegion.actions, 0);

  Future<void> open(
    WidgetTester tester, {
    required ToolbarPreferences toolbar,
    required Future<void> Function(FullscreenLayout, ToolbarPreferences) save,
    Size size = const Size(1100, 620),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showGeneralDialog<void>(
                context: context,
                pageBuilder: (context, animation, secondaryAnimation) =>
                    FullscreenLayoutEditor(
                      initial: initial,
                      initialToolbar: toolbar,
                      isMobile: true,
                      supportsPip: true,
                      onSave: (_) async =>
                          fail('the combined callback must own this save'),
                      onSaveWithToolbar: save,
                    ),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'new toolbar controls save together without changing side layout or other groups',
    (tester) async {
      final initialToolbar = ToolbarPreferences.defaults()
          .set(ToolbarScene.videoNormal, ToolbarItem.more, false)
          .set(ToolbarScene.liveNormal, ToolbarItem.audio, false)
          .withFullscreenLayout(initial);
      FullscreenLayout? savedLayout;
      ToolbarPreferences? savedToolbar;
      await open(
        tester,
        toolbar: initialToolbar,
        save: (layout, toolbar) async {
          savedLayout = layout;
          savedToolbar = toolbar.withFullscreenLayout(layout);
        },
      );
      for (final item in [
        ToolbarItem.sendDm,
        ToolbarItem.toggleDm,
        ToolbarItem.dmSettings,
        ToolbarItem.more,
      ]) {
        await tester.tap(find.byKey(ValueKey('toolbar-${item.name}')));
        await tester.pump();
      }
      expect(find.byTooltip('返回（固定）'), findsOneWidget);
      expect(find.byTooltip('返回主页（固定）'), findsOneWidget);
      expect(find.byKey(const ValueKey('toolbar-back')), findsNothing);
      expect(find.byKey(const ValueKey('toolbar-home')), findsNothing);
      await tester.tap(find.text('完成编辑'));
      await tester.pumpAndSettle();
      expect(savedLayout!.toJson(), initial.toJson());
      for (final item in [
        ToolbarItem.sendDm,
        ToolbarItem.toggleDm,
        ToolbarItem.dmSettings,
        ToolbarItem.more,
      ]) {
        expect(
          savedToolbar!.shows(ToolbarScene.videoFullscreen, item),
          isFalse,
        );
      }
      expect(
        savedToolbar!.groups[ToolbarScene.videoNormal],
        initialToolbar.groups[ToolbarScene.videoNormal],
      );
      expect(
        savedToolbar!.groups[ToolbarScene.liveNormal],
        initialToolbar.groups[ToolbarScene.liveNormal],
      );
      expect(
        savedToolbar!.groups[ToolbarScene.liveFullscreen],
        initialToolbar.groups[ToolbarScene.liveFullscreen],
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cancel after changing toolbar controls writes nothing', (
    tester,
  ) async {
    var saves = 0;
    await open(
      tester,
      toolbar: ToolbarPreferences.defaults(),
      save: (_, _) async {
        saves++;
      },
    );
    await tester.tap(find.byKey(const ValueKey('toolbar-more')));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(saves, 0);
  });

  for (final width in [360.0, 320.0, 200.0]) {
    testWidgets(
      'large-text preview at width=$width scrolls tools without shrinking navigation',
      (tester) async {
        await open(
          tester,
          toolbar: ToolbarPreferences.defaults(),
          save: (_, _) async {},
          size: Size(width, 780),
          textScale: 1.8,
        );
        final back = tester.getRect(find.byTooltip('返回（固定）'));
        expect(back.width, closeTo(42, 0.1));
        final more = find.byKey(const ValueKey('toolbar-more'));
        await Scrollable.ensureVisible(tester.element(more));
        await tester.pumpAndSettle();
        expect(more.hitTestable(), findsOneWidget);
        expect(tester.getRect(more).width, greaterThanOrEqualTo(42));
        expect(find.byTooltip('返回（固定）').hitTestable(), findsOneWidget);
        final lastAction = find.byKey(const ValueKey('layout-download'));
        await Scrollable.ensureVisible(tester.element(lastAction));
        await tester.pumpAndSettle();
        expect(lastAction.hitTestable(), findsOneWidget);
        expect(find.text('完成编辑').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
