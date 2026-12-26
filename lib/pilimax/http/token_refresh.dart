import 'dart:io';

import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/pilimax/http/system_proxy_config.dart';
import 'package:PiliMax/utils/app_sign.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Credential endpoints intentionally have no logging or cookie interceptors.
abstract final class TokenRefreshHttp {
  static Future<Map?> request(
    LoginAccount account,
    String endpoint, {
    String? session,
  }) async {
    final proxy = SystemProxyConfig.resolve(
      enabled: Pref.enableSystemProxy,
      host: Pref.systemProxyHost,
      port: Pref.systemProxyPort,
    );
    if (proxy.isInvalid) return null;
    final dio =
        Dio(
            BaseOptions(
              baseUrl: 'https://passport.bilibili.com',
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
              sendTimeout: const Duration(seconds: 8),
              followRedirects: false,
            ),
          )
          ..httpClientAdapter = IOHttpClientAdapter(
            createHttpClient: () {
              final client = HttpClient();
              if (proxy.isValid) {
                client.findProxy = (_) => proxy.httpProxyDirective;
              }
              return client;
            },
          );
    final params = <String, dynamic>{
      'access_key': account.accessKey,
      if (endpoint != 'info') 'refresh_token': account.refresh,
      if (session != null) ...{'session': session, 'mid': account.mid},
    };
    AppSign.appSign(params);
    final cookies = account.cookieJar.domainCookies['bilibili.com']?['/'];
    final options = Options(
      headers: {
        'cookie': cookies?.entries
            .map((entry) => '${entry.key}=${entry.value.cookie.value}')
            .join('; '),
      },
    );
    try {
      final path = endpoint == 'confirm'
          ? '/x/passport-login/confirm/refresh'
          : '/x/passport-login/oauth2/$endpoint';
      final response = endpoint == 'info'
          ? await dio.get<dynamic>(
              path,
              queryParameters: params,
              options: options,
            )
          : await dio.post<dynamic>(
              path,
              queryParameters: params,
              options: options,
            );
      final data = response.data;
      return data is Map && data['code'] == 0 && data['data'] is Map
          ? data['data'] as Map
          : data is Map && data['code'] == 0 && endpoint == 'confirm'
          ? const {}
          : null;
    } finally {
      dio.close(force: true);
    }
  }
}
