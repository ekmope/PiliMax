import 'dart:io' show Platform;

import 'package:PiliMax/build_config.dart';
import 'package:PiliMax/pilimax/services/release_assets.dart';
import 'package:PiliMax/http/api.dart';
import 'package:PiliMax/http/browser_ua.dart';
import 'package:PiliMax/pilimax/forks/http/init.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/pilimax/utils/log_redactor.dart';
import 'package:PiliMax/utils/page_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

abstract final class Update {
  // 检查更新
  static Future<void> checkUpdate([bool isAuto = true]) async {
    if (kDebugMode) return;
    SmartDialog.dismiss();
    try {
      final res = await Request().get(
        Api.latestApp,
        options: Options(
          headers: {'user-agent': BrowserUa.mob},
          extra: {'account': const NoAccount()},
        ),
      );
      final releases = res.data;
      if (releases is! List || releases.isEmpty) {
        if (!isAuto) SmartDialog.showToast('GitHub 未返回版本信息，请稍后重试');
        return;
      }
      final includePreRelease = Pref.preReleaseUpdate;
      final data = releases
          .whereType<Map>()
          .where(
            (entry) =>
                entry['draft'] != true &&
                (includePreRelease || entry['prerelease'] != true) &&
                entry['tag_name'] is String &&
                (entry['tag_name'] as String).trim().isNotEmpty,
          )
          .firstOrNull;
      if (data == null) {
        if (!isAuto) SmartDialog.showToast('没有可用的发布版本');
        return;
      }
      final release = ReleaseAssets(data['tag_name'], data['assets']);
      if (isAuto && Pref.skipVersion == release.tag) return;
      final downloads = <String, ReleaseAsset>{};
      if (Platform.isAndroid) {
        var abis = const <String>[];
        try {
          abis = (await DeviceInfoPlugin().androidInfo).supportedAbis;
        } catch (_) {
          // A universal APK or the selected release page is still available.
        }
        if (release.android(abis) case final apk?) {
          downloads['下载 APK (${apk.name})'] = apk;
        }
      } else {
        final extensions = switch (Platform.operatingSystem) {
          'windows' => const ['zip', 'exe'],
          'linux' => const ['rpm', 'deb', 'tar.gz', 'AppImage'],
          'macos' => const ['dmg'],
          _ => const <String>[],
        };
        for (final ext in extensions) {
          if (release.desktop(Platform.operatingSystem, ext)
              case final asset?) {
            downloads[ext] = asset;
          }
        }
      }

      final code = ReleaseAssets.commonVersionCode(downloads.values);
      final sameBuild = code == BuildConfig.versionCode;
      if (sameBuild && isAuto) return;
      if (code == null || sameBuild) downloads.clear();
      final published = DateTime.tryParse(
        '${data['published_at'] ?? data['created_at']}',
      );
      if (code != null
          ? code < BuildConfig.versionCode
          : published == null ||
                published.millisecondsSinceEpoch ~/ 1000 <=
                    BuildConfig.buildTime) {
        if (!isAuto) SmartDialog.showToast('没有发现更新的可用构建');
        return;
      }
      SmartDialog.show(
        animationType: SmartAnimationType.centerFade_otherSlide,
        builder: (context) {
          final colorScheme = ColorScheme.of(context);
          Widget downloadBtn(String text, String url) => TextButton(
            onPressed: () async {
              SmartDialog.dismiss();
              await PageUtils.launchURL(url);
            },
            child: Text(text),
          );
          return AlertDialog(
            title: Text(
              sameBuild
                  ? '构建号相同，请核对分支和版本'
                  : code == null
                  ? '有新的发布记录'
                  : '发现新版本',
            ),
            content: SizedBox(
              height: 280,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${data['tag_name']}',
                      style: const TextStyle(fontSize: 20),
                    ),
                    const SizedBox(height: 8),
                    Text('${data['body'] ?? ''}'),
                    TextButton(
                      onPressed: () => PageUtils.launchURL(
                        release.commitsUrl,
                      ),
                      child: Text(
                        '查看此版本的提交记录',
                        style: TextStyle(color: colorScheme.primary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              if (isAuto)
                TextButton(
                  onPressed: () {
                    SmartDialog.dismiss();
                    GStorage.setting.put(
                      SettingBoxKey.skipVersion,
                      data['tag_name'],
                    );
                  },
                  child: Text(
                    '不再提醒',
                    style: TextStyle(color: colorScheme.outline),
                  ),
                ),
              TextButton(
                onPressed: SmartDialog.dismiss,
                child: Text(
                  '取消',
                  style: TextStyle(color: colorScheme.outline),
                ),
              ),
              for (final entry in downloads.entries)
                downloadBtn(entry.key, entry.value.url),
              downloadBtn('GitHub 发布页', release.releaseUrl),
            ],
          );
        },
      );
    } catch (e) {
      if (!isAuto) SmartDialog.showToast('检查更新失败，请检查网络后重试');
      if (kDebugMode) {
        debugPrint(LogRedactor.redactText('failed to check update: $e'));
      }
    }
  }
}
