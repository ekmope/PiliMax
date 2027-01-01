import 'dart:convert' show jsonDecode;

import 'package:PiliMax/models/login/model.dart';

typedef LoginCaptcha = ({String gt, String challenge, String? token});

bool isMissingCaptchaConfig(String response) {
  var data = response.trim();
  if (data.startsWith('(') && data.endsWith(')')) {
    data = data.substring(1, data.length - 1);
  }
  try {
    final config = jsonDecode(data);
    return config is Map &&
        config['status'] == 'error' &&
        config['error_code'] == 'error_34';
  } catch (_) {
    return false;
  }
}

LoginCaptcha? parseLoginCaptcha(Object? data) {
  if (data is! Map) return null;
  final gt = data['gee_gt'];
  final challenge = data['gee_challenge'];
  final token = data['recaptcha_token'];
  if (gt is! String ||
      gt.isEmpty ||
      challenge is! String ||
      challenge.isEmpty ||
      token is! String ||
      token.isEmpty) {
    return null;
  }
  return (gt: gt, challenge: challenge, token: token);
}

Future<LoginCaptcha?> resolveLoginCaptcha(
  LoginCaptcha current, {
  required Future<bool> Function(String gt) isUnavailable,
  required Future<LoginCaptcha?> Function() refresh,
}) async {
  if (!await isUnavailable(current.gt)) return current;

  // A gt belongs to its challenge/token. Refresh the entire registration once.
  final updated = await refresh();
  if (updated == null || await isUnavailable(updated.gt)) return null;
  return updated;
}

/// Shared by the web, Linux and iOS dialog results. Validate the whole response
/// before publishing any field, and discard results from a replaced session.
bool applyLoginCaptchaResult(
  CaptchaDataModel target,
  LoginCaptcha session,
  Map<String, dynamic> response, {
  required bool isV4,
  required String? originalToken,
}) {
  if (target.token != originalToken) return false;
  String? field(String key) {
    final value = response[key];
    return value is String && value.trim().isNotEmpty ? value : null;
  }

  final validate = isV4 ? null : field('geetest_validate');
  final seccode = isV4 ? null : field('geetest_seccode');
  final lot = isV4 ? field('lot_number') : null;
  final output = isV4 ? field('captcha_output') : null;
  final token = isV4 ? field('pass_token') : null;
  final time = isV4 ? field('gen_time') : null;
  if (isV4
      ? lot == null || output == null || token == null || time == null
      : validate == null || seccode == null) {
    return false;
  }
  target
    ..token = session.token
    ..geetest = GeetestData(
      gt: session.gt,
      challenge: isV4
          ? session.challenge
          : field('geetest_challenge') ?? session.challenge,
    )
    ..validate = validate
    ..seccode = seccode
    ..lotNumber = lot
    ..captchaOutput = output
    ..passToken = token
    ..genTime = time;
  return true;
}
