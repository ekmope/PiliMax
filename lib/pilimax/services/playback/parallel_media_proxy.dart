import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// A source-scoped, bounded Range cache. URLs are kept in memory only.
class ParallelMediaProxy {
  static const chunkSize = 512 * 1024;
  static const maxChunks = 24;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  final _sources = <String, _RemoteMedia>{};
  final _cache = <String, Uint8List>{};
  final _pending = <String, Future<Uint8List>>{};
  final _waiters = Queue<Completer<void>>();
  final _requests = <HttpClientRequest>{};
  HttpServer? _server;
  Future<HttpServer>? _binding;
  bool _closed = false;
  int _active = 0;
  int _nextId = 0;
  bool get hasFailed => _sources.values.any((source) => source.failed);
  final String _token = List.generate(
    24,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  ParallelMediaProxy({String? proxyDirective}) {
    if (proxyDirective != null) _client.findProxy = (_) => proxyDirective;
  }

  Future<String> register(
    String url, {
    required Map<String, String> headers,
  }) async {
    if (_closed) return url;
    final uri = Uri.parse(url);
    if (!['http', 'https'].contains(uri.scheme)) return url;
    final source = _RemoteMedia(uri, headers);
    // A one-byte probe distinguishes byte ranges from servers ignoring Range.
    final request = await _request(uri);
    _requests.add(request);
    for (final entry in headers.entries) {
      request.headers.set(entry.key, entry.value);
    }
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
    try {
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      final range = response.headers.value(HttpHeaders.contentRangeHeader);
      final match = RegExp(r'^bytes 0-0/([0-9]+)$').firstMatch(range ?? '');
      if (response.statusCode != 206 || match == null) {
        request.abort();
        return url;
      }
      source
        ..length = int.parse(match[1]!)
        ..contentType =
            response.headers.contentType?.toString() ??
            'application/octet-stream';
      var received = 0;
      await for (final bytes in response.timeout(const Duration(seconds: 8))) {
        received += bytes.length;
        if (received > 1) throw const HttpException('Invalid range probe');
      }
      if (received != 1 || source.length <= 0) {
        throw const HttpException('Invalid range probe');
      }
    } finally {
      request.abort();
      _requests.remove(request);
    }
    if (_closed) return url;
    final server = await (_binding ??= _bind());
    if (_closed) {
      await server.close(force: true);
      return url;
    }
    final id = (++_nextId).toString();
    _sources[id] = source;
    return 'http://127.0.0.1:${server.port}/$_token/$id';
  }

  Future<HttpServer> _bind() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    server.listen((request) => unawaited(_serve(request)));
    return server;
  }

