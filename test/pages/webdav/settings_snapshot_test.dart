import 'dart:typed_data';

import 'package:PiliMax/pages/webdav/settings_snapshot.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

DioException _status(int status) {
  final request = RequestOptions(path: '/settings.json');
  return DioException(
    requestOptions: request,
    response: Response(requestOptions: request, statusCode: status),
    type: DioExceptionType.badResponse,
  );
}

class _FakeDav extends Fake implements webdav.Client {
  final files = <String, List<int>>{
    'current': [1],
    'legacy': [0],
  };
  final reads = <String>[];
  int? readError;
  int? moveError;
  bool rejectTemp = false;
  bool corruptTemp = false;
  bool partialWrite = false;
  bool skipMove = false;

  @override
  Future<void> write(
    String path,
    Uint8List data, {
    void Function(int, int)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (path.endsWith('.tmp') && rejectTemp) throw _status(507);
    if (path == 'current' && partialWrite) {
      partialWrite = false;
      files[path] = [];
      throw _status(507);
    }
    files[path] = path.endsWith('.tmp') && corruptTemp ? [0] : data;
  }

  @override
  Future<List<int>> read(
    String path, {
    void Function(int, int)? onProgress,
    CancelToken? cancelToken,
  }) async {
    reads.add(path);
    if (readError != null) throw _status(readError!);
    return files[path] ?? (throw _status(404));
  }

  @override
  Future<void> rename(
    String from,
    String to,
    bool overwrite, [
    CancelToken? cancelToken,
  ]) async {
    if (moveError != null) throw _status(moveError!);
    if (!skipMove) files[to] = files.remove(from)!;
  }

  @override
  Future<void> remove(String path, [CancelToken? cancelToken]) async {
    files.remove(path);
  }
}

void main() {
  Future<void> save(_FakeDav client) => writeSettingsSnapshot(
    client,
    'current',
    Uint8List.fromList([2]),
  );

  test('校验后替换，写失败、校验失败和移动失败都保留上一代', () async {
    final ok = _FakeDav();
    await save(ok);
    expect(ok.files, {
      'current': [2],
      'legacy': [0],
    });
    for (final dav in [
      _FakeDav()..rejectTemp = true,
      _FakeDav()..corruptTemp = true,
      _FakeDav()..moveError = 403,
      _FakeDav()..skipMove = true,
    ]) {
      await expectLater(save(dav), throwsA(anything));
      expect(dav.files, {
        'current': [1],
        'legacy': [0],
      });
    }
  });

  test('明确不支持 MOVE 时保留上一代并在部分写入后回滚', () async {
    final dav = _FakeDav()
      ..moveError = 405
      ..partialWrite = true;
    await expectLater(save(dav), throwsA(isA<DioException>()));
    expect(dav.files['current'], [1]);
    expect(dav.files['current.previous'], [1]);
    await save(dav);
    expect(dav.files['current'], [2]);
    expect(dav.files['current.previous'], [1]);
    dav.files.remove('current');
    final snapshot = await readSettingsSnapshot(dav, 'current', 'legacy');
    expect(snapshot.bytes, [1]);
    expect(snapshot.source, '上一份备份');
  });

  test('只有主文件缺失时才尝试旧文件，鉴权和服务器失败不回退', () async {
    for (final status in [401, 403, 500, 504]) {
      final dav = _FakeDav()..readError = status;
      await expectLater(
        readSettingsSnapshot(dav, 'current', 'legacy'),
        throwsA(isA<DioException>()),
      );
      expect(dav.reads, ['current']);
    }
    final dav = _FakeDav();
    dav.files.remove('current');
    final snapshot = await readSettingsSnapshot(dav, 'current', 'legacy');
    expect(snapshot.bytes, [0]);
    expect(snapshot.source, '旧版文件');
  });
}
