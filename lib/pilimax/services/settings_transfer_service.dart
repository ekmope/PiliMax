import 'package:PiliMax/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:PiliMax/models/common/dynamic/dynamics_type.dart';
import 'package:PiliMax/models/common/dynamic/up_panel_position.dart';
import 'package:PiliMax/models/common/msg/msg_unread_type.dart';
import 'package:PiliMax/models/common/reply/reply_sort_type.dart';
import 'package:PiliMax/models/common/sponsor_block/skip_type.dart';
import 'package:PiliMax/models/common/video/cdn_type.dart';
import 'package:PiliMax/models/common/video/subtitle_pref_type.dart';
import 'package:PiliMax/pilimax/models/common/rcmd_mode.dart';
import 'package:PiliMax/pilimax/services/codec_preferences.dart';
import 'package:PiliMax/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliMax/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/pilimax/common/widgets/glass_style.dart';

final class SettingsImportReport {
  final String? source;
  final Set<String> migratedKeys = <String>{};
  final Set<String> skippedSensitiveKeys = <String>{};
  final Set<String> skippedUnknownLocalCacheKeys = <String>{};
  final Set<String> skippedInvalidFilterKeys = <String>{};

  final Set<String> skippedDeviceKeys = <String>{};
  final Set<String> skippedInvalidKeys = <String>{};

  SettingsImportReport({this.source});

  String get summary {
    final local = skippedSensitiveKeys.length + skippedDeviceKeys.length;
    return [
      if (migratedKeys.isNotEmpty) '迁移 ${migratedKeys.length} 项',
      if (local > 0) '保留本机设置 $local 项',
      if (skippedUnknownLocalCacheKeys.isNotEmpty)
        '跳过未知缓存 ${skippedUnknownLocalCacheKeys.length} 项',
      if (skippedInvalidFilterKeys.isNotEmpty)
        '跳过无效过滤规则 ${skippedInvalidFilterKeys.length} 项',
      if (skippedInvalidKeys.isNotEmpty)
        '跳过无效设置 ${skippedInvalidKeys.length} 项',
    ].join('，');
  }

  String message([String action = '导入']) {
    final detail = summary;
    return detail.isEmpty ? '$action成功' : '$action完成，$detail';
  }
}

final class SettingsTransferPayload {
  final Map<dynamic, dynamic> setting;
  final Map<dynamic, dynamic> video;
  final Map<String, dynamic> localCache;
  final SettingsImportReport report;

  const SettingsTransferPayload({
    required this.setting,
    required this.video,
    required this.localCache,
    required this.report,
  });
}

abstract final class SettingsTransferService {
  static const format = 'pili-settings';
  static const schemaVersion = 2;
  static const upstreamSource = 'PiliPlus';
  static const pilinaraSource = 'PiliNara';
  static const pilimaxSource = 'PiliMax';
  static const defaultSourceOrder = <String>[upstreamSource, pilinaraSource];
  static const settingSection = 'setting';
  static const videoSection = 'video';
  static const localCacheSection = 'localCache';
  static const _obsoleteGlassQualityKey = 'liquidGlassQuality';

  static const sensitiveSettingKeys = <String>{
    SettingBoxKey.aiApiKey,
    SettingBoxKey.webdavPassword,
    SettingBoxKey.blockUserID,
    SettingBoxKey.buvid,
  };

  // 连接地址、授权决定和本机文件路径不能与其他设备的凭据或目录混用。
  static const deviceSettingKeys = <String>{
    SettingBoxKey.aiApiUrl,
    SettingBoxKey.aiModelListCache,
    SettingBoxKey.aiModelListCacheTime,
    SettingBoxKey.webdavUri,
    SettingBoxKey.webdavUsername,
    SettingBoxKey.webdavDirectory,
    SettingBoxKey.blockServer,
    SettingBoxKey.badCertificateCallback,
    SettingBoxKey.enableSystemProxy,
    SettingBoxKey.systemProxyHost,
    SettingBoxKey.systemProxyPort,
    SettingBoxKey.customCDNUrl,
    SettingBoxKey.enableDocProvider,
    SettingBoxKey.downloadPath,
    SettingBoxKey.appFont,
    SettingBoxKey.customAppFont,
    SettingBoxKey.customAppFontNames,
    SettingBoxKey.customFontPath,
    SettingBoxKey.customFontFamily,
    SettingBoxKey.customFontName,
    SettingBoxKey.customDanmakuFontPath,
    SettingBoxKey.customDanmakuFontFamily,
    SettingBoxKey.customDanmakuFontName,
  };