  Future<HttpClientRequest> _request(Uri uri) async {
    var expired = false;
    final pending = _client.getUrl(uri);
    unawaited(
      pending.then<void>((request) {
        if (_closed || expired) request.abort();
      }, onError: (Object _) {}),
    );
    final request = await pending.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        expired = true;
        throw TimeoutException('Media connection timed out');
      },
    );
    if (_closed) {
      request.abort();
      throw StateError('Playback source closed');
    }
    return request;
  }

  Future<void> _acquire() async {
    while (_active >= 4 && !_closed) {
      final waiter = Completer<void>();
      _waiters.add(waiter);
      await waiter.future;
    }
    if (_closed) throw StateError('Playback source closed');
    _active++;
  }

  void _release() {
    _active--;
    if (_waiters.isNotEmpty) _waiters.removeFirst().complete();
  }

  Future<Uint8List> _chunk(String id, _RemoteMedia source, int index) async {
    final key = '$id/$index';
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached;
      return cached;
    }
    final existing = _pending[key];
    if (existing != null) return existing;
    final future = _fetch(source, index);
    _pending[key] = future;
    try {
      final data = await future;
      if (!_closed) {
        _cache[key] = data;
        while (_cache.length > maxChunks) {
          _cache.remove(_cache.keys.first);
        }
      }
      return data;
    } finally {
      _pending.remove(key);
    }
  }

  Future<Uint8List> _fetch(_RemoteMedia source, int index) async {
    await _acquire();
    HttpClientRequest? request;
    try {
      final start = index * chunkSize;
      final end = min(source.length - 1, start + chunkSize - 1);
      request = await _request(source.uri);
      _requests.add(request);
      for (final entry in source.headers.entries) {
        request.headers.set(entry.key, entry.value);
      }
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      if (response.statusCode != 206 ||
          response.headers.value(HttpHeaders.contentRangeHeader) !=
              'bytes $start-$end/${source.length}') {
        throw const HttpException('Media byte range rejected');
      }
      final builder = BytesBuilder(copy: false);
      await for (final bytes in response.timeout(const Duration(seconds: 12))) {
        builder.add(bytes);
        if (builder.length > end - start + 1) {
          throw const HttpException('Oversized media range');
        }
      }
      if (builder.length != end - start + 1) {
        throw const HttpException('Incomplete media range');
      }
      return builder.takeBytes();
    } finally {
      request?.abort();
      _requests.remove(request);
      _release();
    }
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    try {
      final parts = request.uri.pathSegments;
      final source = parts.length == 2 && parts[0] == _token
          ? _sources[parts[1]]
          : null;
      if (_closed ||
          source == null ||
          !['GET', 'HEAD'].contains(request.method)) {
        response.statusCode = 404;
        return;
      }
      if (source.failed) {
        response.statusCode = HttpStatus.temporaryRedirect;
        response.headers.set(HttpHeaders.locationHeader, source.uri.toString());
        return;
      }
      final header = request.headers.value(HttpHeaders.rangeHeader);
      var start = 0;
      var end = source.length - 1;
      if (header != null) {
        final match = RegExp(r'^bytes=([0-9]*)-([0-9]*)$').firstMatch(header);
        if (match == null || (match[1]!.isEmpty && match[2]!.isEmpty)) {
          response.statusCode = 416;
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes */${source.length}',
          );
          return;
        }
        if (match[1]!.isEmpty) {
          start = max(0, source.length - int.parse(match[2]!));
        } else {
          start = int.parse(match[1]!);
          if (match[2]!.isNotEmpty) end = min(end, int.parse(match[2]!));
        }
        if (start > end || start >= source.length) {
          response.statusCode = 416;
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes */${source.length}',
          );
          return;
        }
        response.statusCode = 206;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/${source.length}',
        );
      }
      Uint8List? first;
      if (request.method != 'HEAD') {
        try {
          first = await _chunk(parts[1], source, start ~/ chunkSize);
        } catch (_) {
          source.failed = true;
          response.statusCode = HttpStatus.temporaryRedirect;
          response.headers.removeAll(HttpHeaders.contentRangeHeader);
          response.headers.set(
            HttpHeaders.locationHeader,
            source.uri.toString(),
          );
          return;
        }
      }
      response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      response.headers.set(HttpHeaders.contentTypeHeader, source.contentType);
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      response.contentLength = end - start + 1;
      if (request.method == 'HEAD') return;
      // Fetch ahead only one block per response. Memory and concurrency are bounded.
      for (
        var index = start ~/ chunkSize;
        index <= end ~/ chunkSize && !_closed;
        index++
      ) {
        final current = index == start ~/ chunkSize
            ? Future.value(first!)
            : _chunk(parts[1], source, index);
        if ((index + 1) * chunkSize <= end) {
          unawaited(
            _chunk(
              parts[1],
              source,
              index + 1,
            ).then<void>((_) {}, onError: (Object _) {}),
          );
        }
        Uint8List data;
        try {
          data = await current;
        } catch (_) {
          source.failed = true;
          rethrow;
        }
        final from = max(start - index * chunkSize, 0);
        final to = min(end - index * chunkSize + 1, data.length);
        response.add(Uint8List.sublistView(data, from, to));
        await response.flush();
      }
    } catch (_) {
      // No remote URLs or credentials are exposed in a local error response.
      try {
        response.statusCode = 502;
      } catch (_) {}
    } finally {
      try {
        await response.close();
      } catch (_) {}
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final request in _requests.toList()) {
      request.abort();
    }
    _requests.clear();
    _client.close(force: true);
    while (_waiters.isNotEmpty) {
      _waiters.removeFirst().complete();
    }
    _cache.clear();
    _sources.clear();
    await _server?.close(force: true);
  }
}

class _RemoteMedia {
  _RemoteMedia(this.uri, Map<String, String> headers)
    : headers = Map.unmodifiable(headers);
  bool failed = false;
  final Uri uri;
  final Map<String, String> headers;
  late final int length;
  late final String contentType;
}
