import 'package:PiliMax/pages/setting/pages/toolbar_settings.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('four independent groups remain recoverable after hiding more', (
    tester,
  ) async {
    var saved = ToolbarPreferences.defaults();
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarSettingsPage(
          initial: saved,
          onSave: (value) async => saved = value,
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('toolbar-hide-all')));
    await tester.pumpAndSettle();
    expect(saved.shows(.videoNormal, .more), isFalse);
    expect(saved.shows(.videoFullscreen, .more), isTrue);
    await tester.tap(
      find.byKey(const ValueKey('toolbar-scene-liveFullscreen')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('toolbar-hide-all')));
    await tester.pumpAndSettle();
    expect(saved.shows(.liveFullscreen, .more), isFalse);
    expect(saved.shows(.videoNormal, .more), isFalse);
    await tester.tap(find.byKey(const ValueKey('toolbar-reset-scene')));
    await tester.pumpAndSettle();
    expect(saved.shows(.liveFullscreen, .more), isTrue);
    expect(saved.shows(.videoNormal, .more), isFalse);
    expect(find.text('返回'), findsNothing);
    expect(find.text('主页'), findsNothing);
    expect(find.text('锁定'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow large-text preview and checkboxes remain scrollable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: ToolbarSettingsPage(
          initial: ToolbarPreferences.defaults(),
          initialScene: ToolbarScene.videoFullscreen,
          onSave: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('toolbar-item-videoFullscreen-share')),
      200,
      scrollable: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed save keeps previous selection and reports a retry', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ToolbarSettingsPage(
          initial: ToolbarPreferences.defaults(),
          onSave: (_) async => throw StateError('test failure'),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('toolbar-hide-all')));
    await tester.pumpAndSettle();
    expect(find.text('保存失败，请重试'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('toolbar-item-videoNormal-more')),
      200,
      scrollable: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    );
    final checkbox = tester.widget<CheckboxListTile>(
      find.byKey(
        const ValueKey('toolbar-item-videoNormal-more'),
      ),
    );
    expect(checkbox.value, isTrue);
  });
}
