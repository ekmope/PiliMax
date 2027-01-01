import 'dart:math';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

/// 只对明确的 404 使用历史文件。权限、网络和服务器错误必须传回调用方。
Future<List<int>?> _readIfPresent(webdav.Client client, String path) async {
  try {
    return await client.read(path);
  } on DioException catch (error) {
    if (error.response?.statusCode != 404) rethrow;
    return null;
  }
}

Future<({List<int> bytes, String? source})> readSettingsSnapshot(
  webdav.Client client,
  String path,
  String legacyPath,
) async {
  final current = await _readIfPresent(client, path);
  if (current != null) return (bytes: current, source: null);
  final previous = await _readIfPresent(client, '$path.previous');
  if (previous != null) return (bytes: previous, source: '上一份备份');
  return (bytes: await client.read(legacyPath), source: '旧版文件');
}

Future<void> writeSettingsSnapshot(
  webdav.Client client,
  String path,
  Uint8List bytes,
) async {
  Future<void> verify(String destination, Uint8List data) async {
    if (!const ListEquality<int>().equals(
      await client.read(destination),
      data,
    )) {
      throw const FormatException('备份内容校验失败');
    }
  }

  Future<void> upload(String destination, Uint8List data) async {
    await client.write(destination, data);
    await verify(destination, data);
  }

  final nonce = Random.secure().nextInt(1 << 32);
  final temp = '$path.${DateTime.now().microsecondsSinceEpoch}.$nonce.tmp';
  var moved = false;
  try {
    await upload(temp, bytes);
    try {
      await client.rename(temp, path, true);
    } on DioException catch (error) {
      // 只在服务端明确不支持 MOVE 时回退。先留存并校验上一代，再覆盖。
      if (!const {405, 501}.contains(error.response?.statusCode)) rethrow;
      final previous = await _readIfPresent(client, path);
      if (previous != null) {
        await upload('$path.previous', Uint8List.fromList(previous));
      }
      try {
        await upload(path, bytes);
      } catch (_) {
        // 某些服务会在 PUT 失败时留下半份数据，尽量还原；失败仍保留 .previous。
        if (previous != null) {
          try {
            await upload(path, Uint8List.fromList(previous));
          } catch (_) {
            throw const FormatException('备份未完成，上一代保存在 .previous 文件');
          }
        }
        rethrow;
      }
      return;
    }
    // 部分服务对 MOVE 返回多状态结果，客户端将其视为成功。核对正式文件。
    await verify(path, bytes);
    moved = true;
  } finally {
    if (!moved) {
      try {
        await client.remove(temp);
      } catch (_) {
        // 清理临时文件失败不应掩盖原始错误。
      }
    }
  }
}
