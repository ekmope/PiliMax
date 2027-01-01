import 'dart:io';

Never _fail(String message) {
  stderr.writeln('Setting default validation failed: $message');
  exit(1);
}

Set<String> _settingKeyNames(String source) => RegExp(
  r'setKey:\s*SettingBoxKey\.(\w+)',
).allMatches(source).map((match) => match.group(1)!).toSet();

String _normalizedDefaultFor(String source, String getter) {
  final getterMatch = RegExp(
    'static bool get $getter\\s*=>\\s*([\\s\\S]*?);',
  ).firstMatch(source);
  if (getterMatch == null) {
    _fail('Pref.$getter getter was not found');
  }
  final getterBody = getterMatch.group(1)!;
  final defaultMatch = RegExp(
    r'defaultValue:\s*([^,\n\r\)]+)',
  ).firstMatch(getterBody);
  if (defaultMatch == null) {
    _fail('Pref.$getter does not declare a defaultValue');
  }
  return defaultMatch.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim();
}

void main() {
  final settingDirectories = <Directory>[
    Directory('lib/pages/setting'),
    Directory('lib/pilimax/pages/setting'),
  ].where((directory) => directory.existsSync()).toList();
  if (settingDirectories.isEmpty) {
    _fail('run this command from the repository root');
  }

  final settingSource = settingDirectories
      .expand((directory) => directory.listSync(recursive: true))
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .map((file) => file.readAsStringSync())
      .join('\n');
  if (RegExp(r'\bdefaultVal\s*:').hasMatch(settingSource)) {
    _fail('settings UI contains a separate defaultVal');
  }

  final modelUiKeys = _settingKeyNames(settingSource);
  // Dedicated settings pages may render a real Switch directly instead of
  // going through SwitchModel(setKey: ...). Keep those keys explicit so this
  // check still catches stale generic readers without rejecting valid pages.
  const specializedUiKeys = <String>{
    'enableFullScreenSC',
    'danmakuFilterEnabled',
  };
  final uiKeys = {...modelUiKeys, ...specializedUiKeys};
  final prefSource = File('lib/utils/storage_pref.dart').readAsStringSync();
  final registryStart = prefSource.indexOf('_boolSettingReaders');
  final registryEnd = prefSource.indexOf(
    'static Iterable<String> get settingBoolKeys',
  );
  if (registryStart < 0 || registryEnd <= registryStart) {
    _fail('Pref boolean setting registry was not found');
  }
  final registrySource = prefSource.substring(registryStart, registryEnd);
  const aliases = <String, String>{
    'enableAutoEnter': 'autoEnterFullScreen',
    'enableAutoExit': 'autoExitFullscreen',
    'enableHotKey': 'enableTrending',
  };
  final registeredKeys = <String>{};
  final registrations = RegExp(
    r'SettingBoxKey\.(\w+)\s*:\s*\(\s*\)\s*=>\s*(\w+)\s*[,}]',
  ).allMatches(registrySource);
  for (final entry in registrations) {
    final key = entry.group(1)!;
    final getter = entry.group(2)!;
    if (!registeredKeys.add(key)) _fail('duplicate Pref reader for $key');
    final expected = aliases[key] ?? key;
    if (getter != expected) {
      _fail('$key uses Pref.$getter, expected Pref.$expected');
    }
    if (!RegExp('static\\s+bool\\s+get\\s+$getter\\b').hasMatch(prefSource)) {
      _fail('Pref.$getter boolean getter was not found');
    }
  }
  if (registeredKeys.length !=
      RegExp(r'SettingBoxKey\.\w+\s*:').allMatches(registrySource).length) {
    _fail('unrecognized boolean reader format');
  }

  final unregistered = uiKeys.difference(registeredKeys);
  final stale = registeredKeys.difference(uiKeys);
  if (unregistered.isNotEmpty) {
    _fail('UI keys missing Pref readers: ${unregistered.toList()..sort()}');
  }
  if (stale.isNotEmpty) {
    _fail('Pref readers without UI switches: ${stale.toList()..sort()}');
  }

  // Keep this review list synchronized with Pref defaults. Values that are
  // shared with upstream or fall back to PiliNara are intentional here.
  const reviewedDefaults = <String, String>{
    'enableCommAntifraud': 'false',
    'biliSendCommAntifraud': 'false',
    'enableCreateDynAntifraud': 'false',
    'enableSponsorBlock': 'true',
    'enableLocalAdDetection': 'false',
    'localAdAutoSkip': 'false',
    'autoUpdate': 'true',
    'autoPlayEnable': 'false',
    'enableOnlineTotal': 'false',
    'enableAi': 'false',
    'antiGoodsDyn': 'false',
    'removeBlockedDyn': 'false',
    'removeOnlyFansVideoDyn': 'false',
    'antiGoodsReply': 'false',
    'enableQuickDouble': 'true',
    'autoPiP': 'false',
    'enableInAppPip': 'true',
    'enableInAppPipToSystemPip': 'true',
    'dynamicsCategoryTabBar': 'false',
    'slideDismissReplyPage': 'Platform.isIOS',
    'floatingNavBar': 'false',
    'showCacheBtn': 'true',
    'showImageViewProgress': 'true',
    'enableLongPressSpeedLock': 'true',
    'danmakuFilterEnabled': 'true',
  };
  for (final entry in reviewedDefaults.entries) {
    final actual = _normalizedDefaultFor(prefSource, entry.key);
    if (actual != entry.value) {
      _fail(
        'Pref.${entry.key} default is $actual; expected ${entry.value}',
      );
    }
  }

  stdout.writeln(
    'Validated ${uiKeys.length} UI-to-getter mappings and '
    '${reviewedDefaults.length} reviewed default values.',
  );
}
