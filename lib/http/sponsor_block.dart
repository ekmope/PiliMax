import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:PiliMax/build_config.dart';
import 'package:PiliMax/common/constants.dart';
import 'package:PiliMax/http/constants.dart';
import 'package:PiliMax/pilimax/forks/http/init.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/sponsor_block_api.dart';
import 'package:PiliMax/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliMax/models/common/sponsor_block/segment_type.dart';
import 'package:PiliMax/models_new/sponsor_block/segment_item.dart';
import 'package:PiliMax/models_new/sponsor_block/user_info.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart' show NoAccount;
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

/// https://github.com/hanydd/BilibiliSponsorBlock/wiki/API
abstract final class SponsorBlock {
  static const _segmentCacheTtl = Duration(minutes: 10);
  static const _emptyCacheTtl = Duration(minutes: 3);
  static const _errorCacheTtl = Duration(seconds: 30);
  static const _forcedRefreshCooldown = Duration(minutes: 10);
  static const _segmentConnectTimeout = Duration(seconds: 3);
  static const _segmentReceiveTimeout = Duration(seconds: 6);
  static const _maxConcurrentSegmentRequests = 2;
  static const _maxCachedSegments = 256;
  static const _maxRefreshRecords = 512;

  static final _segmentCache =
      <(String, String, int), _SponsorBlockCacheEntry>{};
  static final _inFlight =
      <(String, String, int), Future<LoadingState<List<SegmentItemModel>>>>{};
  static final _lastForcedRefresh = <(String, String, int), DateTime>{};
  static final _segmentRequestWaiters = Queue<Completer<void>>();
  static int _activeSegmentRequests = 0;

  static String get blockServer =>
      normalizeBlockServer(Pref.blockServer) ?? HttpString.sponsorBlockBaseUrl;

