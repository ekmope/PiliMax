import 'dart:io';
import 'dart:typed_data';

import 'package:PiliMax/models/common/reply/reply_sort_type.dart';
import 'package:PiliMax/models/common/setting_type.dart';
import 'package:PiliMax/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliMax/pages/setting/common_setting.dart';
import 'package:PiliMax/pages/setting/models/model.dart';
import 'package:PiliMax/pages/setting/models/setting_section.dart';
import 'package:PiliMax/pages/setting/widgets/liquid_glass_switch.dart';
import 'package:PiliMax/pilimax/common/widgets/glass_style.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDirectory;
  late Box<dynamic> localCacheBox;
  late Box<dynamic> settingBox;
  late Box<dynamic> videoBox;

  setUpAll(() async {
    hiveDirectory = await Directory.systemTemp.createTemp(
      'pilimax-setting-section-test-',
    );
    Hive.init(hiveDirectory.path);
    localCacheBox = await Hive.openBox<dynamic>('localCache');
    settingBox = await Hive.openBox<dynamic>('setting', bytes: Uint8List(0));
    videoBox = await Hive.openBox<dynamic>('video');
    GStorage.localCache = localCacheBox;
    GStorage.setting = settingBox;
    GStorage.video = videoBox;
  });

  setUp(() => settingBox.clear());

  tearDownAll(() async {
    await Future.wait([
      localCacheBox.close(),
      settingBox.close(),
      videoBox.close(),
    ]);
    if (hiveDirectory.existsSync()) {
      await hiveDirectory.delete(recursive: true);
    }
  });

  test('registry keeps eight primary sections and unique legacy routes', () {
    expect(
      mainSettingSections.map((section) => section.type),
      [
        SettingType.privacySetting,
        SettingType.recommendSetting,
        SettingType.dynamicsSetting,
        SettingType.replySetting,
        SettingType.videoSetting,
        SettingType.playSetting,
        SettingType.styleSetting,
        SettingType.extraSetting,
      ],
    );

    final types = settingSections.map((section) => section.type).toList();
    final routes = routableSettingSections
        .map((section) => section.routeName)
        .toList();
    expect(types.toSet(), hasLength(types.length));
    expect(routes, hasLength(8));
    expect(routes.whereType<String>().toSet(), hasLength(routes.length));

    final reply = settingSectionFor(SettingType.replySetting);
    expect(reply.showInMain, isTrue);
    expect(reply.searchable, isTrue);
    expect(reply.routeName, '/replySetting');
  });

  test('section factories create fresh model lists', () {
    for (final section in settingSections) {
      expect(
        identical(section.createSettings(), section.createSettings()),
        isFalse,
        reason: section.type.name,
      );
    }
  });

  test('dynamic and reply filters expose searchable models', () {
    final sections = <SettingSection>[];
    for (final type in [
      SettingType.dynamicsSetting,
      SettingType.replySetting,
    ]) {
      final section = settingSectionFor(type);
      sections.add(section);
      expect(searchableSettingSections, contains(section));
      final settings = section.createSettings();
      final keywordModel = section.findKeywordFilter(settings);
      final scope = type == SettingType.dynamicsSetting ? '动态' : '评论';
      expect(keywordModel, isNotNull);
      expect(keywordModel!.settingKey, section.keywordFilterKey);
      expect(keywordModel.effectiveTitle, '$scope关键词过滤');
      expect(settings.indexOf(keywordModel), greaterThan(0));
    }

    final searchEntries = buildSettingSearchIndex(
      localDiagnosticsEnabled: false,
      sections: sections,
    );
    for (final section in sections) {
      final scope = section.type == SettingType.dynamicsSetting ? '动态' : '评论';
      expect(
        searchEntries
            .where((entry) => entry.owner == section.type.title)
            .map((entry) => entry.title),
        contains('$scope关键词过滤'),
      );
    }

    final replySettings = settingSectionFor(
      SettingType.replySetting,
    ).createSettings();
    expect(
      replySettings.whereType<WidgetModel>().map((model) => model.searchTitle),
      contains('屏蔽低等级用户评论'),
    );
  });

  test('reply and dynamic settings move without duplicate legacy entries', () {
    final replySettings = settingSectionFor(
      SettingType.replySetting,
    ).createSettings();
    final dynamicsSettings = settingSectionFor(
      SettingType.dynamicsSetting,
    ).createSettings();
    final extraSettings = settingSectionFor(
      SettingType.extraSetting,
    ).createSettings();
    final replyTitles = replySettings.map((model) => model.effectiveTitle);
    final dynamicsTitles = dynamicsSettings.map(
      (model) => model.effectiveTitle,
    );
    final extraTitles = extraSettings.map((model) => model.effectiveTitle);

    final movedReplyTitles = [
      '显示视频评论',
      '显示番剧评论',
      '评论折叠行数',
      '评论点赞/点踩按钮交换位置',
      '记录评论',
      'PiliMax 内置发评反诈',
      if (Platform.isAndroid) '外部「哔哩发评反诈」兼容模式',
      '评论区搜索关键词',
      '默认展示评论区',
      '评论展示',
      '楼中楼评论展示',
    ];
    const movedDynamicsTitles = [
      '检查未读动态',
      '显示动态警告/争议信息',
      '发布/转发动态反诈',
      '动态/专栏详情页展示底部操作栏',
      '动态展示',
      '显示动态互动内容',
    ];
    for (final title in movedReplyTitles) {
      expect(replyTitles.where((value) => value == title), hasLength(1));
      expect(extraTitles, isNot(contains(title)));
    }
    for (final title in movedDynamicsTitles) {
      expect(dynamicsTitles.where((value) => value == title), hasLength(1));
      expect(extraTitles, isNot(contains(title)));
    }
    expect(extraTitles, isNot(contains('评论区过滤设置')));
    expect(extraTitles, isNot(contains('评论设置')));
    expect(extraTitles, isNot(contains('屏蔽带货动态')));
    expect(
      dynamicsTitles.where((title) => title == '屏蔽带货动态'),
      hasLength(1),
    );
    expect(
      replySettings
          .whereType<SwitchModel>()
          .singleWhere((model) => model.setKey == SettingBoxKey.saveReply)
          .needReboot,
      isTrue,
    );
    expect(
      replySettings.whereType<SwitchModel>().any(
        (model) => model.setKey == SettingBoxKey.biliSendCommAntifraud,
      ),
      Platform.isAndroid,
    );
    expect(
      replySettings.whereType<WidgetModel>().map((model) => model.searchTitle),
      containsAll(['屏蔽低等级用户评论', '评论区过滤说明']),
    );
    expect(
      dynamicsSettings.whereType<WidgetModel>().map(
        (model) => model.searchTitle,
      ),
      contains('动态流过滤说明'),
    );
  });

  test('keyword filter lookup requires a matching stable storage key', () {
    const keyword = NormalModel(
      title: '任意标题',
      settingKey: SettingBoxKey.banWordForDyn,
    );
    const decoy = NormalModel(title: '关键词过滤');
    final section = SettingSection(
      type: SettingType.dynamicsSetting,
      subtitle: '测试',
      icon: Icons.settings,
      settingsFactory: () => const [decoy, keyword],
      keywordFilterKey: SettingBoxKey.banWordForDyn,
    );

    expect(section.findKeywordFilter([decoy, keyword]), same(keyword));
    expect(section.findKeywordFilter([decoy]), isNull);
    expect(
      settingSectionFor(SettingType.extraSetting).findKeywordFilter([keyword]),
      isNull,
    );
  });

  test('search aliases cover nested AI and danmaku settings', () {
    final aliases = settingSectionFor(
      SettingType.extraSetting,
    ).searchKeywordsByTitle;
    expect(aliases['AI 视频总结'], contains('提示词内容'));
    expect(aliases['合并弹幕'], contains('词频向量合并阈值'));

    final section = SettingSection(
      type: SettingType.extraSetting,
      subtitle: '测试',
      icon: Icons.settings,
      settingsFactory: () => const [
        NormalModel(title: 'AI 视频总结', subtitle: '配置入口'),
        NormalModel(title: '合并弹幕', subtitle: '配置入口'),
      ],
      searchKeywordsByTitle: aliases,
    );
    final entries = buildSettingSearchIndex(
      localDiagnosticsEnabled: false,
      sections: [section],
    );
    expect(
      entries.singleWhere((entry) => entry.title == 'AI 视频总结').matches('提示词内容'),
      isTrue,
    );
    expect(
      entries.singleWhere((entry) => entry.title == '合并弹幕').matches('词频向量合并阈值'),
      isTrue,
    );
  });

  test('search reads dynamic subtitles for every query', () {
    var subtitle = '旧值';
    final model = NormalModel(
      title: '动态设置',
      getSubtitle: () => subtitle,
    );
    final entry = SettingSearchEntry(
      model: model,
      owner: '测试',
      title: model.effectiveTitle,
      subtitle: model.effectiveSubtitle,
    );

    expect(entry.matches('旧值'), isTrue);
    subtitle = '新值';
    expect(entry.matches('新值'), isTrue);
    expect(entry.matches('旧值'), isFalse);
  });

  test('local diagnostics search destination follows build capability', () {
    final withoutDiagnostics = buildSettingSearchIndex(
      localDiagnosticsEnabled: false,
      sections: const <SettingSection>[],
    );
    final withDiagnostics = buildSettingSearchIndex(
      localDiagnosticsEnabled: true,
      sections: const <SettingSection>[],
    );

    expect(
      withoutDiagnostics.map((entry) => entry.title),
      ['错误日志'],
    );
    expect(
      withDiagnostics.map((entry) => entry.title),
      ['错误日志', '本地诊断日志'],
    );
  });

  testWidgets('common setting keeps divider metadata and lazy list order', (
    tester,
  ) async {
    final section = SettingSection(
      type: SettingType.privacySetting,
      subtitle: '测试',
      icon: Icons.settings,
      settingsFactory: () => const [
        NormalModel(title: '第一项'),
        NormalModel(title: '第二项'),
      ],
      dividerBeforeIndex: 1,
    );

    await tester.pumpWidget(
      MaterialApp(home: CommonSetting(section: section)),
    );

    expect(find.byType(SimpleScaffold), findsOneWidget);
    final firstY = tester.getCenter(find.text('第一项')).dy;
    final dividerY = tester.getCenter(find.byType(Divider)).dy;
    final secondY = tester.getCenter(find.text('第二项')).dy;
    expect(firstY, lessThan(dividerY));
    expect(dividerY, lessThan(secondY));
  });

  testWidgets('the Navbar label switch keeps its size across dock styles', (
    tester,
  ) async {
    final labelSwitch = settingSectionFor(SettingType.styleSetting)
        .createSettings()
        .whereType<SwitchModel>()
        .singleWhere((model) => model.setKey == SettingBoxKey.showNavBarLabel);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeUtils.getThemeData(
          colorScheme: const ColorScheme.light(),
          isDynamic: false,
        ),
        home: Scaffold(body: labelSwitch.widget),
      ),
    );

    Future<void> changeStyle(GlassStyle style) async {
      await settingBox.put(SettingBoxKey.glassStyle, style.index);
      await tester.pumpAndSettle();
    }

    final material = find.byType(Switch);
    final ordinaryBounds = tester.getRect(material);
    await changeStyle(GlassStyle.soft);
    expect(tester.getRect(material), ordinaryBounds);

    await changeStyle(GlassStyle.liquid);
    final glass = find.byType(LiquidGlassSwitch);
    final track = find.descendant(
      of: glass,
      matching: find.byType(DecoratedBox),
    );
    final trackBounds = tester.getRect(track.first);
    expect(trackBounds.left, closeTo(ordinaryBounds.left, 0.001));
    expect(trackBounds.right, closeTo(ordinaryBounds.right, 0.001));
    expect(trackBounds.height, closeTo(32 * 0.8, 0.001));
    expect(trackBounds.center.dy, closeTo(ordinaryBounds.center.dy, 0.001));
    expect(tester.getSize(glass).height, 48);

    await changeStyle(GlassStyle.none);
    expect(tester.getRect(material), ordinaryBounds);
  });

  testWidgets('keyword filter auto-open runs once per activation', (
    tester,
  ) async {
    var openCount = 0;
    var decoyOpenCount = 0;
    final section = SettingSection(
      type: SettingType.dynamicsSetting,
      subtitle: '测试',
      icon: Icons.settings,
      settingsFactory: () => [
        NormalModel(
          title: '关键词过滤',
          onTap: (_, _) => decoyOpenCount++,
        ),
        NormalModel(
          title: '改名后的过滤入口',
          settingKey: SettingBoxKey.banWordForDyn,
          onTap: (_, _) => openCount++,
        ),
      ],
      keywordFilterKey: SettingBoxKey.banWordForDyn,
    );

    Widget app(bool autoOpen) => MaterialApp(
      home: CommonSetting(
        section: section,
        autoOpenKeywordFilter: autoOpen,
      ),
    );

    await tester.pumpWidget(app(true));
    await tester.pump();
    expect(openCount, 1);

    await tester.pumpWidget(app(true));
    await tester.pump();
    expect(openCount, 1);

    await tester.pumpWidget(app(false));
    await tester.pumpWidget(app(true));
    await tester.pump();
    expect(openCount, 2);
    expect(decoyOpenCount, 0);
  });

  test(
    'nested reply sort uses new key, legacy key, then safe default',
    () async {
      expect(Pref.replyReplySortType, ReplySortType.time);

      await settingBox.put(
        SettingBoxKey.reply2SortType,
        ReplySortType.hot.index,
      );
      expect(Pref.replyReplySortType, ReplySortType.hot);

      await settingBox.put(
        SettingBoxKey.replyReplySortType,
        ReplySortType.time.index,
      );
      expect(Pref.replyReplySortType, ReplySortType.time);

      await settingBox.put(SettingBoxKey.replyReplySortType, 99);
      expect(Pref.replyReplySortType, ReplySortType.hot);

      await settingBox.put(SettingBoxKey.reply2SortType, 'invalid');
      expect(Pref.replyReplySortType, ReplySortType.time);
    },
  );

  test('reply level clamps malformed imported values', () async {
    await settingBox.put(SettingBoxKey.replyMinLevel, -1);
    expect(Pref.replyMinLevel, 0);

    await settingBox.put(SettingBoxKey.replyMinLevel, 7);
    expect(Pref.replyMinLevel, 6);

    await settingBox.put(SettingBoxKey.replyMinLevel, 'invalid');
    expect(Pref.replyMinLevel, 0);

    Pref.replyMinLevel = 99;
    expect(Pref.replyMinLevel, 6);
  });

  test('new font weight wins and legacy values migrate safely', () async {
    final normalIndex = FontWeight.values.indexOf(FontWeight.normal);
    final boldIndex = FontWeight.values.indexOf(FontWeight.bold);

    await settingBox.put(SettingBoxKey.appFontWeight, -1);
    await settingBox.put(SettingBoxKey.appFontWeightV2, boldIndex);
    expect(Pref.appFontWeight, FontWeight.bold);

    await settingBox.clear();
    await settingBox.put(SettingBoxKey.appFontWeight, 4);
    expect(Pref.appFontWeight, FontWeight.values[4]);

    await settingBox.clear();
    await settingBox.put(SettingBoxKey.appFontWeightV2, 99);
    await settingBox.put(SettingBoxKey.appFontWeight, normalIndex);
    expect(Pref.appFontWeight, FontWeight.normal);

    await settingBox.clear();
    await settingBox.put(SettingBoxKey.appFontWeightV2, 'invalid');
    await settingBox.put(SettingBoxKey.appFontWeight, 'invalid');
    expect(Pref.appFontWeight, FontWeight.normal);
  });

  test('effective app font prefers imported custom fonts', () async {
    await settingBox.put(SettingBoxKey.appFont, 'SystemFontFamily');
    expect(Pref.effectiveAppFontFamily, 'SystemFontFamily');

    await settingBox.put(
      SettingBoxKey.customFontFamily,
      'ImportedFontFamily',
    );
    expect(Pref.effectiveAppFontFamily, 'ImportedFontFamily');
  });

  test('normal font weight preserves the theme text hierarchy', () async {
    const colorScheme = ColorScheme.light();
    await settingBox.put(
      SettingBoxKey.appFontWeightV2,
      FontWeight.values.indexOf(FontWeight.normal),
    );
    final baseTheme = ThemeUtils.getThemeData(
      colorScheme: colorScheme,
      isDynamic: false,
    );
    final reference = ThemeData(colorScheme: colorScheme, useMaterial3: true);
    expect(
      baseTheme.textTheme.titleSmall?.fontWeight,
      reference.textTheme.titleSmall?.fontWeight,
    );
    expect(
      baseTheme.textTheme.bodyMedium?.fontWeight,
      reference.textTheme.bodyMedium?.fontWeight,
    );

    await settingBox.put(SettingBoxKey.appFont, 'TestFontFamily');
    final fontTheme = ThemeUtils.getThemeData(
      colorScheme: colorScheme,
      isDynamic: false,
    );

    expect(fontTheme.textTheme.bodyMedium?.fontFamily, 'TestFontFamily');
    expect(
      fontTheme.textTheme.titleSmall?.fontWeight,
      baseTheme.textTheme.titleSmall?.fontWeight,
    );
    expect(
      fontTheme.textTheme.labelLarge?.fontWeight,
      baseTheme.textTheme.labelLarge?.fontWeight,
    );
    expect(
      fontTheme.textTheme.bodyMedium?.fontWeight,
      baseTheme.textTheme.bodyMedium?.fontWeight,
    );

    await settingBox.put(
      SettingBoxKey.appFontWeightV2,
      FontWeight.values.indexOf(FontWeight.bold),
    );
    final boldTheme = ThemeUtils.getThemeData(
      colorScheme: colorScheme,
      isDynamic: false,
    );
    expect(boldTheme.textTheme.titleSmall?.fontWeight, FontWeight.bold);
    expect(boldTheme.textTheme.bodyMedium?.fontWeight, FontWeight.bold);
  });
}
