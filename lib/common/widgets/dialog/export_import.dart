import 'dart:async' show FutureOr;
import 'dart:convert' show utf8, jsonDecode;
import 'dart:io';
import 'dart:typed_data' show Uint8List;

import 'package:PiliMax/common/style.dart';
import 'package:PiliMax/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliMax/utils/config_archive.dart';
import 'package:PiliMax/utils/date_utils.dart';
import 'package:PiliMax/pilimax/services/settings_transfer_service.dart';
import 'package:PiliMax/utils/extension/theme_ext.dart';
import 'package:PiliMax/utils/storage_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/base16/github.dart';
import 'package:re_highlight/styles/github-dark.dart';

Future<String> _applyImport<T>(
  FutureOr<void> Function(T) onImport,
  T json,
) async {
  if (onImport is Future<SettingsImportReport> Function(T)) {
    return (await onImport(json)).message();
  }
  await onImport(json);
  return '导入成功';
}

Future<bool> _confirmPrivateExport(BuildContext context, String detail) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认导出私人数据？'),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('继续导出'),
          ),
        ],
      ),
    ) ??
    false;

void exportToClipBoard({
  required ValueGetter<String> onExport,
}) {
  Utils.copyText(onExport());
}

void exportToLocalFile({
  required ValueGetter<String> onExport,
  required ValueGetter<String> localFileName,
}) {
  final res = utf8.encode(onExport());
  StorageUtils.saveBytes2File(
    name:
        'pilimax_${localFileName()}_'
        '${DateFormat('yyyyMMddHHmmss').format(DateTime.now())}.json',
    bytes: res,
  );
}

Future<void> importFromClipBoard<T>(
  BuildContext context, {
  required String title,
  required ValueGetter<String> onExport,
  required FutureOr<void> Function(T json) onImport,
  bool showConfirmDialog = true,
}) async {
  final data = await Clipboard.getData('text/plain');
  if (data?.text case final text? when (text.isNotEmpty)) {
    if (!context.mounted) return;
    final T json;
    final String formatText;
    try {
      json = jsonDecode(text);
      formatText = Utils.jsonEncoder.convert(json);
    } catch (e) {
      SmartDialog.showToast('解析json失败：$e');
      return;
    }
    bool? executeImport;
    if (showConfirmDialog) {
      final highlight = Highlight()..registerLanguage('json', langJson);
      final result = highlight.highlight(
        code: formatText,
        language: 'json',
      );
      late TextSpanRenderer renderer;
      bool? isDarkMode;
      executeImport = await showDialog<bool>(
        context: context,
        builder: (context) {
          final colorScheme = ColorScheme.of(context);
          final isDark = colorScheme.isDark;
          if (isDark != isDarkMode) {
            isDarkMode = isDark;
            renderer = TextSpanRenderer(
              null,
              isDark ? githubDarkTheme : githubTheme,
            );
            result.render(renderer);
          }
          return AlertDialog(
            title: Text('是否导入如下$title？'),
            content: SingleChildScrollView(
              child: Text.rich(renderer.span!),
            ),
            actions: [
              TextButton(
                onPressed: Get.back,
                child: Text('取消', style: TextStyle(color: colorScheme.outline)),
              ),
              TextButton(
                onPressed: () => Get.back(result: true),
                child: const Text('确定'),
              ),
            ],
          );
        },
      );
    } else {
      executeImport = true;
    }
    if (executeImport ?? false) {
      try {
        SmartDialog.showToast(await _applyImport<T>(onImport, json));
      } catch (e) {
        SmartDialog.showToast('导入失败：$e');
      }
    }
  } else {
    SmartDialog.showToast('剪贴板无数据');
    return;
  }
}

Future<void> importFromLocalFile<T>({
  required FutureOr<void> Function(T json) onImport,
}) async {
  final result = await FilePicker.pickFile(
    type: .custom,
    allowedExtensions: const ['json', 'txt'],
  );
  if (result != null) {
    final data = await result.xFile.readAsString();
    final T json;
    try {
      json = jsonDecode(data);
    } catch (e) {
      SmartDialog.showToast('解析json失败：$e');
      return;
    }
    try {
      SmartDialog.showToast(await _applyImport<T>(onImport, json));
    } catch (e) {
      SmartDialog.showToast('导入失败：$e');
    }
  }
}

