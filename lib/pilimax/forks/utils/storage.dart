import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliMax/models/model_owner.dart';
import 'package:PiliMax/models/user/danmaku_rule.dart';
import 'package:PiliMax/models/user/danmaku_rule_adapter.dart';
import 'package:PiliMax/models/user/info.dart';
import 'package:PiliMax/pilimax/utils/android/android_mmkv_box.dart';
import 'package:PiliMax/pilimax/utils/android/android_mmkv_recovery.dart';
import 'package:PiliMax/pilimax/utils/android/android_mmkv_storage_codec.dart';
import 'package:PiliMax/pilimax/utils/cache_policy.dart';
import 'package:PiliMax/pilimax/utils/filter_pattern_compiler.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/pilimax/services/settings_transfer_service.dart';
import 'package:PiliMax/pilimax/services/codec_preferences.dart';
import 'package:PiliMax/plugin/pl_player/models/fullscreen_layout.dart';
import 'package:PiliMax/plugin/pl_player/models/toolbar_preferences.dart';
import 'package:PiliMax/utils/accounts/account_adapter.dart';
import 'package:PiliMax/pilimax/utils/accounts/account_storage.dart';
import 'package:PiliMax/utils/accounts/account_type_adapter.dart';
import 'package:PiliMax/utils/accounts/cookie_jar_adapter.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:PiliMax/utils/path_utils.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/utils/set_int_adapter.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:PiliMax/pilimax/utils/storage_init_resource_tracker.dart';
import 'package:PiliMax/pilimax/utils/storage/reply_cache_store.dart';
import 'package:PiliMax/pilimax/utils/storage/watch_progress_store.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;

abstract final class GStorage {
  static late final Box<UserInfoData> userInfo;
  static late final Box<dynamic> historyWord;
  static late final Box<dynamic> localCache;
  static late final Box<dynamic> setting;
  static late final Box<dynamic> video;
  static late final Box<String> _androidMmkvMigrationState;
  static late final Box<int> watchProgress;
  static late final WatchProgressStore watchProgressStore;
  static const exportableLocalCacheKeys =
      SettingsTransferService.exportableLocalCacheKeys;

  static late final Box<Uint8List>? reply;
  static late final ReplyCacheStore replyCacheStore;
  static Future<void>? _initFuture;
  static bool _initialized = false;
  static bool _hiveConfigured = false;

  static const _migrationStateBoxName = 'androidMmkvMigrationState';
  static const _androidMmkvBoxNames = {
    'userinfo',
    'localcache',
    'setting',
    'historyword',
    'video',
    'watchprogress',
    'reply',
  };

  static Future<void> init() {
    if (_initialized) return Future<void>.value();
    final pending = _initFuture;
    if (pending != null) return pending;
    final future = _initOnce();
    _initFuture = future;
    return future.whenComplete(() {
      if (identical(_initFuture, future)) {
        _initFuture = null;
      }
    });
  }

