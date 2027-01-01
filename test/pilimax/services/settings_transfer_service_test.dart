import 'package:PiliMax/pilimax/services/settings_transfer_service.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('旧版无元数据或版本 1 可用，未知版本与错误格式在落盘前拒绝', () {
    for (final version in [1, 2]) {
      final payload = SettingsTransferService.normalize({
        '_meta': {'schemaVersion': version},
        'setting': {SettingBoxKey.saveReply: false},
      });
      expect(payload.setting[SettingBoxKey.saveReply], isFalse);
    }
    for (final meta in [
      {'schemaVersion': 0},
      {'schemaVersion': 3},
      {'schemaVersion': '2'},
      {'format': 'unrelated'},
      true,
    ]) {
      expect(
        () => SettingsTransferService.normalize({'_meta': meta, 'setting': {}}),
        throwsFormatException,
      );
    }
  });

  test('普通备份双向隔离本机路径、授权、服务地址和凭据', () {
    final values = {
      for (final key in {
        ...SettingsTransferService.sensitiveSettingKeys,
        ...SettingsTransferService.deviceSettingKeys,
      })
        key: 'local-only',
      SettingBoxKey.badCertificateCallback: true,
      SettingBoxKey.saveReply: false,
    };
    final exported = SettingsTransferService.buildExportMap(
      setting: values,
      video: {},
      localCache: {'unrecognized': 'local-only'},
    );
    expect(exported['setting'], {SettingBoxKey.saveReply: false});
    expect(exported['localCache'], isEmpty);
    final imported = SettingsTransferService.normalize({'setting': values});
    expect(imported.setting, {SettingBoxKey.saveReply: false});
    expect(
      imported.report.skippedSensitiveKeys,
      contains(SettingBoxKey.aiApiKey),
    );
    expect(
      imported.report.skippedDeviceKeys,
      containsAll([
        SettingBoxKey.webdavUri,
        SettingBoxKey.webdavUsername,
        SettingBoxKey.aiApiUrl,
        SettingBoxKey.badCertificateCallback,
        SettingBoxKey.customFontPath,
        SettingBoxKey.downloadPath,
        SettingBoxKey.appFont,
        SettingBoxKey.customCDNUrl,
        SettingBoxKey.enableDocProvider,
      ]),
    );
    expect(imported.report.message(), isNot(contains('local-only')));
  });

  test('无效枚举、错误类型、非法名单不覆盖有效设置，解码别名有序去重', () {
    final payload = SettingsTransferService.normalize({
      'setting': {
        SettingBoxKey.msgBadgeMode: 99,
        SettingBoxKey.CDNService: 'obsolete',
        SettingBoxKey.btmProgressBehavior: -1,
        SettingBoxKey.subtitlePreferenceV2: 1.5,
        SettingBoxKey.saveReply: 'yes',
        SettingBoxKey.preferCodecs: ['avc1', 'AVC', 'HEVC'],
        SettingBoxKey.preferCodecsCellular: ['AVC', 'unknown'],
      },
      'video': {
        VideoBoxKey.playRepeat: -1,
        VideoBoxKey.speedsList: [1, 1.5],
      },
      'localCache': {
        LocalCacheKey.blackMids: [1, 'bad'],
      },
    });
    expect(payload.setting, {
      SettingBoxKey.preferCodecs: ['AVC', 'HEVC'],
    });
    expect(payload.video, {
      VideoBoxKey.speedsList: [1.0, 1.5],
    });
    expect(payload.localCache, isEmpty);
    expect(payload.report.skippedInvalidKeys, hasLength(8));
    expect(payload.report.summary, contains('8 项'));
    final next = SettingsTransferService.normalize({
      'settings': {
        'defaultDecode': 'hev1',
        'secondDecode': 'hvc1',
      },
    });
    expect(next.setting, {
      SettingBoxKey.preferCodecs: ['HEVC'],
    });
    expect(next.report.skippedInvalidKeys, isEmpty);
  });

  test('normalizes the upstream two-section export', () {
    final payload = SettingsTransferService.normalize({
      'setting': {SettingBoxKey.mainTabBarView: true},
      'video': {'playSpeedDefault': 1.25},
    });

    expect(payload.report.source, SettingsTransferService.upstreamSource);
    expect(payload.setting[SettingBoxKey.mainTabBarView], isTrue);
    expect(payload.video['playSpeedDefault'], 1.25);
    expect(payload.localCache, isEmpty);
  });

  test('normalizes PiliNara legacy aliases and local cache', () {
    final payload = SettingsTransferService.normalize({
      'setting': {
        SettingBoxKey.appFontWeight: 4,
        SettingBoxKey.reply2SortType: 2,
        SettingBoxKey.appRcmd: true,
      },
      'video': const <String, dynamic>{},
      'localCache': {
        LocalCacheKey.blackMids: [1, 2],
        'notSupportedByPiliMax': true,
      },
    });

    expect(payload.report.source, SettingsTransferService.pilinaraSource);
    expect(
      payload.setting[SettingBoxKey.appFontWeightV2],
      4,
    );
    expect(
      payload.setting[SettingBoxKey.replyReplySortType],
      2,
    );
    expect(payload.setting[SettingBoxKey.rcmdMode], 0);
    expect(payload.localCache, containsPair(LocalCacheKey.blackMids, [1, 2]));
    expect(
      payload.report.skippedUnknownLocalCacheKeys,
      contains('notSupportedByPiliMax'),
    );
  });

  test(
    'exports a self-describing PiliMax payload with compatibility aliases',
    () {
      final exported = SettingsTransferService.buildExportMap(
        setting: {
          SettingBoxKey.appFontWeightV2: 5,
          SettingBoxKey.replyReplySortType: 1,
          SettingBoxKey.rcmdMode: 2,
          SettingBoxKey.aiApiKey: 'secret',
        },
        video: const <String, dynamic>{},
        localCache: const <String, dynamic>{},
      );
      final meta = exported['_meta'] as Map;
      final setting = exported['setting'] as Map;

      expect(meta['source'], SettingsTransferService.pilimaxSource);
      expect(meta['defaultSourceOrder'], [
        SettingsTransferService.upstreamSource,
        SettingsTransferService.pilinaraSource,
      ]);
      expect(setting[SettingBoxKey.appFontWeight], 5);
      expect(setting[SettingBoxKey.reply2SortType], 1);
      expect(setting[SettingBoxKey.appRcmd], isFalse);
      expect(setting.containsKey(SettingBoxKey.aiApiKey), isFalse);
    },
  );

  test('accepts a settings-only payload and preserves missing sections', () {
    final payload = SettingsTransferService.normalize({
      'settings': {SettingBoxKey.mainTabBarView: false},
    });

    expect(payload.setting[SettingBoxKey.mainTabBarView], isFalse);
    expect(payload.video, isEmpty);
    expect(payload.localCache, isEmpty);
  });

  test('drops invalid glass styles and preserves bottom lift', () {
    final exported = SettingsTransferService.buildExportMap(
      setting: {
        SettingBoxKey.glassStyle: 99,
        SettingBoxKey.floatingNavBottomLift: 24.0,
      },
      video: const <String, dynamic>{},
      localCache: const <String, dynamic>{},
    );
    final payload = SettingsTransferService.normalize(exported);

    expect(payload.setting.containsKey(SettingBoxKey.glassStyle), isFalse);
    expect(payload.setting[SettingBoxKey.floatingNavBottomLift], 24.0);
    expect(payload.report.skippedSensitiveKeys, isEmpty);
  });

  test('normalizes invalid glass style and bottom lift values', () {
    final payload = SettingsTransferService.normalize({
      'setting': {
        SettingBoxKey.glassStyle: 1.5,
        SettingBoxKey.floatingNavBottomLift: 99,
      },
    });

    expect(payload.setting.containsKey(SettingBoxKey.glassStyle), isFalse);
    expect(payload.setting[SettingBoxKey.floatingNavBottomLift], 50.0);
  });

  test('keeps liquid glass style and clamps its strength', () {
    final payload = SettingsTransferService.normalize({
      'setting': {
        SettingBoxKey.glassStyle: 2,
        SettingBoxKey.liquidGlassStrength: 140,
      },
    });

    expect(payload.setting[SettingBoxKey.glassStyle], 2);
    expect(payload.setting[SettingBoxKey.liquidGlassStrength], 100);

    final negative = SettingsTransferService.normalize({
      'setting': {SettingBoxKey.liquidGlassStrength: -8},
    });
    expect(negative.setting[SettingBoxKey.liquidGlassStrength], 0);

    final invalid = SettingsTransferService.normalize({
      'setting': {SettingBoxKey.liquidGlassStrength: 'high'},
    });
    expect(
      invalid.setting.containsKey(SettingBoxKey.liquidGlassStrength),
      isFalse,
    );
  });

  test('drops obsolete liquid glass quality from imports and exports', () {
    const qualityKey = 'liquidGlassQuality';
    const strengthKey = SettingBoxKey.liquidGlassStrength;
    for (final quality in ['standard', 'ultra', 'max', 1, null]) {
      final setting = {qualityKey: quality, strengthKey: 73};
      final imported = SettingsTransferService.normalize({'setting': setting});
      expect(imported.setting, {strengthKey: 73});

      final exported = SettingsTransferService.buildExportMap(
        setting: setting,
        video: const {},
        localCache: const {},
      );
      expect(exported['setting'], {strengthKey: 73});
      expect(setting.containsKey(qualityKey), isTrue);
    }
  });
}
