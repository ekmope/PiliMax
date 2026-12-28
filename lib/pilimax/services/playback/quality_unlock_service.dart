import 'dart:async';
import 'dart:typed_data';

import 'package:PiliMax/models/common/account_type.dart';
import 'package:PiliMax/models/video/play/url.dart';
import 'package:PiliMax/pilimax/forks/http/init.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/services/playback/quality_unlock_proto.dart';
import 'package:PiliMax/utils/app_sign.dart';
import 'package:PiliMax/services/logger.dart';
import 'package:dio/dio.dart';

/// 非大会员画质解锁服务：
/// 1. 用现有登录 Cookie 通过 TV 扫码授权流程静默换取粉版 access_key 并缓存/自动刷新；
/// 2. 请求官方试看接口 PlayViewUnite（粉版 metadata/device/network 头）拉取完整高画质 DASH 流；
/// 3. 合并进 HTTP [PlayUrlModel]。
abstract final class QualityUnlockService {
  static const String unlockUserAgent = PlayViewUniteCodec.pinkUa;
  static const String _pinkAppKey = '783bbb7264451d82';
  static const String _pinkAppSec = '2653583c8873dea268ab9386918b1d65';
  static const String _cacheKey = 'pinkQualityKey';
  static const String _playViewUniteUrl =
      'https://app.bilibili.com/bilibili.app.playerunite.v1.Player/PlayViewUnite';

  static final Map<int, Future<String?>> _ongoingTokens = {};

  static LoginAccount? get _loginAccount {
    final videoAcc = Accounts.get(AccountType.video);
    if (videoAcc is LoginAccount) return videoAcc;
    final mainAcc = Accounts.get(AccountType.main);
    if (mainAcc is LoginAccount) return mainAcc;
    if (Accounts.main case final LoginAccount a) return a;
    return null;
  }

  static bool get canTryUnlock =>
      Accounts.get(AccountType.video).isLogin || Accounts.main.isLogin;

  /// 将 PlayViewUnite 解锁流合并进 [data]。
  /// 返回是否成功拿到了 >= 1080P60/4K/HDR 的解锁流。
  static Future<bool> mergeUnlockedStreams(
    PlayUrlModel data, {
    required int aid,
    required String bvid,
    required int cid,
    int? qn,
    bool forceRefreshKey = false,
    int? preferredQn,
  }) {
    final cancelToken = CancelToken();
    return _mergeUnlockedStreamsImpl(
      data,
      aid: aid,
      bvid: bvid,
      cid: cid,
      qn: qn,
      forceRefreshKey: forceRefreshKey,
      preferredQn: preferredQn,
      cancelToken: cancelToken,
    ).timeout(
      Duration(seconds: qn == null ? 12 : 8),
      onTimeout: () {
        cancelToken.cancel('PlayViewUnite operation timed out');
        logger.w('画质解锁整体超时，本次回退原流');
        return false;
      },
    );
  }

