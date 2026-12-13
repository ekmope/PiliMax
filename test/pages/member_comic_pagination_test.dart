import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliMax/http/api.dart';
import 'package:PiliMax/pages/member_comic/controller.dart';
import 'package:PiliMax/pilimax/forks/http/init.dart' as http;
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory directory;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp(
      'pilimax-member-comic-pagination-',
    );
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.localCache = await Hive.openBox<dynamic>('localCache');
    GStorage.video = await Hive.openBox<dynamic>('video');
  });

  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('comic controller sends its current page to space archive', () async {
    final controller = MemberComicController(123)..page = 3;
    final adapter = _CaptureAdapter();
    http.Request();
    final originalAdapter = http.Request.dio.httpClientAdapter;
    http.Request.dio.httpClientAdapter = adapter;
    addTearDown(() => http.Request.dio.httpClientAdapter = originalAdapter);

    await controller.customGetData();

    expect(adapter.options?.queryParameters['pn'], 3);
    expect(adapter.options?.queryParameters['vmid'], 123);
    expect(adapter.options?.path, Api.spaceComic);
  });
}

class _CaptureAdapter implements HttpClientAdapter {
  RequestOptions? options;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    this.options = options;
    return ResponseBody.fromString(
      jsonEncode({'code': 0, 'data': {}}),
      HttpStatus.ok,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
