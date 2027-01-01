import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliMax/build_config.dart';
import 'package:PiliMax/common/constants.dart';
import 'package:PiliMax/pages/search/controller.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/utils/device_utils.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:PiliMax/utils/parse_int.dart';
import 'package:PiliMax/utils/reply_cache_codec.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/utils/app_font.dart';
import 'package:PiliMax/pilimax/utils/custom_font_manager.dart'
    show CustomFontBytesSource;
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:archive/archive.dart';
import 'package:get/get.dart';

abstract final class ConfigArchive {
  static const String metaFileName = 'meta.json';
  static const String settingFileName = 'setting.json';
  static const String accountFileName = 'account.json';
  static const String blacklistFileName = 'blacklist.json';
  static const String replyFileName = 'reply.json';
  static const String searchFileName = 'search.json';
  static const String _fontManifestFileName = 'fonts.json';
  static const String _legacyFontFileName = 'customFont.otf';

  static const String _type = 'data_archive';

  /// 归档格式版本
  static const int _majorVersion = 0x0001;
  static const int _minorVersion = 0x0000;

  /// 搜索历史的存储 key
  static const String _searchCacheKey = 'cacheList';

  /// 解压后总大小上限
  static const int maxTotalBytes = 64 * 1024 * 1024;

  static void export(OutputStream stream, {bool includeAccount = false}) {
    final zip = ZipEncoder()..startEncode(stream);
    var totalBytes = 0;
    final files = <String>[];
    void add(ArchiveFile file) {
      try {
        totalBytes = _addBytes(totalBytes, file.size);
        zip.add(file);
        files.add(file.name);
      } finally {
        file.closeSync();
      }
    }

    add(
      ArchiveFile.string(
        settingFileName,
        GStorage.exportAllSettings(includeBlacklist: false),
      ),
    );
    if (includeAccount) {
      add(ArchiveFile.string(accountFileName, _exportAccount()));
    }
    add(ArchiveFile.string(blacklistFileName, _exportBlacklist()));
    final reply = _exportReply();
    if (reply != null) add(ArchiveFile.string(replyFileName, reply));
    _addSelectedFont(add);
    add(ArchiveFile.string(searchFileName, _exportSearch()));
    add(ArchiveFile.string(metaFileName, _buildMeta(files)));
    zip.endEncode();
    if (stream.length > maxTotalBytes) throw UnsupportedError('数据包过大');
  }

  static Future<String?> import(
    Uint8List bytes, {
    required Future<bool> Function(String warning) onWarning,
  }) async {
    if (bytes.length > maxTotalBytes) {
      throw UnsupportedError('数据包过大');
    }

    final archive = ZipDecoder().decodeBytes(bytes);
    try {
      return await _importParts(archive, onWarning);
    } finally {
      archive.clearSync();
    }
  }

  static Future<String?> _importParts(
    Archive archive,
    Future<bool> Function(String warning) onWarning,
  ) async {
    // 先检查整包声明的解压大小，避免应用若干分区后才发现数据包过大。
    var declaredSize = 0;
    for (final file in archive) {
      declaredSize = _addBytes(declaredSize, file.size);
    }

    // 校验 meta
    final metaFile = archive.find(metaFileName);
    if (metaFile == null) {
      throw UnsupportedError('不是有效的数据包（缺少 $metaFileName）');
    }
    final dynamic meta;
    try {
      meta = jsonDecode(utf8.decode(metaFile.content));
    } finally {
      metaFile.closeSync();
    }
    if (meta is! Map || meta['type'] != _type) {
      throw UnsupportedError('不是有效的数据包');
    }

    // 校验 formatVersion
    final format = _parseFormat(meta['formatVersion']);
    if (format == null) {
      throw UnsupportedError('不是有效的数据包（缺少合法的 formatVersion）');
    }
    if (format.major > _majorVersion) {
      throw UnsupportedError('数据包格式过新（${format.toVersionString()}），请升级应用后再导入');
    }

    final warning = _warningOf(meta);
    if (warning != null && !await onWarning(warning)) {
      return null;
    }

    final sb = StringBuffer();

    Future<void> apply<T>(
      String name,
      FutureOr<void> Function(T) action,
    ) async {
      if (archive.find(name) case final file?) {
        try {
          await action(jsonDecode(utf8.decode(file.content)) as T);
        } catch (e) {
          sb.writeln('$name 导入失败（${e.runtimeType}）');
        } finally {
          file.closeSync();
        }
      }
    }

    String? legacyFamily;
    await apply<Map<String, dynamic>>(settingFileName, (data) async {
      final settings = data['setting'] ?? data['settings'];
      if (settings is Map && settings[SettingBoxKey.appFont] is String) {
        legacyFamily = settings[SettingBoxKey.appFont] as String;
      }
      // 旧压缩包可能还有重复的缓存副本。显式黑名单文件是唯一来源，
      // 即使该文件损坏，也不能先用缓存副本覆盖本机名单。
      if (archive.find(blacklistFileName) != null) {
        final cache = data['localCache'] ?? data['local_cache'];
        if (cache is Map) cache.remove(LocalCacheKey.blackMids);
      }
      final report = await GStorage.importAllJsonSettings(data);
      if (report.summary.isNotEmpty) sb.writeln(report.summary);
    });
    await apply(accountFileName, Accounts.importJsonAccount);
    await apply(blacklistFileName, _importBlacklist);
    await apply(replyFileName, _importReply);
    await apply(searchFileName, _importSearch);

    await _importFont(archive, legacyFamily, sb);

    return sb.toString();
  }

