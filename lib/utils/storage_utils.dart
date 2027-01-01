import 'dart:io' show Platform, Process, ProcessException, ProcessStartMode;
import 'dart:typed_data' show Uint8List;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

abstract final class StorageUtils {
  static Future<void> openDownloadDirectory(String directory) async {
    try {
      if (Platform.isLinux) {
        await Process.start('xdg-open', [
          directory,
        ], mode: ProcessStartMode.detached);
      } else if (Platform.isWindows || Platform.isMacOS) {
        await Process.run(Platform.isWindows ? 'explorer' : 'open', [
          directory,
        ]);
      }
    } on ProcessException {
      SmartDialog.showToast('无法打开缓存目录，请检查文件管理器');
    }
  }

  static Future<void> saveBytes2File({
    required String name,
    required Uint8List bytes,
  }) async {
    try {
      final path = await FilePicker.saveFile(
        fileName: name,
        bytes: bytes,
      );
      if (path == null) {
        SmartDialog.showToast("取消保存");
        return;
      }
      SmartDialog.showToast("已保存");
    } catch (e) {
      SmartDialog.showToast("保存失败: $e");
    }
  }
}
