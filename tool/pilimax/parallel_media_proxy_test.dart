import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:PiliMax/pilimax/services/playback/parallel_media_proxy.dart';

void check(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Future<void> main() async {
  final bytes = Uint8List.fromList(
    List.generate(ParallelMediaProxy.chunkSize * 5 + 123, (i) => i % 251),
  );
  final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  var active = 0;
  var peak = 0;
  var requests = 0;
  final slowStarted = Completer<void>();
  origin.listen((request) async {
    active++;
    peak = max(peak, active);
    requests++;
    try {
      if (request.uri.path == '/no-range') {
        request.response.add([1]);
        return;
      }
      final range = request.headers.value(HttpHeaders.rangeHeader)!;
      final match = RegExp(r'^bytes=([0-9]+)-([0-9]+)$').firstMatch(range)!;
      final start = int.parse(match[1]!);
      final end = int.parse(match[2]!);
      if (request.uri.path == '/broken' && end > 0) {
        request.response.statusCode = 503;
        return;
      }
      if (request.uri.path == '/slow' && end > 0) {
        if (!slowStarted.isCompleted) slowStarted.complete();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      check(
        request.headers.value('referer') == 'https://example.test',
        'headers',
      );
      await Future<void>.delayed(const Duration(milliseconds: 15));
      request.response.statusCode = 206;
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-$end/${bytes.length}',
      );
      request.response.contentLength = end - start + 1;
      request.response.add(Uint8List.sublistView(bytes, start, end + 1));
    } finally {
      await request.response.close();
      active--;
    }
  });
  final proxy = ParallelMediaProxy();
  final client = HttpClient();
  final base = 'http://127.0.0.1:${origin.port}';
  const headers = {'referer': 'https://example.test'};
  Future<(int, Uint8List)> get(
    String url,
    String? range, {
    bool head = false,
  }) async {
    final request = await client.openUrl(head ? 'HEAD' : 'GET', Uri.parse(url));
    if (range != null) request.headers.set(HttpHeaders.rangeHeader, range);
    final response = await request.close();
    final data = BytesBuilder();
    await for (final chunk in response) {
      data.add(chunk);
    }
    return (response.statusCode, data.takeBytes());
  }

  try {
    check(
      await proxy.register('$base/no-range', headers: headers) ==
          '$base/no-range',
      'Non-Range source must use its original URL',
    );
    final url = await proxy.register('$base/media', headers: headers);
    check(url != '$base/media', 'Range source must be accelerated');
    final full = await get(url, null);
    check(full.$1 == 200 && full.$2.length == bytes.length, 'Full response');
    check(
      List.generate(
        bytes.length,
        (i) => full.$2[i] == bytes[i],
      ).every((v) => v),
      'Byte parity',
    );
    check(peak >= 2 && peak <= 4, 'Bounded parallel requests');
    final before = requests;
    final range = await get(url, 'bytes=524280-524310');
    check(range.$1 == 206 && range.$2.length == 31, 'Cross-chunk range');
    check(
      range.$2[0] == bytes[524280] && range.$2.last == bytes[524310],
      'Range parity',
    );
    check(requests == before, 'Cached ranges should not refetch');
    final suffix = await get(url, 'bytes=-17');
    check(
      suffix.$1 == 206 &&
          suffix.$2.length == 17 &&
          suffix.$2.last == bytes.last,
      'Suffix',
    );
    final head = await get(url, null, head: true);
    check(head.$1 == 200 && head.$2.isEmpty, 'HEAD');
    check(
      (await get(url, 'bytes=${bytes.length}-')).$1 == 416,
      'Unsatisfiable range',
    );
    check((await get(url, 'bytes=0-1,3-4')).$1 == 416, 'Multipart range');
    check(
      (await get('$url/invalid', null)).$1 == 404,
      'Unknown path',
    );
    final broken = await proxy.register('$base/broken', headers: headers);
    final request = await client.getUrl(Uri.parse(broken));
    request.followRedirects = false;
    final response = await request.close();
    check(response.statusCode == 307, 'Failed acceleration must redirect');
    check(
      response.headers.value(HttpHeaders.locationHeader) == '$base/broken',
      'Direct fallback',
    );
    await response.drain<void>();
    check(proxy.hasFailed, 'Controller must be able to detect a failed proxy');
    final concurrent = await Future.wait([
      proxy.register('$base/media', headers: headers),
      proxy.register('$base/media', headers: headers),
    ]);
    check(
      concurrent[0] != concurrent[1],
      'Independent audio/video registrations',
    );
    final slow = await proxy.register('$base/slow', headers: headers);
    final pending = get(slow, null).then<void>((_) {}, onError: (Object _) {});
    await slowStarted.future.timeout(const Duration(seconds: 2));
    await proxy.close();
    await pending.timeout(const Duration(seconds: 2));
    await proxy.close();
    check(
      await proxy.register('$base/media', headers: headers) == '$base/media',
      'Closed source',
    );
    stdout.writeln('Parallel media proxy checks passed');
  } finally {
    client.close(force: true);
    await proxy.close();
    await origin.close(force: true);
  }
}