  /// 生成合并警告
  static String? _warningOf(Map meta) {
    final warnings = StringBuffer();

    final format = _parseFormat(meta['formatVersion']);
    if (format != null &&
        format.major == _majorVersion &&
        format.minor > _minorVersion) {
      warnings.writeln('此数据包使用更新的归档格式（${format.toVersionString()}），部分数据可能无法识别');
    }

    final sourceApp = meta['appName'];
    if (sourceApp != Constants.appName) {
      warnings.writeln('此数据包来自「$sourceApp」，与当前应用不同，可能不完全兼容');
    }

    final packageCode = safeToInt(meta['versionCode']);
    if (packageCode != null && packageCode > BuildConfig.versionCode) {
      final versionName = meta['versionName'];
      warnings.writeln(
        '此数据包来自更新版本（v$versionName，构建号 $packageCode），'
        '当前应用较旧（v${BuildConfig.versionName}，构建号 ${BuildConfig.versionCode}），'
        '部分数据可能无法正确还原',
      );
    }
    return warnings.isEmpty ? null : warnings.toString();
  }

  /// 解析 [主, 次] 格式版本
  static VersionCode? _parseFormat(Object? value) {
    if (value is int && value > 0) {
      return VersionCode(value);
    }
    return null;
  }

  static String _exportAccount() => jsonEncode(Accounts.account.toMap());

  static String _exportBlacklist() => jsonEncode(Pref.blackMids.toList());

  static String? _exportReply() {
    final store = GStorage.replyCacheStore;
    if (!store.isEnabled) return null;
    // 每条记录独立解码，不同时保留整份 protobuf 对象和 JSON 列表。
    final out = StringBuffer('[');
    for (final bytes in store.values) {
      if (out.length > 1) out.write(',');
      out.write(
        jsonEncode(ReplyCacheCodec.toJson(ReplyCacheCodec.fromBuffer(bytes))),
      );
      if (out.length > maxTotalBytes) throw UnsupportedError('历史评论过大');
    }
    return (out..write(']')).toString();
  }

  static void _addSelectedFont(void Function(ArchiveFile) add) {
    final selection = AppFont.currentSelection;
    final family = selection.fontFamily;
    final file = _selectedFontFile();
    if (family == null || file == null) return;

    add(ArchiveFile.stream(_legacyFontFileName, InputFileStream(file.path)));
    add(
      ArchiveFile.string(
        _fontManifestFileName,
        jsonEncode({
          'version': 1,
          'sourceFamily': family,
          'displayName': selection.displayName,
          'file': _legacyFontFileName,
        }),
      ),
    );
  }

  static File? _selectedFontFile() {
    final selection = AppFont.currentSelection;
    final fontPath = selection.fontPath;
    if (!selection.isComplete || fontPath == null) return null;
    final file = File(fontPath);
    return file.existsSync() ? file : null;
  }