  static Future<bool> _mergeUnlockedStreamsImpl(
    PlayUrlModel data, {
    required int aid,
    required String bvid,
    required int cid,
    int? qn,
    bool forceRefreshKey = false,
    int? preferredQn,
    required CancelToken cancelToken,
  }) async {
    try {
      if (aid <= 0 || cid <= 0) {
        logger.w('画质解锁跳过: aid/cid 无效 aid=$aid cid=$cid');
        return false;
      }
      final account = _loginAccount;
      if (account == null) {
        logger.w('画质解锁跳过: 未登录');
        return false;
      }

      final buvid = account.buvid;
      // 优先使用 PiliPlus 登录时已获取的 App accessKey（粉版 key），TV 扫码授权作为兜底
      final keys = <String>[];
      if (forceRefreshKey) {
        final freshAk = await getAccessKey(
          account,
          forceRefresh: true,
          cancelToken: cancelToken,
        );
        if (freshAk != null && freshAk.isNotEmpty) keys.add(freshAk);
      }
      final directAk = account.accessKey;
      if (directAk != null && directAk.isNotEmpty && !keys.contains(directAk)) {
        keys.add(directAk);
      }

      final cached = _readCache();
      final cachedAk = (cached?['accountMid'] == account.mid)
          ? (cached?['accessKey'] as String?)
          : null;
      if (cachedAk != null && cachedAk.isNotEmpty && !keys.contains(cachedAk)) {
        keys.add(cachedAk);
      }

      for (var attempt = 0; attempt < keys.length + 1; attempt++) {
        String? accessKey = attempt < keys.length ? keys[attempt] : null;
        accessKey ??= await getAccessKey(
          account,
          forceRefresh: true,
          cancelToken: cancelToken,
        );
        if (cancelToken.isCancelled || accessKey == null || accessKey.isEmpty) {
          continue;
        }
        final key = accessKey;

        final qnList = <int>[];
        if (qn != null) {
          qnList.add(qn);
        } else {
          qnList
            ..add(125)
            ..add(116);
          final pq = preferredQn == 129 ? 125 : preferredQn;
          if (pq != null && pq >= 112 && !qnList.contains(pq)) {
            qnList.add(pq);
          }
        }

        final responses = await Future.wait(
          qnList.map(
            (quality) => _fetchUnlockedStreams(
              key,
              buvid,
              aid: aid,
              cid: cid,
              bvid: bvid,
              qn: quality,
              cancelToken: cancelToken,
            ),
          ),
        );
        if (responses.any((response) => response.authError)) {
          logger.w('画质解锁第 $attempt 次鉴权失败，尝试更新凭据');
          continue;
        }
        final allStreams = <UnlockedVideoStream>[
          for (final response in responses) ...response.streams,
        ];
        final allAudios = <UnlockedAudioStream>[
          for (final response in responses) ...response.audios,
        ];
        if (allStreams.isEmpty || allAudios.isEmpty) {
          logger.w('画质解锁第 $attempt 把 key 未返回完整音视频流，尝试下一把 key');
          continue;
        }

        final merged = PlayViewUniteCodec.mergeIntoPlayUrl(
          data,
          allStreams,
          audioStreams: allAudios,
        );
        if (qn != null &&
            !(data.dash?.video?.any(
                  (v) => v.id == qn && v.isUnlockStream,
                ) ??
                false)) {
          logger.w('指定 qn=$qn 未在解锁结果中下发');
          return false;
        }
        logger.w(
          '画质解锁合并结果: $merged, 流画质=${allStreams.map((e) => '${e.quality}/${e.codecid}').toSet().toList()}',
        );
        return merged;
      }
      return false;
    } catch (error) {
      logger.e('画质解锁异常 (${error.runtimeType})');
      return false;
    }
  }

  static Future<
    ({
      List<UnlockedVideoStream> streams,
      List<UnlockedAudioStream> audios,
      bool authError,
    })
  >
  _fetchUnlockedStreams(
    String accessKey,
    String buvid, {
    required int aid,
    required int cid,
    required String bvid,
    required int qn,
    required CancelToken cancelToken,
  }) async {
    try {
      final reqBody = PlayViewUniteCodec.encodePlayViewUniteReq(
        aid: aid,
        cid: cid,
        qn: qn,
        bvid: bvid,
      );
      final frame = PlayViewUniteCodec.wrapGrpcFrame(reqBody);
      final headers = <String, dynamic>{
        'content-type': 'application/grpc',
        'authorization': 'identify_v1 $accessKey',
        'x-bili-metadata-bin': PinkGrpcHeaders.buildMetadata(
          accessKey: accessKey,
          buvid: buvid,
        ),
        'x-bili-device-bin': PinkGrpcHeaders.buildDevice(buvid: buvid),
        'x-bili-network-bin': PinkGrpcHeaders.buildNetwork(),
        'user-agent': PlayViewUniteCodec.pinkUa,
      };
      final res = await Request.dio
          .post<Uint8List>(
            _playViewUniteUrl,
            data: frame,
            cancelToken: cancelToken,
            options: Options(
              headers: headers,
              responseType: ResponseType.bytes,
              contentType: 'application/grpc',
              extra: {'account': const NoAccount()},
              sendTimeout: const Duration(seconds: 4),
              receiveTimeout: const Duration(seconds: 5),
            ),
          )
          .timeout(
            const Duration(seconds: 6),
            onTimeout: () {
              cancelToken.cancel('PlayViewUnite timed out');
              throw TimeoutException('PlayViewUnite timed out');
            },
          );
      final grpcStatus = res.headers.value('grpc-status');
      final httpStatus = res.statusCode ?? 200;
      final hasAuthError =
          httpStatus == 401 ||
          httpStatus == 403 ||
          (grpcStatus != null && grpcStatus != '0');
      if (hasAuthError) {
        return (
          streams: const <UnlockedVideoStream>[],
          audios: const <UnlockedAudioStream>[],
          authError: true,
        );
      }
      final bytes = res.data;
      if (bytes == null || bytes.isEmpty) {
        return (
          streams: const <UnlockedVideoStream>[],
          audios: const <UnlockedAudioStream>[],
          authError: false,
        );
      }
      final raw = bytes;
      final streams = PlayViewUniteCodec.parseVideoStreams(raw);
      final audios = PlayViewUniteCodec.parseAudioStreams(raw);
      return (streams: streams, audios: audios, authError: false);
    } catch (e) {
      logger.w('画质解锁请求异常 qn=$qn (${e.runtimeType})');
      if (e is DioException &&
          (e.response?.statusCode == 401 || e.response?.statusCode == 403)) {
        return (
          streams: const <UnlockedVideoStream>[],
          audios: const <UnlockedAudioStream>[],
          authError: true,
        );
      }
      return (
        streams: const <UnlockedVideoStream>[],
        audios: const <UnlockedAudioStream>[],
        authError: false,
      );
    }
  }