void importFromInput<T>(
  BuildContext context, {
  required String title,
  required FutureOr<void> Function(T json) onImport,
}) {
  final key = GlobalKey<FormFieldState<String>>();
  late T json;
  String? forceErrorText;

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('输入$title'),
      constraints: Style.dialogFixedConstraints,
      content: TextFormField(
        key: key,
        minLines: 4,
        maxLines: 12,
        autofocus: true,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          errorMaxLines: 3,
        ),
        validator: (value) {
          if (forceErrorText != null) return forceErrorText;
          try {
            json = jsonDecode(value!) as T;
            return null;
          } catch (e) {
            return '解析json失败：$e';
          }
        },
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            '取消',
            style: TextStyle(
              color: ColorScheme.of(context).outline,
            ),
          ),
        ),
        TextButton(
          onPressed: () async {
            if (key.currentState?.validate() == true) {
              try {
                final message = await _applyImport<T>(onImport, json);
                if (context.mounted) Navigator.pop(context);
                SmartDialog.showToast(message);
                return;
              } catch (e) {
                forceErrorText = '导入失败：$e';
              }
              key.currentState?.validate();
              forceErrorText = null;
            }
          },
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

Future<void> _exportAllDataToArchive(
  BuildContext context, {
  required bool includeAccount,
}) async {
  if (!context.mounted ||
      !await _confirmPrivateExport(
        context,
        includeAccount
            ? '压缩包未加密，含可恢复登录状态的账号信息、历史评论和搜索记录。获得文件的人可能登录你的账号。请仅保存在可信位置。'
            : '压缩包不含登录信息，但含历史评论、搜索记录和黑名单。文件未加密，请妥善保管。',
      )) {
    return;
  }

  final name =
      'pilimax_data_${DateFormatUtils.only0_9.format(DateTime.now())}.zip';
  Directory? scratch;
  try {
    // 文件选择器会立即写入传入的数据。先在私有临时目录生成并关闭完整归档。
    scratch = await Directory.systemTemp.createTemp('pilimax-export-');
    final file = File.fromUri(scratch.uri.resolve(name));
    final out = OutputFileStream(file.path);
    try {
      ConfigArchive.export(out, includeAccount: includeAccount);
    } finally {
      await out.close();
    }
    final path = FilePicker.supportsSaveFileFromStream
        ? await FilePicker.saveFileFromStream(
            fileName: name,
            mimeType: 'application/zip',
            data: file.openRead().map(
              (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
            ),
          )
        : await FilePicker.saveFile(
            fileName: name,
            mimeType: 'application/zip',
            bytes: await file.readAsBytes(),
          );
    SmartDialog.showToast(path == null ? '取消保存' : '导出成功');
  } catch (error) {
    SmartDialog.showToast(
      error is UnsupportedError
          ? '导出失败，数据包过大或设备不支持'
          : '导出失败（${error.runtimeType}）',
    );
  } finally {
    if (scratch != null) {
      try {
        await scratch.delete(recursive: true);
      } on FileSystemException {
        SmartDialog.showToast('导出临时文件未能清除，请清理应用缓存');
      }
    }
  }
}

Future<void> _importAllDataFromArchive(BuildContext context) async {
  final result = await FilePicker.pickFile(
    type: .custom,
    allowedExtensions: const ['zip'],
  );
  if (result == null) return;

  final Uint8List bytes;
  try {
    if ((await result.length() ?? 0) > ConfigArchive.maxTotalBytes) {
      SmartDialog.showToast('数据包过大，不能超过 64 MiB');
      return;
    }
    bytes = await result.readAsBytes();
  } catch (e) {
    SmartDialog.showToast('导入失败：$e');
    return;
  }

  if (!context.mounted) return;

  final actions = [
    TextButton(
      onPressed: Get.back,
      child: Text(
        '取消',
        style: TextStyle(color: ColorScheme.of(context).outline),
      ),
    ),
    TextButton(
      onPressed: () => Get.back(result: true),
      child: const Text('继续'),
    ),
  ];

  final res = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('导入所有数据？'),
      content: const Text(
        '设置、账号和历史评论按项合并，同名项可能被替换。黑名单和搜索记录会按文件内容替换，字体单独恢复。某项失败不会撤销已完成的部分。请仅导入可信备份。',
      ),
      actions: actions,
    ),
  );

  if (res != true) return;

  try {
    final res = await ConfigArchive.import(
      bytes,
      onWarning: (warning) async {
        if (!context.mounted) return false;
        return await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('注意'),
                content: Text(warning),
                actions: actions,
              ),
            ) ??
            false;
      },
    );
    if (res != null) {
      if (res.isEmpty) {
        SmartDialog.showToast('导入成功');
      } else if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('导入结果'),
            content: SingleChildScrollView(child: Text(res.trim())),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('知道了'),
              ),
            ],
          ),
        );
      }
    }
  } catch (e) {
    SmartDialog.showToast('导入失败：$e');
  }
}