  static String? normalizeBlockServer(String value) {
    final input = value.trim();
    final uri = Uri.tryParse(input);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty) {
      return null;
    }
    var path = uri.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path == '/api') {
      path = '';
    } else if (path.endsWith('/api')) {
      path = path.substring(0, path.length - 4);
    }
    return uri.replace(path: path).toString();
  }

  static final options = Options(
    extra: const {'account': NoAccount()},
    followRedirects: true,
    // https://github.com/hanydd/BilibiliSponsorBlock/wiki/API#1-%E5%85%AC%E7%94%A8%E5%8F%82%E6%95%B0
    headers: kDebugMode
        ? null
        : {
            'origin': Constants.appName,
            'x-ext-version': BuildConfig.versionName,
          },
    validateStatus: (status) => true,
  );

  static Error getErrMsg(Response res) {
    String statusMessage = switch (res.statusCode) {
      200 => '意料之外的响应',
      400 => '参数错误',
      403 => '被自动审核机制拒绝',
      404 => '未找到数据',
      409 => '重复提交',
      429 => '提交太快（触发速率控制）',
      500 => '服务器无法获取信息',
      -1 => res.data['message'].toString(), // DioException
      _ => res.statusMessage ?? res.statusCode.toString(),
    };
    if (res.statusCode != null && res.statusCode != -1) {
      final data = res.data;
      if (res.statusCode == 200 ||
          (data is String && data.isNotEmpty && data.length < 200)) {
        statusMessage = '$statusMessage：$data';
      }
    }
    return Error(statusMessage, code: res.statusCode);
  }

  static String _api(String url) => '$blockServer/api/$url';

  static Future<LoadingState<List<SegmentItemModel>>> getSkipSegmentsCached({
    required String bvid,
    required int cid,
    bool forceRefresh = false,
  }) async {
    final key = (blockServer, bvid, cid);
    final now = DateTime.now();
    if (_segmentCache[key]?.isExpired(now) == true) _segmentCache.remove(key);
    final cached = _segmentCache[key];
    final forcedAt = _lastForcedRefresh[key];
    final forcedRecently =
        forcedAt != null && now.difference(forcedAt) < _forcedRefreshCooldown;

    if (!forceRefresh && cached != null) return cached.result;
    final pending = _inFlight[key];
    if (pending != null) return pending;
    if (forceRefresh && forcedRecently) {
      return cached?.result ??
          const Error('SponsorBlock 请求冷却中，请稍后重试', code: 429);
    }

    if (forceRefresh) {
      // 只淘汰已经结束的冷却记录，避免容量压力使用户绕过服务端限流。
      _lastForcedRefresh.removeWhere(
        (_, time) => now.difference(time) >= _forcedRefreshCooldown,
      );
      if (_lastForcedRefresh.length >= _maxRefreshRecords) {
        return cached?.result ??
            const Error('SponsorBlock 刷新过于频繁，请稍后重试', code: 429);
      }
      _lastForcedRefresh[key] = now;
    }
    // 排队和重试都使用入队时的服务地址。所有等待方共用失效检查后的结果。
    late final Future<LoadingState<List<SegmentItemModel>>> request;
    request =
        _fetchSkipSegments(
          server: key.$1,
          bvid: bvid,
          cid: cid,
          forceRefresh: forceRefresh,
        ).then<LoadingState<List<SegmentItemModel>>>((result) {
          if (!identical(_inFlight[key], request)) {
            return const Error('SponsorBlock 查询已失效，请重新获取', code: -3);
          }
          final ttl = switch (result) {
            Success<List<SegmentItemModel>>(:final response)
                when response.isEmpty =>
              _emptyCacheTtl,
            Success<List<SegmentItemModel>>() => _segmentCacheTtl,
            Error(:final code) when code == 404 => _emptyCacheTtl,
            Error(:final code) when code == 429 => _forcedRefreshCooldown,
            Error() => _errorCacheTtl,
            _ => null,
          };
          if (ttl != null) {
            final fetchedAt = DateTime.now();
            _segmentCache.remove(key);
            if (_segmentCache.length >= _maxCachedSegments) {
              _segmentCache.removeWhere(
                (_, entry) => entry.isExpired(fetchedAt),
              );
              if (_segmentCache.length >= _maxCachedSegments) {
                _segmentCache.remove(_segmentCache.keys.first);
              }
            }
            _segmentCache[key] = _SponsorBlockCacheEntry(
              result,
              fetchedAt,
              ttl,
            );
          }
          return result;
        });
    _inFlight[key] = request;
    try {
      return await request;
    } finally {
      if (identical(_inFlight[key], request)) {
        _inFlight.remove(key);
      }
    }
  }

  static Future<LoadingState<List<SegmentItemModel>>> _fetchSkipSegments({
    required String server,
    required String bvid,
    required int cid,
    required bool forceRefresh,
  }) async {
    final result = await _withSegmentRequestSlot(
      () => _fetchSkipSegmentsOnce(
        server: server,
        bvid: bvid,
        cid: cid,
        forceRefresh: forceRefresh,
      ),
    );
    if (result case Error(:final code)
        when code != null && code >= 500 && code < 600) {
      await Future<void>.delayed(const Duration(seconds: 2));
      return _withSegmentRequestSlot(
        () => _fetchSkipSegmentsOnce(
          server: server,
          bvid: bvid,
          cid: cid,
          forceRefresh: false,
        ),
      );
    }
    return result;
  }

  static Future<T> _withSegmentRequestSlot<T>(
    Future<T> Function() action,
  ) async {
    if (_activeSegmentRequests >= _maxConcurrentSegmentRequests) {
      final waiter = Completer<void>();
      _segmentRequestWaiters.add(waiter);
      await waiter.future;
    } else {
      _activeSegmentRequests++;
    }
    try {
      return await action();
    } finally {
      if (_segmentRequestWaiters.isNotEmpty) {
        // 直接移交名额，避免新请求在等待者恢复前抢占。
        _segmentRequestWaiters.removeFirst().complete();
      } else {
        _activeSegmentRequests--;
      }
    }
  }

  static Future<LoadingState<List<SegmentItemModel>>> _fetchSkipSegmentsOnce({
    required String server,
    required String bvid,
    required int cid,
    required bool forceRefresh,
  }) async {
    final requestHeaders = <String, dynamic>{
      if (!kDebugMode) ...{
        'origin': Constants.appName,
        'x-ext-version': BuildConfig.versionName,
      },
      if (forceRefresh) 'x-skip-cache': '1',
    };
    final requestOptions = Options(
      extra: const {'account': NoAccount()},
      followRedirects: true,
      // SponsorBlock is independent from video playback. Keep its transport
      // budget bounded so a slow endpoint cannot occupy the player request.
      connectTimeout: _segmentConnectTimeout,
      receiveTimeout: _segmentReceiveTimeout,
      headers: requestHeaders.isEmpty ? null : requestHeaders,
      validateStatus: (status) => true,
    );

    Response res;
    try {
      res = await Request().get(
        '$server/api/${SponsorBlockApi.skipSegments}',
        queryParameters: {'videoID': bvid, 'cid': cid},
        options: requestOptions,
      );
    } catch (error) {
      return Error('SponsorBlock 请求失败：${error.runtimeType}', code: -2);
    }

    if (res.statusCode == 200) {
      if (res.data case final List list) {
        final parsed = <SegmentItemModel>[];
        for (final item in list) {
          if (item case final Map<String, dynamic> data) {
            try {
              final category = data['category'];
              final segment = data['segment'];
              final uuid = data['UUID'];
              if (category is! String ||
                  uuid is! String ||
                  segment is! List ||
                  segment.length < 2 ||
                  segment.any((value) => value is! num) ||
                  SegmentType.resolveCategory(category) == null) {
                continue;
              }
              parsed.add(SegmentItemModel.fromJson(data));
            } catch (_) {
              // Skip malformed entries without discarding valid segments.
            }
          }
        }
        if (list.isNotEmpty && parsed.isEmpty) {
          return const Error('SponsorBlock 数据解析失败', code: -2);
        }
        return Success(parsed);
      }
      return const Error('SponsorBlock 返回格式错误', code: -2);
    }

    return getErrMsg(res);
  }

  static void invalidateSegments({String? bvid, int? cid}) {
    if (bvid == null || cid == null) {
      _segmentCache.clear();
      _inFlight.clear();
      _lastForcedRefresh.clear();
      return;
    }
    _invalidateSegmentKey((blockServer, bvid, cid));
  }

  static void _invalidateSegmentKey((String, String, int) key) {
    _inFlight.remove(key);
    _segmentCache.remove(key);
    _lastForcedRefresh.remove(key);
  }

  static Future<LoadingState<void>> voteOnSponsorTime({
    required String uuid,
    int? type,
    SegmentType? category,
  }) async {
    assert((type == null) != (category == null));
    final res = await Request().post(
      _api(SponsorBlockApi.voteOnSponsorTime),
      queryParameters: {
        'UUID': uuid,
        'type': ?type,
        'category': ?category?.name,
        'userID': Pref.blockUserID,
      },
      options: options,
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> viewedVideoSponsorTime(String uuid) async {
    final res = await Request().post(
      _api(SponsorBlockApi.viewedVideoSponsorTime),
      data: {'UUID': uuid},
      options: options,
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> uptimeStatus() async {
    final server = blockServer;
    final ready = await Request().get(
      '$server/api/${SponsorBlockApi.ready}',
      options: options,
    );
    if (ready.statusCode == 200) return const Success(null);
    if (ready.statusCode != 404 &&
        ready.statusCode != 405 &&
        ready.statusCode != 501) {
      return getErrMsg(ready);
    }

    // Older self-hosted servers only expose status/uptime.
    final res = await Request().get(
      '$server/api/${SponsorBlockApi.uptimeStatus}',
      options: options,
    );
    final uptime = switch (res.data) {
      num value => value,
      String value => num.tryParse(value.trim()),
      _ => null,
    };
    if (res.statusCode == 200 &&
        uptime != null &&
        uptime.isFinite &&
        uptime >= 0) {
      return const Success(null);
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<UserInfo>> userInfo(
    List<String> query, {
    String? userId,
  }) async {
    final res = await Request().get(
      _api(SponsorBlockApi.userInfo),
      queryParameters: {
        'userID': userId ?? Pref.blockUserID,
        'values': jsonEncode(query),
      },
      options: options,
    );
    if (res.statusCode == 200) {
      return Success(UserInfo.fromJson(res.data));
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<List<SegmentItemModel>>> postSkipSegments({
    required String bvid,
    required int cid,
    required double videoDuration,
    required List<PostSegmentModel> segments,
  }) async {
    final server = blockServer;
    final res = await Request().post(
      '$server/api/${SponsorBlockApi.skipSegments}',
      data: {
        'videoID': bvid,
        'cid': cid.toString(),
        'userID': Pref.blockUserID,
        'userAgent': kDebugMode
            ? Constants.userAgent
            : '${Constants.appName}/${BuildConfig.versionName}',
        'videoDuration': videoDuration,
        'segments': segments
            .map(
              (item) => {
                'segment': [item.segment.first, item.segment.second],
                'category': item.category.name,
                'actionType': item.actionType.name,
              },
            )
            .toList(),
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final List list) {
        _invalidateSegmentKey((server, bvid, cid));
        return Success(list.map((i) => SegmentItemModel.fromJson(i)).toList());
      }
    }
    return getErrMsg(res);
  }

  /// {
  ///   "bvID": string,     // B站视频BVID
  ///   "cid": string,      // 视频CID
  ///   "ytbID": string,    // YouTube视频ID
  ///   "UUID": string,     // 绑定记录的UUID（不是视频中片段的UUID，是绑定记录本身的UUID）
  ///   "votes": int,       // 绑定记录的投票数
  ///   "locked": int,      // 绑定记录是否锁定
  /// }
  /// TODO: show port video info dialog
  static Future<LoadingState<String>> getPortVideo({
    required String bvid,
    required int cid,
  }) async {
    final res = await Request().get(
      _api(SponsorBlockApi.portVideo),
      queryParameters: {
        'videoID': bvid,
        'cid': cid.toString(),
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final Map<String, dynamic> data) {
        if (data['ytbID'] case String ytbId) {
          return Success(ytbId);
        }
      }
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<String>> postPortVideo({
    required String bvid,
    required int cid,
    required String ytbId,
    required int videoDuration,
  }) async {
    final res = await Request().post(
      _api(SponsorBlockApi.portVideo),
      data: {
        'bvID': bvid,
        'cid': cid.toString(),
        'ytbID': ytbId,
        'userID': Pref.blockUserID,
        'biliDuration': videoDuration,
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final Map<String, dynamic> data) {
        if (data['UUID'] case String uuid) {
          return Success(uuid);
        }
      }
    }
    return getErrMsg(res);
  }
}

class _SponsorBlockCacheEntry {
  final LoadingState<List<SegmentItemModel>> result;
  final DateTime fetchedAt;
  final Duration ttl;

  const _SponsorBlockCacheEntry(this.result, this.fetchedAt, this.ttl);

  bool isExpired(DateTime now) => now.difference(fetchedAt) >= ttl;
}