  static const _enumValues = <String, List<Enum>>{
    SettingBoxKey.msgBadgeMode: DynamicBadgeMode.values,
    SettingBoxKey.dynamicBadgeMode: DynamicBadgeMode.values,
    SettingBoxKey.btmProgressBehavior: BtmProgressBehavior.values,
    SettingBoxKey.subtitlePreferenceV2: SubtitlePrefType.values,
    SettingBoxKey.rcmdMode: RcmdMode.values,
    SettingBoxKey.defaultDynamicType: DynamicsTabType.values,
    SettingBoxKey.fullScreenMode: FullScreenMode.values,
    SettingBoxKey.upPanelPosition: UpPanelPosition.values,
    SettingBoxKey.replySortType: ReplySortType.values,
    SettingBoxKey.replyReplySortType: ReplySortType.values,
    SettingBoxKey.pgcSkipType: SkipType.values,
    SettingBoxKey.audioPlayMode: PlayRepeat.values,
  };

  static bool _validIndex(Object? value, List<Enum> values) =>
      value is int && value >= 0 && value < values.length;

  static const exportableLocalCacheKeys = <String>{
    LocalCacheKey.historyPause,
    LocalCacheKey.blackMids,
    LocalCacheKey.dynamicsBlockedMids,
    LocalCacheKey.whitelistMids,
    LocalCacheKey.recommendBlockedMids,
    LocalCacheKey.replyBlockedMids,
    LocalCacheKey.remarkMids,
    LocalCacheKey.danmakuFilterRules,
  };

  static Map<String, dynamic> buildExportMap({
    required Map<dynamic, dynamic> setting,
    required Map<dynamic, dynamic> video,
    required Map<String, dynamic> localCache,
    bool includeSensitive = false,
  }) {
    final settingValues = <String, dynamic>{};
    for (final entry in setting.entries) {
      if (entry.key is! String) {
        continue;
      }
      final key = entry.key as String;
      if (key == _obsoleteGlassQualityKey || deviceSettingKeys.contains(key)) {
        continue;
      }
      if (!includeSensitive && sensitiveSettingKeys.contains(key)) {
        continue;
      }
      settingValues[key] = entry.value;
    }
    _addCompatibilityAliases(settingValues);

    return {
      '_meta': {
        'format': format,
        'schemaVersion': schemaVersion,
        'source': pilimaxSource,
        'defaultSourceOrder': defaultSourceOrder,
      },
      settingSection: settingValues,
      videoSection: Map<String, dynamic>.fromEntries(
        video.entries
            .where((entry) => entry.key is String)
            .map((entry) => MapEntry(entry.key as String, entry.value)),
      ),
      localCacheSection: {
        for (final entry in localCache.entries)
          if (exportableLocalCacheKeys.contains(entry.key))
            entry.key: entry.value,
      },
    };
  }

  static SettingsTransferPayload normalize(Map<dynamic, dynamic> input) {
    final meta = input['_meta'];
    if (meta != null) {
      if (meta is! Map ||
          (meta.containsKey('format') && meta['format'] != format)) {
        throw const FormatException('设置文件格式不受支持');
      }
      final version = meta['schemaVersion'];
      if (meta.containsKey('schemaVersion') &&
          (version is! int || version < 1 || version > schemaVersion)) {
        throw const FormatException('设置文件版本不受支持，请检查来源或升级应用');
      }
    }
    final importedSetting = _readSection(input, settingSection, const [
      'settings',
    ]);
    final importedVideo = _readSection(input, videoSection, const ['videos']);
    if (importedSetting is! Map ||
        (importedVideo != null && importedVideo is! Map)) {
      throw const FormatException('设置文件格式无效');
    }

    final report = SettingsImportReport(source: _sourceOf(input));
    final setting = _normalizeSetting(importedSetting, report);
    final video = importedVideo is Map
        ? _normalizeMap(importedVideo, 'video')
        : <dynamic, dynamic>{};
    if (video.containsKey(VideoBoxKey.playRepeat) &&
        !_validIndex(video[VideoBoxKey.playRepeat], PlayRepeat.values)) {
      video.remove(VideoBoxKey.playRepeat);
      report.skippedInvalidKeys.add(VideoBoxKey.playRepeat);
    }
    if (video.containsKey(VideoBoxKey.speedsList)) {
      final speeds = video[VideoBoxKey.speedsList];
      if (speeds is List &&
          speeds.isNotEmpty &&
          speeds.every((v) => v is num && v.isFinite && v > 0)) {
        video[VideoBoxKey.speedsList] = speeds
            .cast<num>()
            .map((v) => v.toDouble())
            .toList();
      } else {
        video.remove(VideoBoxKey.speedsList);
        report.skippedInvalidKeys.add(VideoBoxKey.speedsList);
      }
    }
    final localCache = <String, dynamic>{};
    final importedLocalCache = _readSection(input, localCacheSection, const [
      'local_cache',
    ]);
    if (importedLocalCache != null) {
      if (importedLocalCache is! Map) {
        throw const FormatException('设置文件格式无效');
      }
      for (final entry in importedLocalCache.entries) {
        if (entry.key is! String) {
          throw const FormatException('设置文件格式无效');
        }
        final key = entry.key as String;
        if (!exportableLocalCacheKeys.contains(key)) {
          report.skippedUnknownLocalCacheKeys.add(key);
          continue;
        }
        final value = entry.value;
        final valid = switch (key) {
          LocalCacheKey.historyPause => value is bool,
          LocalCacheKey.blackMids || LocalCacheKey.dynamicsBlockedMids =>
            value is List && value.every((mid) => mid is int),
          LocalCacheKey.danmakuFilterRules =>
            value is Map &&
                const ['dmFilterString', 'dmRegExp', 'dmUid'].every(
                  (name) =>
                      !value.containsKey(name) ||
                      (value[name] is List &&
                          (value[name] as List).every(
                            (item) => item is String,
                          )),
                ),
          _ =>
            value is Map &&
                value.entries.every(
                  (entry) =>
                      int.tryParse('${entry.key}') != null &&
                      entry.value is String,
                ),
        };
        if (valid) {
          localCache[key] = value;
        } else {
          report.skippedInvalidKeys.add(key);
        }
      }
    }

    return SettingsTransferPayload(
      setting: setting,
      video: video,
      localCache: localCache,
      report: report,
    );
  }