  static Future<String?> getAccessKey(
    LoginAccount account, {
    bool forceRefresh = false,
    CancelToken? cancelToken,
  }) {
    return _ongoingTokens[account.mid] ??= _getAccessKeyImpl(
      account,
      forceRefresh,
      cancelToken,
    ).whenComplete(() => _ongoingTokens.remove(account.mid));
  }

  static Future<String?> _getAccessKeyImpl(
    LoginAccount account,
    bool forceRefresh,
    CancelToken? cancelToken,
  ) async {
    try {
      final cached = _readCache();
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final cachedMid = (cached?['accountMid'] as num?)?.toInt();
      final accountCache = cachedMid == account.mid ? cached : null;
      final cachedAk = accountCache?['accessKey'] as String?;
      final expiresAt = (accountCache?['expiresAt'] as num?)?.toInt() ?? 0;
      final refreshToken = accountCache?['refreshToken'] as String?;

      if (!forceRefresh &&
          cachedAk != null &&
          cachedAk.isNotEmpty &&
          expiresAt - nowMs > 7 * 24 * 3600 * 1000) {
        return cachedAk;
      }

      if (refreshToken != null && refreshToken.isNotEmpty) {
        final refreshed = await _refreshToken(
          cachedAk ?? '',
          refreshToken,
          cancelToken: cancelToken,
        );
        if (refreshed != null) {
          await _saveCache(
            account.mid,
            refreshed['access_token'] as String,
            refreshed['refresh_token'] as String? ?? refreshToken,
            (refreshed['expires_in'] as num?)?.toInt() ?? 15552000,
          );
          return refreshed['access_token'] as String;
        }
      }

      final login = await _obtainTokenViaCookie(
        account,
        cancelToken: cancelToken,
      );
      if (login != null) {
        final ak = login['access_token'] as String;
        final rt = login['refresh_token'] as String? ?? '';
        await _saveCache(
          account.mid,
          ak,
          rt,
          (login['expires_in'] as num?)?.toInt() ?? 15552000,
        );
        return ak;
      }
      if (cachedAk != null && cachedAk.isNotEmpty) return cachedAk;
      return null;
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _readCache() {
    try {
      final v = GStorage.setting.get(_cacheKey);
      if (v is Map) return Map<String, dynamic>.from(v);
    } catch (_) {}
    return null;
  }

  static Future<void> _saveCache(
    int accountMid,
    String accessKey,
    String refreshToken,
    int expiresInSeconds,
  ) async {
    await GStorage.setting.put(_cacheKey, <String, dynamic>{
      'accountMid': accountMid,
      'accessKey': accessKey,
      'refreshToken': refreshToken,
      'expiresAt':
          DateTime.now().millisecondsSinceEpoch + expiresInSeconds * 1000,
    });
  }

  static Map<String, dynamic> _signed(Map<String, dynamic> params) {
    AppSign.appSign(params, appkey: _pinkAppKey, appsec: _pinkAppSec);
    return params;
  }

  static Options _pinkOptions({String? cookie, bool form = false}) => Options(
    contentType: form ? Headers.formUrlEncodedContentType : null,
    connectTimeout: const Duration(seconds: 4),
    sendTimeout: const Duration(seconds: 4),
    receiveTimeout: const Duration(seconds: 4),
    extra: {'account': const NoAccount()},
    headers: {
      'user-agent': PlayViewUniteCodec.pinkUa,
      'cookie': ?cookie,
    },
  );

  static Future<Map<String, dynamic>?> _refreshToken(
    String oldAk,
    String refreshToken, {
    CancelToken? cancelToken,
  }) async {
    final params = <String, dynamic>{
      'refresh_token': refreshToken,
      if (oldAk.isNotEmpty) 'access_key': oldAk,
    };
    _signed(params);
    final res = await Request().post<dynamic>(
      'https://passport.bilibili.com/x/passport-login/oauth2/refresh_token',
      queryParameters: params,
      options: _pinkOptions(),
      cancelToken: cancelToken,
    );
    final body = res.data;
    if (body is! Map) return null;
    final code = body['code'];
    final status = body['data'] is Map ? (body['data'] as Map)['status'] : null;
    if (code != null && code != 0) return null;
    if (status != null && status != 0) return null;
    if (body['data'] is Map) {
      final data = body['data'] as Map;
      final info = data['token_info'];
      if (info is Map && info['access_token'] != null) {
        return Map<String, dynamic>.from(info);
      }
      if (data['access_token'] != null) {
        return Map<String, dynamic>.from(data);
      }
    }
    return null;
  }

  static Future<Map<String, dynamic>?> _obtainTokenViaCookie(
    LoginAccount account, {
    CancelToken? cancelToken,
  }) async {
    final cookies = account.cookieJar.toList();
    final cookieStr = cookies.map((c) => '${c.name}=${c.value}').join('; ');
    final buvid = account.buvid;
    final csrf = account.csrf;

    // Step1: 申请扫码 auth_code
    final step1 = await Request().post<dynamic>(
      'https://passport.bilibili.com/x/passport-tv-login/qrcode/auth_code',
      queryParameters: _signed(<String, dynamic>{
        'build': '7760700',
        'mobi_app': 'android',
        'platform': 'android',
        'channel': 'master',
        'local_id': buvid,
      }),
      options: _pinkOptions(cookie: cookieStr).copyWith(
        headers: {
          ...?_pinkOptions().headers,
          'buvid': buvid,
          if (cookieStr.isNotEmpty) 'cookie': cookieStr,
        },
      ),
      cancelToken: cancelToken,
    );
    final s1 = step1.data;
    if (s1 is! Map || s1['code'] != 0 || s1['data'] is! Map) return null;
    final authCode = (s1['data'] as Map)['auth_code'] as String?;
    if (authCode == null || authCode.isEmpty) return null;

    // Step2: 用当前登录 Cookie 确认扫码
    final step2 = await Request().post<dynamic>(
      'https://passport.bilibili.com/x/passport-tv-login/h5/qrcode/confirm',
      data: <String, dynamic>{
        'auth_code': authCode,
        'csrf': csrf,
        'scanning_type': '1',
      },
      options: _pinkOptions(cookie: cookieStr, form: true).copyWith(
        headers: {
          ...?_pinkOptions(cookie: cookieStr, form: true).headers,
          'buvid': buvid,
          'origin': 'https://passport.bilibili.com',
          'referer': 'https://passport.bilibili.com/',
        },
      ),
      cancelToken: cancelToken,
    );
    final s2 = step2.data;
    if (s2 is! Map || s2['code'] != 0) return null;

    // Step3: 轮询获取 access_token / refresh_token
    final step3 = await Request().post<dynamic>(
      'https://passport.bilibili.com/x/passport-tv-login/qrcode/poll',
      queryParameters: _signed(<String, dynamic>{
        'auth_code': authCode,
        'local_id': buvid,
        'build': '7760700',
        'mobi_app': 'android',
        'platform': 'android',
        'channel': 'master',
      }),
      options: _pinkOptions(cookie: cookieStr).copyWith(
        headers: {
          ...?_pinkOptions(cookie: cookieStr).headers,
          'buvid': buvid,
        },
      ),
      cancelToken: cancelToken,
    );
    final s3 = step3.data;
    if (s3 is Map && s3['code'] == 0 && s3['data'] is Map) {
      final data = Map<String, dynamic>.from(s3['data'] as Map);
      if (data['access_token'] != null) return data;
    }
    return null;
  }
}
