import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/sponsor_block.dart';
import 'package:PiliMax/pilimax/forks/http/init.dart' as http;
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _DeferredAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final responses = <Completer<ResponseBody>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    final response = Completer<ResponseBody>();
    responses.add(response);
    return response.future;
  }

  Future<void> waitFor(int count) async {
    for (var i = 0; i < 100 && requests.length < count; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(requests, hasLength(count));
  }

  void finish(int index, {int status = 200}) {
    responses[index].complete(
      ResponseBody.fromString(
        '[]',
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory directory;
  late _DeferredAdapter adapter;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('pilimax-sb-cache-');
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.localCache = await Hive.openBox<dynamic>('localCache');
    GStorage.video = await Hive.openBox<dynamic>('video');
    http.Request();
  });
  setUp(() async {
    SponsorBlock.invalidateSegments();
    await GStorage.setting.put(
      SettingBoxKey.blockServer,
      'https://a.example.invalid',
    );
    final original = http.Request.dio.httpClientAdapter;
    adapter = _DeferredAdapter();
    http.Request.dio.httpClientAdapter = adapter;
    addTearDown(() => http.Request.dio.httpClientAdapter = original);
  });
  tearDownAll(() async {
    SponsorBlock.invalidateSegments();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  Future<LoadingState> query(int cid, {bool force = false}) =>
      SponsorBlock.getSkipSegmentsCached(
        bvid: 'BV1',
        cid: cid,
        forceRefresh: force,
      );

  test('单键失效后旧请求和等待者不会覆盖新结果', () async {
    final old = query(1);
    final joined = query(1);
    await adapter.waitFor(1);
    SponsorBlock.invalidateSegments(bvid: 'BV1', cid: 1);
    final next = query(1);
    await adapter.waitFor(2);
    adapter.finish(1);
    expect((await next).isSuccess, isTrue);
    adapter.finish(0, status: 404);
    for (final result in await Future.wait([old, joined])) {
      expect((result as Error).code, -3);
    }
    expect((await query(1)).isSuccess, isTrue);
    expect(adapter.requests, hasLength(2));
  });

  test('排队期间换服时固定原地址，全量失效后重新请求新服务', () async {
    final old = [query(1), query(2), query(3)];
    await adapter.waitFor(2);
    await GStorage.setting.put(
      SettingBoxKey.blockServer,
      'https://b.example.invalid',
    );
    adapter.finish(0);
    await adapter.waitFor(3);
    expect(adapter.requests[2].uri.host, 'a.example.invalid');
    await old.first;
    SponsorBlock.invalidateSegments();
    adapter
      ..finish(1)
      ..finish(2);
    final results = await Future.wait(old);
    expect(results.first.isSuccess, isTrue);
    expect(
      results.skip(1).every((item) => item is Error && item.code == -3),
      isTrue,
    );
    final current = query(3);
    await adapter.waitFor(4);
    expect(adapter.requests.last.uri.host, 'b.example.invalid');
    adapter.finish(3);
    expect((await current).isSuccess, isTrue);
  });

  test('强刷在途请求复用，冷却期间不再发出强刷', () async {
    final requests = [query(1, force: true), query(1, force: true)];
    await adapter.waitFor(1);
    expect(adapter.requests.single.headers['x-skip-cache'], '1');
    adapter.finish(0);
    expect(
      (await Future.wait(requests)).every((item) => item.isSuccess),
      isTrue,
    );
    expect((await query(1, force: true)).isSuccess, isTrue);
    expect(adapter.requests, hasLength(1));
  });
}
