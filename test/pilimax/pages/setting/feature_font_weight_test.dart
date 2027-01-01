import 'dart:typed_data';

import 'package:PiliMax/pages/live_room/widgets/resume_video_button.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/pages/ai_chat/message_style.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  for (final weight in [FontWeight.normal, FontWeight.w300, FontWeight.w800]) {
    testWidgets(
      'AI and live bold labels honor $weight without changing table emphasis',
      (tester) async {
        await GStorage.setting.put(
          SettingBoxKey.appFontWeightV2,
          FontWeight.values.indexOf(weight),
        );
        final theme = ThemeUtils.getThemeData(
          colorScheme: const ColorScheme.dark(),
          isDynamic: false,
        );
        final expected = weight == FontWeight.normal ? FontWeight.bold : weight;
        final style = aiMessageStyle(theme);
        for (final item in [
          style.strong,
          style.h1,
          style.h2,
          style.h3,
          style.h4,
          style.h5,
          style.h6,
        ]) {
          expect(item?.fontWeight, expected);
        }
        expect(style.tableHead?.fontWeight, FontWeight.w600);
        expect(style.p?.fontWeight, theme.textTheme.bodyMedium?.fontWeight);
        int resumed = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: ResumeLiveVideoButton(onPressed: () => resumed++),
            ),
          ),
        );
        final label = find.text('播放画面');
        expect(
          DefaultTextStyle.of(tester.element(label)).style.fontWeight,
          expected,
        );
        await tester.tap(label);
        expect(resumed, 1);
      },
    );
  }
}
