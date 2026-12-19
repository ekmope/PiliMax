// Directory cleanup must not block the UI isolate.
// ignore_for_file: avoid_slow_async_io
import 'dart:io';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter/services.dart';

import 'package:PiliMax/pilimax/utils/app_temporary_files.dart';
import 'package:PiliMax/pilimax/utils/log_redactor.dart';
import 'package:PiliMax/utils/share_utils.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

abstract final class LogFileExport {
  static final _safeFilePrefix = RegExp(r'^[a-z0-9_]+$');

  static String buildExportText(String content) =>
      LogRedactor.redactText(content);

  static String buildFileName(String filePrefix, DateTime timestamp) {
    if (!_safeFilePrefix.hasMatch(filePrefix)) {
      throw ArgumentError.value(
        filePrefix,
        'filePrefix',
        'Only lowercase letters, digits, and underscores are allowed',
      );
    }

    String twoDigits(int value) => value.toString().padLeft(2, '0');
    String threeDigits(int value) => value.toString().padLeft(3, '0');

    return '${filePrefix}_'
        '${timestamp.year}'
        '${twoDigits(timestamp.month)}'
        '${twoDigits(timestamp.day)}_'
        '${twoDigits(timestamp.hour)}'
        '${twoDigits(timestamp.minute)}'
        '${twoDigits(timestamp.second)}_'
        '${threeDigits(timestamp.millisecond)}.log';
  }

  static Future<File> writeToDirectory({
    required String content,
    required String filePrefix,
    required Directory directory,
    DateTime? timestamp,
  }) async {
    final file = File(
      p.join(
        directory.path,
        buildFileName(filePrefix, timestamp ?? DateTime.now()),
      ),
    );
    await file.writeAsString(buildExportText(content), flush: true);
    return file;
  }

  static Future<void> copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: buildExportText(text)));
      SmartDialog.showToast('已复制');
    } catch (_) {
      SmartDialog.showToast('复制失败');
    }
  }

  static Future<bool> share({
    required String content,
    required String filePrefix,
    required String subject,
  }) async {
    if (content.trim().isEmpty) return false;

    final root = await AppTemporaryFiles.ensure(AppTemporaryOwner.logExport);
    await for (final item in root.list(followLinks: false)) {
      if (item is! Directory || !p.basename(item.path).startsWith('report_')) {
        continue;
      }
      try {
        if (DateTime.now().difference((await item.stat()).modified).inHours >=
            24) {
          await item.delete(recursive: true);
        }
      } on FileSystemException {
        continue;
      }
    }
    final directory = await root.createTemp('report_');
    final file = await writeToDirectory(
      content: content,
      filePrefix: filePrefix,
      directory: directory,
    );
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/plain')],
        subject: subject,
        sharePositionOrigin: await ShareUtils.sharePositionOrigin,
      ),
    );
    if (result.status == ShareResultStatus.dismissed) {
      SmartDialog.showToast('已取消分享');
    }
    if (result.status == ShareResultStatus.unavailable) {
      SmartDialog.showToast('系统未返回分享结果');
    }
    return true;
  }
}