Future<void> showDataImportExportDialog(BuildContext context) {
  final pageContext = context;
  return showDialog(
    context: context,
    builder: (context) {
      const style = TextStyle(fontSize: 15);
      return SimpleDialog(
        clipBehavior: .hardEdge,
        title: const Text('导入/导出所有数据'),
        children: [
          for (final includeAccount in [false, true])
            DialogOption(
              child: Text(
                includeAccount ? '导出压缩包（含登录信息）' : '导出压缩包（不含登录信息）',
                style: style,
              ),
              onPressed: () {
                Get.back();
                _exportAllDataToArchive(
                  pageContext,
                  includeAccount: includeAccount,
                );
              },
            ),
          DialogOption(
            child: const Text('从压缩包导入', style: style),
            onPressed: () {
              Get.back();
              _importAllDataFromArchive(pageContext);
            },
          ),
        ],
      );
    },
  );
}

Future<void> showImportExportDialog<T>(
  BuildContext pageContext, {
  required String title,
  required ValueGetter<String> onExport,
  required FutureOr<void> Function(T json) onImport,
  required ValueGetter<String> localFileName,
  bool containsLogin = false,
}) => showDialog(
  context: pageContext,
  builder: (context) {
    const style = TextStyle(fontSize: 15);
    return SimpleDialog(
      clipBehavior: .hardEdge,
      title: Text('导入/导出$title'),
      children: [
        DialogOption(
          child: const Text('导出至剪贴板', style: style),
          onPressed: () async {
            if (containsLogin &&
                !await _confirmPrivateExport(
                  context,
                  '剪贴板中的内容可恢复你的登录状态，其他应用或同步设备可能读取。请勿分享，并在使用后清空。',
                )) {
              return;
            }
            if (!context.mounted) return;
            Navigator.pop(context);
            exportToClipBoard(onExport: onExport);
          },
        ),
        DialogOption(
          child: const Text('导出文件至本地', style: style),
          onPressed: () async {
            if (containsLogin &&
                !await _confirmPrivateExport(
                  context,
                  '导出的文件未加密，可恢复你的登录状态。请勿分享或保存到公共目录。',
                )) {
              return;
            }
            if (!context.mounted) return;
            Navigator.pop(context);
            exportToLocalFile(onExport: onExport, localFileName: localFileName);
          },
        ),
        Divider(
          height: 1,
          color: ColorScheme.of(context).outline.withValues(alpha: 0.1),
        ),
        DialogOption(
          child: const Text('输入', style: style),
          onPressed: () {
            Get.back();
            importFromInput<T>(pageContext, title: title, onImport: onImport);
          },
        ),
        DialogOption(
          child: const Text('从剪贴板导入', style: style),
          onPressed: () {
            Get.back();
            importFromClipBoard<T>(
              pageContext,
              title: title,
              onExport: onExport,
              onImport: onImport,
            );
          },
        ),
        DialogOption(
          child: const Text('从本地文件导入', style: style),
          onPressed: () {
            Get.back();
            importFromLocalFile<T>(onImport: onImport);
          },
        ),
      ],
    );
  },
);