  static dynamic _readSection(
    Map<dynamic, dynamic> input,
    String name,
    List<String> aliases,
  ) {
    if (input.containsKey(name)) {
      return input[name];
    }
    for (final alias in aliases) {
      if (input.containsKey(alias)) {
        return input[alias];
      }
    }
    return null;
  }

  static String? _sourceOf(Map<dynamic, dynamic> input) {
    final meta = input['_meta'];
    if (meta is Map && meta['source'] is String) {
      return meta['source'] as String;
    }
    if (input.containsKey(localCacheSection) ||
        input.containsKey('local_cache')) {
      return pilinaraSource;
    }
    return upstreamSource;
  }

  static Map<dynamic, dynamic> _normalizeSetting(
    Map<dynamic, dynamic> source,
    SettingsImportReport report,
  ) {
    final values = _normalizeMap(source, 'setting');
    for (final key in deviceSettingKeys) {
      if (values.containsKey(key)) {
        values.remove(key);
        report.skippedDeviceKeys.add(key);
      }
    }
    for (final key in sensitiveSettingKeys) {
      if (values.containsKey(key)) {
        values.remove(key);
        report.skippedSensitiveKeys.add(key);
      }
    }

    _copyAlias(
      values,
      canonical: SettingBoxKey.appFontWeightV2,
      legacy: SettingBoxKey.appFontWeight,
      report: report,
    );
    _copyAlias(
      values,
      canonical: SettingBoxKey.replyReplySortType,
      legacy: SettingBoxKey.reply2SortType,
      report: report,
    );
    if (!values.containsKey(SettingBoxKey.rcmdMode) &&
        values[SettingBoxKey.appRcmd] is bool) {
      values[SettingBoxKey.rcmdMode] = values[SettingBoxKey.appRcmd] == true
          ? 0
          : 1;
      report.migratedKeys.add(
        '${SettingBoxKey.appRcmd}->${SettingBoxKey.rcmdMode}',
      );
    }

    _normalizeGlassSettings(values, report);
    _normalizeCodecs(values, report);
    values
      ..removeWhere((key, value) {
        final enums = _enumValues[key];
        final valid = enums != null
            ? _validIndex(value, enums)
            : switch (key) {
                SettingBoxKey.CDNService => CDNService.values.any(
                  (e) => e.name == value,
                ),
                SettingBoxKey.msgUnReadTypeV2 =>
                  value is List &&
                      value.every((v) => _validIndex(v, MsgUnReadType.values)),
                SettingBoxKey.blockSettings =>
                  value is List &&
                      value.every((v) => _validIndex(v, SkipType.values)),
                SettingBoxKey.blockColor =>
                  value is List && value.every((v) => v is String),
                SettingBoxKey.saveReply ||
                SettingBoxKey.mainTabBarView => value is bool,
                _ => true,
              };
        if (!valid) report.skippedInvalidKeys.add(key);
        return !valid;
      })
      ..remove(SettingBoxKey.appFontWeight)
      ..remove(SettingBoxKey.reply2SortType)
      ..remove(SettingBoxKey.appRcmd)
      ..remove(_obsoleteGlassQualityKey);
    return values;
  }