  static Future<void> _importFont(
    Archive archive,
    String? legacyFamily,
    StringBuffer errors,
  ) async {
    final manifestFile = archive.find(_fontManifestFileName);
    if (manifestFile != null) {
      try {
        final manifest = jsonDecode(utf8.decode(manifestFile.content));
        if (manifest is! Map ||
            manifest['version'] != 1 ||
            manifest['file'] != _legacyFontFileName) {
          throw const FormatException('字体清单格式不正确');
        }

        final fontFile = archive.find(_legacyFontFileName);
        if (fontFile == null) {
          throw const FormatException('字体文件缺失');
        }
        try {
          final imported = await pilimaxFontLibrary.importFont(
            CustomFontBytesSource(
              sourceName: _legacyFontFileName,
              preferredDisplayName: manifest['displayName'] is String
                  ? manifest['displayName'] as String
                  : null,
              bytes: Uint8List.fromList(fontFile.content),
            ),
          );
          await AppFont.select(imported.fontFamily);
        } finally {
          fontFile.closeSync();
        }
      } catch (error) {
        errors.writeln('$_fontManifestFileName：$error');
      } finally {
        manifestFile.closeSync();
      }
      return;
    }

    // Archives produced by earlier PiliPlus releases contain only
    // customFont.otf and identify the selected family in setting.json.
    final legacyFile = archive.find(_legacyFontFileName);
    if (legacyFile == null) return;
    try {
      if (legacyFamily == null || !legacyFamily.contains('/')) {
        errors.writeln('$_legacyFontFileName：无法获取字体名');
        return;
      }
      final imported = await pilimaxFontLibrary.importFont(
        CustomFontBytesSource(
          sourceName: _legacyFontFileName,
          bytes: Uint8List.fromList(legacyFile.content),
        ),
      );
      await AppFont.select(imported.fontFamily);
    } catch (error) {
      errors.writeln('$_legacyFontFileName：$error');
    } finally {
      legacyFile.closeSync();
    }
  }

  static int _addBytes(int totalBytes, int fileSize) {
    final nextTotal = totalBytes + fileSize;
    if (fileSize < 0 || nextTotal > maxTotalBytes) {
      throw UnsupportedError('数据包过大');
    }
    return nextTotal;
  }

  static String _exportSearch() {
    final list = GStorage.historyWord.get(_searchCacheKey);
    return jsonEncode(list ?? const <String>[]);
  }

  static String _buildMeta(List<String> files) => jsonEncode({
    'type': _type,
    'formatVersion': const VersionCode.fromMajorMinor(
      _majorVersion,
      _minorVersion,
    ),
    'appName': Constants.appName,
    'versionCode': BuildConfig.versionCode,
    'versionName': BuildConfig.versionName,
    'commitHash': BuildConfig.commitHash,
    'buildTime': BuildConfig.buildTime,
    'platform': DeviceUtils.platformName,
    'exportTime': DateTime.now().toIso8601String(),
    'files': files,
  });

  static Future<void> _importBlacklist(List<dynamic> list) async {
    final incoming = Set<int>.from(list);
    await GStorage.localCache.put(LocalCacheKey.blackMids, incoming);
    GlobalData().blackMids = incoming;
  }

  static Future<void> _importReply(List<dynamic> list) async {
    final entries = <String, Uint8List>{};
    for (final item in list) {
      if (item is! Map || item['id'] == null) continue;
      final json = <String, dynamic>{
        for (final entry in item.entries)
          if (entry.key is String) entry.key as String: entry.value,
      };
      entries[item['id'].toString()] = ReplyCacheCodec.fromJson(json)
          .writeToBuffer();
    }
    await GStorage.replyCacheStore.putAll(entries);
  }

  static Future<void> _importSearch(List<dynamic> list) async {
    final history = List<String>.from(list);
    await GStorage.historyWord.put(_searchCacheKey, history);
    // 同步刷新内存单例，避免被旧列表覆盖
    if (Get.isRegistered<BaseSearchController>()) {
      Get.find<BaseSearchController>().historyList.assignAll(history);
    }
  }
}

extension type VersionCode(int _version) {
  int get major => _version >>> 16;
  int get minor => _version & 0xFFFF;

  const VersionCode.fromMajorMinor(int major, int minor)
    : _version = (major << 16) | minor;

  String toVersionString() => '$major.$minor';
}