  static Future<void> _initOnce() async {
    _configureHive();
    final resources = StorageInitResourceTracker();
    try {
      resources.watchHiveBox<String>(_migrationStateBoxName);
      final migrationStateBox = resources.own(
        await Hive.openBox<String>(
          _migrationStateBoxName,
          compactionStrategy: (entries, deletedEntries) => deletedEntries > 4,
        ),
        (box) => box.close(),
      );
      final migrationState = HiveAndroidMmkvMigrationState(migrationStateBox);

      late Box<UserInfoData> nextUserInfo;
      late Box<dynamic> nextLocalCache;
      late Box<dynamic> nextSetting;
      late Box<dynamic> nextHistoryWord;
      late Box<dynamic> nextVideo;

      await Future.wait([
        openAndroidMmkvBackedBox<UserInfoData>(
          name: 'userInfo',
          valueEncoder: AndroidMmkvStorageCodec.encodeUserInfoData,
          valueDecoder: AndroidMmkvStorageCodec.decodeUserInfoData,
          migrationState: migrationState,
          openHive: () {
            resources.watchHiveBox<UserInfoData>('userInfo');
            return Hive.openBox<UserInfoData>(
              'userInfo',
              compactionStrategy: (int entries, int deletedEntries) {
                return deletedEntries > 2;
              },
            );
          },
        ).then((box) {
          nextUserInfo = resources.own(box, (box) => box.close());
        }),
        openAndroidMmkvBackedBox<dynamic>(
          name: 'localCache',
          valueEncoder: AndroidMmkvStorageCodec.encodeLocalCacheValue,
          valueDecoder: AndroidMmkvStorageCodec.decodeLocalCacheValue,
          migrationState: migrationState,
          openHive: () {
            resources.watchHiveBox('localCache');
            return Hive.openBox(
              'localCache',
              compactionStrategy: (int entries, int deletedEntries) {
                return deletedEntries > 4;
              },
            );
          },
        ).then((box) {
          nextLocalCache = resources.own(box, (box) => box.close());
        }),
        openAndroidMmkvBackedBox<dynamic>(
          name: 'setting',
          migrationState: migrationState,
          openHive: () {
            resources.watchHiveBox('setting');
            return Hive.openBox('setting');
          },
        ).then((box) {
          nextSetting = resources.own(box, (box) => box.close());
        }),
        openAndroidMmkvBackedBox<dynamic>(
          name: 'historyWord',
          migrationState: migrationState,
          openHive: () {
            resources.watchHiveBox('historyWord');
            return Hive.openBox(
              'historyWord',
              compactionStrategy: (int entries, int deletedEntries) {
                return deletedEntries > 10;
              },
            );
          },
        ).then((box) {
          nextHistoryWord = resources.own(box, (box) => box.close());
        }),
        openAndroidMmkvBackedBox<dynamic>(
          name: 'video',
          migrationState: migrationState,
          openHive: () {
            resources.watchHiveBox('video');
            return Hive.openBox('video');
          },
        ).then((box) {
          nextVideo = resources.own(box, (box) => box.close());
        }),
      ]);
      await _normalizeAutoClearCachePeriod(nextSetting);
      try {
        await CodecPreferences.migrate(nextSetting);
      } catch (error, stack) {
        // Read-only fallback remains available if a storage write failed.
        Utils.reportError(
          StateError('Codec migration failed (${error.runtimeType})'),
          stack,
          'GStorage.codecMigration',
        );
      }

      final nextWatchProgress = resources.own(
        await openAndroidMmkvBackedBox<int>(
          name: 'watchProgress',
          migrationState: migrationState,
          keyComparator: _intStrDescKeyComparator,
          loadMode: AndroidMmkvLoadMode.lazy,
          openHive: () {
            resources.watchHiveBox<int>('watchProgress');
            return Hive.openBox<int>(
              'watchProgress',
              keyComparator: _intStrDescKeyComparator,
              compactionStrategy: (entries, deletedEntries) {
                return deletedEntries > 4;
              },
            );
          },
        ),
        (box) => box.close(),
      );
      final nextWatchProgressStore = WatchProgressStore(
        nextWatchProgress,
        orderStore: nextLocalCache,
      );
      await nextWatchProgressStore.enforceLimit();

      final saveReply = nextSetting.get(
        SettingBoxKey.saveReply,
        defaultValue: true,
      ) as bool;
      final Box<Uint8List>? nextReply;
      if (saveReply) {
        nextReply = resources.own<Box<Uint8List>>(
          await openAndroidMmkvBackedBox<Uint8List>(
            name: 'reply',
            migrationState: migrationState,
            keyComparator: _intStrDescKeyComparator,
            loadMode: AndroidMmkvLoadMode.lazy,
            openHive: () {
              resources.watchHiveBox<Uint8List>('reply');
              return Hive.openBox<Uint8List>(
                'reply',
                keyComparator: _intStrDescKeyComparator,
                compactionStrategy: (entries, deletedEntries) {
                  return deletedEntries > 10;
                },
              );
            },
          ),
          (box) => box.close(),
        );
      } else {
        nextReply = null;
      }
      final nextReplyCacheStore = ReplyCacheStore(
        nextReply,
        orderStore: nextLocalCache,
      );
      await nextReplyCacheStore.enforceLimit();

      resources
        ..watchHiveBox<LoginAccount>(AccountStorage.accountBoxName)
        ..watchHiveBox<LoginAccount>(AccountStorage.quarantineBoxName);
      await Accounts.init();

      userInfo = nextUserInfo;
      localCache = nextLocalCache;
      setting = nextSetting;
      historyWord = nextHistoryWord;
      video = nextVideo;
      _androidMmkvMigrationState = migrationStateBox;
      watchProgress = nextWatchProgress;
      watchProgressStore = nextWatchProgressStore;
      reply = nextReply;
      replyCacheStore = nextReplyCacheStore;
      _initialized = true;
      resources.commit();
    } catch (error, stackTrace) {
      await resources.rollback();
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  static Future<AndroidMmkvRecoveryBackup> backupAndResetAndroidMmkvFailure(
    AndroidMmkvMigrationException failure,
  ) async {
    final boxName = failure.boxName.toLowerCase();
    if (!_androidMmkvBoxNames.contains(boxName)) {
      throw const AndroidMmkvRecoveryException('unknown_box');
    }
    _configureHive();
    final stateWasOpen = Hive.isBoxOpen(_migrationStateBoxName);
    final stateBox = stateWasOpen
        ? Hive.box<String>(_migrationStateBoxName)
        : await Hive.openBox<String>(
            _migrationStateBoxName,
            compactionStrategy: (entries, deletedEntries) => deletedEntries > 4,
          );
    try {
      return await AndroidMmkvRecoveryService(
        backupDirectory: Directory(
          path.join(appSupportDirPath, 'storage_recovery'),
        ),
        legacyHiveDirectory: Directory(path.join(appSupportDirPath, 'hive')),
        migrationState: HiveAndroidMmkvMigrationState(stateBox),
      ).backupAndReset(failure);
    } finally {
      if (!stateWasOpen) {
        await stateBox.close();
      }
    }
  }

  static void _configureHive() {
    if (_hiveConfigured) return;
    Hive.init(path.join(appSupportDirPath, 'hive'));
    regAdapter();
    _hiveConfigured = true;
  }

  static String exportAllSettings({
    bool includeSensitive = false,
    bool includeBlacklist = true,
  }) {
    // 导出需要保存的 localCache 数据，排除临时数据
    final localCacheData = <String, dynamic>{};
    for (final key in exportableLocalCacheKeys) {
      if (!includeBlacklist && key == LocalCacheKey.blackMids) continue;
      final value = localCache.get(key);
      if (value != null) {
        localCacheData[key] = _encodeLocalCacheValue(key, value);
      }
    }

    return Utils.jsonEncoder.convert(
      SettingsTransferService.buildExportMap(
        setting: setting.toMap(),
        video: video.toMap(),
        localCache: localCacheData,
        includeSensitive: includeSensitive,
      ),
    );
  }

  static Future<SettingsImportReport> importAllSettings(String data) =>
      _importDecodedSettings(jsonDecode(data));

  static Future<SettingsImportReport> _importDecodedSettings(dynamic decoded) {
    if (decoded is! Map) {
      throw const FormatException('设置文件格式无效');
    }
    return importAllJsonSettings(Map<String, dynamic>.from(decoded));
  }

  static Future<SettingsImportReport> importAllJsonSettings(
    Map<String, dynamic> map, {
    bool replaceExisting = false,
  }) async {
    final payload = SettingsTransferService.normalize(map);
    final settingValues = Map<dynamic, dynamic>.from(payload.setting)
      ..removeWhere((key, value) {
        if (Pref.acceptsImportedValue(key, value)) return false;
        payload.report.skippedInvalidKeys.add(key);
        return true;
      });
    if (settingValues.containsKey(SettingBoxKey.autoClearCachePeriod)) {
      settingValues[SettingBoxKey.autoClearCachePeriod] =
          CacheAutoClearPeriod.normalize(
            settingValues[SettingBoxKey.autoClearCachePeriod],
          );
    }

    for (final key in const [
      SettingBoxKey.banWordForRecommend,
      SettingBoxKey.banWordForRecommendUpName,
      SettingBoxKey.banWordForReply,
      SettingBoxKey.banWordForReplyUpName,
      SettingBoxKey.banWordForZone,
      SettingBoxKey.banWordForDyn,
    ]) {
      if (!settingValues.containsKey(key)) {
        continue;
      }
      try {
        FilterPatternCompiler.validateStoredSettings(
          <dynamic, dynamic>{key: settingValues[key]},
          [key],
        );
      } on FilterPatternException {
        settingValues.remove(key);
        payload.report.skippedInvalidFilterKeys.add(key);
      }
    }

    final videoValues = Map<dynamic, dynamic>.from(payload.video);
    final localCacheValues = <String, dynamic>{};
    for (final entry in payload.localCache.entries) {
      try {
        localCacheValues[entry.key] = _decodeLocalCacheValue(
          entry.key,
          entry.value,
        );
      } on FormatException {
        if (entry.key != LocalCacheKey.danmakuFilterRules) rethrow;
        payload.report.skippedInvalidFilterKeys.add(entry.key);
      }
    }
    final settingSnapshot = setting.toMap();
    final videoSnapshot = video.toMap();
    final localCacheSnapshot = localCache.toMap();
    _syncImportedToolbarVisibility(
      settingValues,
      settingSnapshot,
      replaceExisting: replaceExisting,
    );
    try {
      if (replaceExisting) {
        for (final key in {
          ...SettingsTransferService.sensitiveSettingKeys,
          ...SettingsTransferService.deviceSettingKeys,
          ...payload.report.skippedInvalidFilterKeys,
          ...payload.report.skippedInvalidKeys,
        }) {
          if (settingSnapshot.containsKey(key)) {
            settingValues[key] = settingSnapshot[key];
          }
          if (videoSnapshot.containsKey(key)) {
            videoValues[key] = videoSnapshot[key];
          }
          if (localCacheSnapshot.containsKey(key)) {
            localCacheValues[key] = localCacheSnapshot[key];
          }
        }
        await _replaceBox(setting, settingValues);
        await _replaceBox(video, videoValues);
        await _replaceBox(localCache, localCacheValues);
      } else {
        await setting.putAll(settingValues);
        await video.putAll(videoValues);
        await localCache.putAll(localCacheValues);
      }
    } catch (error, stackTrace) {
      try {
        await _replaceBox(setting, settingSnapshot);
        await _replaceBox(video, videoSnapshot);
        await _replaceBox(localCache, localCacheSnapshot);
      } catch (rollbackError, rollbackStackTrace) {
        try {
          Utils.reportError(
            StateError(
              'Settings rollback failed (${rollbackError.runtimeType})',
            ),
            rollbackStackTrace,
            'GStorage.importAllSettings.rollback',
          );
        } catch (_) {
          // Preserve the import error even if reporting also fails.
        }
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
    // 导入成功后同步内存中的屏蔽列表，防止下次编辑时用旧列表覆盖。
    if (replaceExisting ||
        localCacheValues.containsKey(LocalCacheKey.blackMids)) {
      GlobalData().blackMids = Pref.blackMids;
    }
    if (replaceExisting ||
        localCacheValues.containsKey(LocalCacheKey.dynamicsBlockedMids)) {
      GlobalData().dynamicsBlockedMids = Pref.dynamicsBlockedMids;
    }
    if (replaceExisting ||
        localCacheValues.containsKey(LocalCacheKey.whitelistMids)) {
      GlobalData().whitelistMids = Pref.whitelistMids;
    }
    if (replaceExisting ||
        localCacheValues.containsKey(LocalCacheKey.recommendBlockedMids)) {
      GlobalData().recommendBlockedMids = Pref.recommendBlockedMids;
    }
    if (replaceExisting ||
        localCacheValues.containsKey(LocalCacheKey.remarkMids)) {
      GlobalData().remarkMids = Pref.remarkMids;
    }
    return payload.report;
  }

  /// Older backups only know the fullscreen layout or its action-row switch.
  /// During a merge, synchronize just those imported visibility choices so
  /// existing explicit toolbar overrides cannot silently mask the import.
  static void _syncImportedToolbarVisibility(
    Map<dynamic, dynamic> imported,
    Map<dynamic, dynamic> previous, {
    required bool replaceExisting,
  }) {
    if (replaceExisting ||
        imported.containsKey(SettingBoxKey.playerToolbar) ||
        !previous.containsKey(SettingBoxKey.playerToolbar)) {
      return;
    }
    final fallback = FullscreenLayout.defaults(
      isMobile: PlatformUtils.isMobile,
    );
    var toolbar = ToolbarPreferences.fromJson(
      previous[SettingBoxKey.playerToolbar],
      legacyFullscreen: FullscreenLayout.fromJson(
        previous[SettingBoxKey.fullscreenLayout],
        fallback: fallback,
      ),
    );
    final layout = imported[SettingBoxKey.fullscreenLayout];
    if (layout is Map && layout['version'] == 1 && layout['hidden'] is List) {
      toolbar = toolbar.withFullscreenLayout(
        FullscreenLayout.fromJson(layout, fallback: fallback),
      );
    } else if (imported[SettingBoxKey.showFSActionItem]
        case final bool visible) {
      for (final entry in toolbarLayoutControls.entries) {
        if (entry.value.region == PlayerLayoutRegion.actions) {
          toolbar = toolbar.set(
            ToolbarScene.videoFullscreen,
            entry.key,
            visible,
          );
        }
      }
    } else {
      return;
    }
    imported[SettingBoxKey.playerToolbar] = toolbar.toJson();
  }

  static Future<void> _replaceBox(Box box, Map<dynamic, dynamic> values) async {
    await box.clear();
    await box.putAll(values);
  }

  static Future<void> _normalizeAutoClearCachePeriod(Box settingBox) async {
    final stored = settingBox.get(SettingBoxKey.autoClearCachePeriod);
    final normalized = CacheAutoClearPeriod.normalize(stored);
    if (stored != normalized) {
      await settingBox.put(SettingBoxKey.autoClearCachePeriod, normalized);
    }
  }

  static void regAdapter() {
    Hive
      ..registerAdapter(OwnerAdapter())
      ..registerAdapter(UserInfoDataAdapter())
      ..registerAdapter(LevelInfoAdapter())
      ..registerAdapter(BiliCookieJarAdapter())
      ..registerAdapter(LoginAccountAdapter())
      ..registerAdapter(AccountTypeAdapter())
      ..registerAdapter(SetIntAdapter())
      ..registerAdapter(RuleFilterAdapter());
  }

  static dynamic _encodeLocalCacheValue(String key, dynamic value) {
    return switch (key) {
      'blackMids' ||
      'dynamicsBlockedMids' => value is Set ? value.toList() : value,
      'whitelistMids' ||
      'recommendBlockedMids' ||
      'replyBlockedMids' ||
      'remarkMids' =>
        value is Map ? value.map((k, v) => MapEntry(k.toString(), v)) : value,
      'danmakuFilterRules' =>
        value is RuleFilter
            ? {
                'dmFilterString': value.dmFilterString.toList(),
                'dmRegExp': value.dmRegExp.map((e) => e.pattern).toList(),
                'dmUid': value.dmUid.toList(),
              }
            : value,
      _ => value,
    };
  }

  static dynamic _decodeLocalCacheValue(String key, dynamic value) {
    return switch (key) {
      'blackMids' || 'dynamicsBlockedMids' =>
        value is List ? value.whereType<int>().toSet() : value,
      'whitelistMids' ||
      'recommendBlockedMids' ||
      'replyBlockedMids' ||
      'remarkMids' =>
        value is Map
            ? value.map(
                (k, v) => MapEntry(int.parse(k.toString()), v as String),
              )
            : value,
      'danmakuFilterRules' =>
        value is Map
            ? RuleFilter(
                (value['dmFilterString'] as List? ?? const [])
                    .whereType<String>()
                    .toList(),
                (value['dmRegExp'] as List? ?? const [])
                    .whereType<String>()
                    .map((e) => RegExp(e, caseSensitive: false))
                    .toList(),
                (value['dmUid'] as List? ?? const [])
                    .whereType<String>()
                    .toSet(),
              )
            : value,
      _ => value,
    };
  }

  static Future<List<void>> compact() {
    return Future.wait([
      userInfo.compact(),
      historyWord.compact(),
      localCache.compact(),
      setting.compact(),
      video.compact(),
      Accounts.account.compact(),
      ?Accounts.accountQuarantine?.compact(),
      _androidMmkvMigrationState.compact(),
      watchProgress.compact(),
      ?reply?.compact(),
    ]);
  }

  static Future<List<void>> close() async {
    await Future.wait([
      watchProgressStore.beginClose(),
      replyCacheStore.beginClose(),
    ]);
    return Future.wait([
      userInfo.close(),
      historyWord.close(),
      localCache.close(),
      setting.close(),
      video.close(),
      Accounts.account.close(),
      ?Accounts.accountQuarantine?.close(),
      _androidMmkvMigrationState.close(),
      watchProgress.close(),
      ?reply?.close(),
    ]);
  }

  static Future<List<void>> clear() async {
    await Future.wait([
      watchProgressStore.clear(),
      replyCacheStore.clear(),
    ]);
    return Future.wait([
      userInfo.clear(),
      historyWord.clear(),
      localCache.clear(),
      setting.clear(),
      video.clear(),
      Accounts.clear(),
    ]);
  }

  static int _intStrDescKeyComparator(dynamic k1, dynamic k2) {
    if (k1 is int) {
      if (k2 is int) {
        return k2.compareTo(k1);
      } else {
        return -1;
      }
    } else if (k2 is String) {
      final lenCompare = k2.length.compareTo((k1 as String).length);
      if (lenCompare == 0) {
        return k2.compareTo(k1);
      } else {
        return lenCompare;
      }
    } else {
      return 1;
    }
  }
}
