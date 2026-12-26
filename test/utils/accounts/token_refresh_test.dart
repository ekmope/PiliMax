import 'dart:async';
import 'dart:io';

import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory directory;
  late LoginAccount account;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('pilimax-refresh-');
    Hive.init(directory.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.buvid, 'test-buvid');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    Accounts.account = await Hive.openBox<LoginAccount>('account');
  });
  setUp(() async {
    await Accounts.account.clear();
    account = LoginAccount(
      BiliCookieJar.fromJson({
        'SESSDATA': 'test-session',
        'DedeUserID': '123',
        'bili_jct': 'test-csrf',
      }),
      'test-access',
      'test-refresh',
    );
    await account.onChange();
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  test('concurrent refresh checks share one request', () async {
    final response = Completer<Map?>();
    var calls = 0;
    Future<Map?> request(LoginAccount _, String endpoint, {String? session}) {
      expect(endpoint, 'info');
      calls++;
      return response.future;
    }

    final first = account.refreshTokenIfNeeded(request: request);
    final second = account.refreshTokenIfNeeded(request: request);
    expect(identical(first, second), isTrue);
    response.complete({'expires_in': 30 * Duration.secondsPerDay});
    await Future.wait([first, second]);
    expect(calls, 1);
    expect(account.accessKey, 'test-access');
    expect(account.expiresAt, isNotNull);
  });
  test('late refresh response cannot recreate a deleted account', () async {
    final response = Completer<Map?>();
    final pending = account.refreshTokenIfNeeded(
      request: (_, _, {session}) => response.future,
    );
    await account.delete();
    response.complete({'expires_in': 0});
    await pending;
    expect(Accounts.account.containsKey('123'), isFalse);
  });
  test('invalid replacement identity leaves credentials unchanged', () async {
    account.expiresAt = 1;
    var calls = 0;
    await account.refreshTokenIfNeeded(
      request: (_, endpoint, {session}) async {
        calls++;
        return {
          'status': 0,
          'token_info': {
            'access_token': 'replacement',
            'refresh_token': 'replacement',
            'expires_in': 100,
          },
          'cookie_info': {
            'cookies': [
              {'name': 'SESSDATA', 'value': 'replacement'},
              {'name': 'DedeUserID', 'value': '456'},
              {'name': 'bili_jct', 'value': 'replacement'},
            ],
          },
        };
      },
    );
    expect(calls, 1);
    expect(account.accessKey, 'test-access');
    expect(account.csrf, 'test-csrf');
  });
  test('confirmed refresh updates credentials and persists expiry', () async {
    account.expiresAt = 1;
    final endpoints = <String>[];
    await account.refreshTokenIfNeeded(
      request: (_, endpoint, {session}) async {
        endpoints.add(endpoint);
        if (endpoint == 'confirm') {
          expect(account.accessKey, 'test-access');
          expect(session, 'new-session');
          return {};
        }
        return {
          'status': 0,
          'token_info': {
            'mid': 123,
            'access_token': 'new-access',
            'refresh_token': 'new-refresh',
            'expires_in': 2592000,
          },
          'cookie_info': {
            'cookies': [
              {'name': 'SESSDATA', 'value': 'new-session'},
              {'name': 'DedeUserID', 'value': '123'},
              {'name': 'bili_jct', 'value': 'new-csrf'},
            ],
          },
        };
      },
    );
    expect(endpoints, ['refresh_token', 'confirm']);
    expect(account.accessKey, 'new-access');
    expect(account.refresh, 'new-refresh');
    expect(account.csrf, 'new-csrf');
    expect(Accounts.account.get('123')!.expiresAt, greaterThan(1));
  });
}