  static void _normalizeCodecs(
    Map<dynamic, dynamic> values,
    SettingsImportReport report,
  ) {
    const legacy = CodecPreferences.legacyKeys;
    if (values.containsKey(legacy.first) &&
        !values.containsKey(SettingBoxKey.preferCodecs)) {
      final names = CodecPreferences.legacyOrder(
        values[legacy.first],
        values[legacy.last],
      );
      if (names != null) {
        values[SettingBoxKey.preferCodecs] = names;
        report.migratedKeys.add(SettingBoxKey.preferCodecs);
      } else {
        report.skippedInvalidKeys.add(legacy.first);
      }
    }
    for (final key in legacy) {
      values.remove(key);
    }
    for (final key in const [
      SettingBoxKey.preferCodecs,
      SettingBoxKey.preferCodecsCellular,
    ]) {
      if (!values.containsKey(key)) continue;
      final codecs = CodecPreferences.parse(values[key]);
      if (codecs == null) {
        values.remove(key);
        report.skippedInvalidKeys.add(key);
      } else {
        values[key] = codecs.map((codec) => codec.name).toList();
      }
    }
  }

  static void _normalizeGlassSettings(
    Map<dynamic, dynamic> values,
    SettingsImportReport report,
  ) {
    if (values.containsKey(SettingBoxKey.glassStyle)) {
      final style = GlassStyle.tryFromIndex(
        values[SettingBoxKey.glassStyle],
      );
      if (style == null) {
        values.remove(SettingBoxKey.glassStyle);
        report.skippedInvalidKeys.add(SettingBoxKey.glassStyle);
      } else {
        values[SettingBoxKey.glassStyle] = style.index;
      }
    }

    if (values.containsKey(SettingBoxKey.floatingNavBottomLift)) {
      final value = values[SettingBoxKey.floatingNavBottomLift];
      if (value is num && value.isFinite) {
        values[SettingBoxKey.floatingNavBottomLift] = value
            .clamp(0.0, kMaxFloatingNavBottomLift)
            .toDouble();
      } else {
        values.remove(SettingBoxKey.floatingNavBottomLift);
        report.skippedInvalidKeys.add(SettingBoxKey.floatingNavBottomLift);
      }
    }

    if (values.containsKey(SettingBoxKey.liquidGlassStrength)) {
      final value = values[SettingBoxKey.liquidGlassStrength];
      if (value is num && value.isFinite) {
        values[SettingBoxKey.liquidGlassStrength] = value.round().clamp(
          0,
          kMaxLiquidGlassStrength,
        );
      } else {
        values.remove(SettingBoxKey.liquidGlassStrength);
        report.skippedInvalidKeys.add(SettingBoxKey.liquidGlassStrength);
      }
    }
  }

  static Map<dynamic, dynamic> _normalizeMap(
    Map<dynamic, dynamic> source,
    String section,
  ) {
    final values = <dynamic, dynamic>{};
    for (final entry in source.entries) {
      if (entry.key is! String) {
        throw FormatException('$section 设置键无效');
      }
      values[entry.key] = entry.value;
    }
    return values;
  }

  static void _copyAlias(
    Map<dynamic, dynamic> values, {
    required String canonical,
    required String legacy,
    required SettingsImportReport report,
  }) {
    if (!values.containsKey(canonical) && values.containsKey(legacy)) {
      values[canonical] = values[legacy];
      report.migratedKeys.add('$legacy->$canonical');
    }
  }

  static void _addCompatibilityAliases(Map<String, dynamic> values) {
    final fontWeight = values[SettingBoxKey.appFontWeightV2];
    if (fontWeight != null &&
        !values.containsKey(SettingBoxKey.appFontWeight)) {
      values[SettingBoxKey.appFontWeight] = fontWeight;
    }

    final replySort = values[SettingBoxKey.replyReplySortType];
    if (replySort != null &&
        !values.containsKey(SettingBoxKey.reply2SortType)) {
      values[SettingBoxKey.reply2SortType] = replySort;
    }

    final rcmdMode = values[SettingBoxKey.rcmdMode];
    if (rcmdMode is int && !values.containsKey(SettingBoxKey.appRcmd)) {
      // The legacy boolean cannot represent the merged mode; app/web is the
      // closest compatible representation for older PiliPlus builds. Treat
      // merged mode as web so it does not silently enable app-only requests.
      values[SettingBoxKey.appRcmd] = rcmdMode == 0;
    }
  }
}
