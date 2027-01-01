import 'dart:convert';

import 'package:PiliMax/common/constants.dart';
import 'package:PiliMax/common/widgets/pair.dart';
import 'package:PiliMax/pages/webdav/settings_snapshot.dart';
import 'package:PiliMax/utils/device_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

typedef _WebDavConfig = ({
  String uri,
  String username,
  String password,
  String directory,
});

class WebDav {
  _WebDavConfig? _clientConfig;
  webdav.Client? _client;
  bool _busy = false;

  WebDav._internal();
  static final WebDav _instance = WebDav._internal();
  factory WebDav() => _instance;

  _WebDavConfig _getConfig() {
    String directory = Pref.webdavDirectory;
    if (!directory.endsWith('/')) {
      directory += '/';
    }
    return (
      uri: Pref.webdavUri,
      username: Pref.webdavUsername,
      password: Pref.webdavPassword,
      directory: '$directory${Constants.appName}',
    );
  }

  Future<webdav.Client> _connect(
    _WebDavConfig config, {
    bool force = false,
  }) async {
    final cachedClient = _client;
    if (!force && cachedClient != null && _clientConfig == config) {
      return cachedClient;
    }

    final client =
        webdav.newClient(
            config.uri,
            user: config.username,
            password: config.password,
          )
          ..setHeaders({'accept-charset': 'utf-8'})
          ..setConnectTimeout(12000)
          ..setReceiveTimeout(12000)
          ..setSendTimeout(12000);

    await client.mkdirAll(config.directory);
    _clientConfig = config;
    _client = client;
    return client;
  }

  Future<Pair<bool, String?>> init() async {
    try {
      await _connect(_getConfig(), force: true);

      return Pair(first: true, second: null);
    } catch (e) {
      return Pair(first: false, second: '无法连接，请检查地址及登录信息（${e.runtimeType}）');
    }
  }

  String _getFileName() {
    return 'pilimax_settings_${DeviceUtils.platformName}.json';
  }

  String _getLegacyFileName() {
    return 'piliplus_settings_${DeviceUtils.platformName}.json';
  }

  Future<void> backup() => _run('备份', (client, path, _) async {
    await writeSettingsSnapshot(
      client,
      path,
      utf8.encode(GStorage.exportAllSettings()),
    );
    return '备份成功';
  });

  Future<void> restore() => _run('恢复', (client, path, legacyPath) async {
    final snapshot = await readSettingsSnapshot(client, path, legacyPath);
    final report = await GStorage.importAllSettings(
      utf8.decode(snapshot.bytes),
    );
    final origin = snapshot.source == null ? '' : '（来自${snapshot.source}）';
    return '${report.message('恢复')}$origin';
  });

  Future<void> _run(
    String action,
    Future<String> Function(webdav.Client, String, String) operation,
  ) async {
    if (_busy) {
      SmartDialog.showToast('备份或恢复正在进行，请稍后重试');
      return;
    }
    _busy = true;
    try {
      final config = _getConfig();
      final client = await _connect(config);
      if (config != _getConfig()) {
        SmartDialog.showToast('WebDAV 配置已变化，请重试');
        return;
      }
      final base = '${config.directory}/';
      final message = await operation(
        client,
        '$base${_getFileName()}',
        '$base${_getLegacyFileName()}',
      );
      SmartDialog.showToast(message);
    } on FormatException catch (error) {
      SmartDialog.showToast(
        action == '备份' ? error.message : '设置文件无效或版本不受支持，未恢复',
      );
    } catch (error) {
      SmartDialog.showToast('$action失败，请检查配置、网络及文件（${error.runtimeType}）');
    } finally {
      _busy = false;
    }
  }
}
