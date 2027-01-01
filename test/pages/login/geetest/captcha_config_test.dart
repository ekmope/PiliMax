import 'package:PiliMax/models/login/captcha_config.dart';
import 'package:PiliMax/models/login/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const original = (
    gt: 'old-gt',
    challenge: 'old-challenge',
    token: 'old-token',
  );
  const updated = (
    gt: 'new-gt',
    challenge: 'new-challenge',
    token: 'new-token',
  );

  test('production result parser accepts complete v3 and v4 and clears stale fields', () {
    final target = CaptchaDataModel(token: original.token, passToken: 'stale');
    final v3 = {'geetest_validate': 'v', 'geetest_seccode': 's'};
    expect(
      applyLoginCaptchaResult(
        target,
        updated,
        v3,
        isV4: false,
        originalToken: original.token,
      ),
      isTrue,
    );
    expect(target.geetest?.challenge, updated.challenge);
    expect(target.token, updated.token);
    expect(target.passToken, isNull);
    expect(
      applyLoginCaptchaResult(
        target,
        updated,
        {...v3, 'geetest_challenge': 'reply'},
        isV4: false,
        originalToken: updated.token,
      ),
      isTrue,
    );
    expect(target.geetest?.challenge, 'reply');
    final v4 = {
      'lot_number': 'l',
      'pass_token': 'p',
      'gen_time': 'g',
      'captcha_output': 'o',
    };
    expect(
      applyLoginCaptchaResult(
        target,
        updated,
        v4,
        isV4: true,
        originalToken: updated.token,
      ),
      isTrue,
    );
    expect(target.passToken, 'p');
    expect(target.validate, isNull);
    expect(target.geetest?.challenge, updated.challenge);
  });

  test('production result parser rejects partial or superseded results before mutation', () {
    final target = CaptchaDataModel(token: updated.token);
    for (final (isV4, fields) in [
      (
        true,
        {
          'lot_number': 'l',
          'pass_token': 'p',
          'gen_time': 'g',
          'captcha_output': 'o',
        },
      ),
      (false, {'geetest_validate': 'v', 'geetest_seccode': 's'}),
    ]) {
      expect(
        applyLoginCaptchaResult(
          target,
          original,
          fields,
          isV4: isV4,
          originalToken: original.token,
        ),
        isFalse,
      );
      for (final key in fields.keys) {
        for (final invalid in [null, 1, ' ', '']) {
          expect(
            applyLoginCaptchaResult(
              target,
              updated,
              {...fields, key: invalid},
              isV4: isV4,
              originalToken: updated.token,
            ),
            isFalse,
          );
        }
      }
    }
    expect(target.token, updated.token);
    expect(target.geetest, isNull);
  });

  test(
    'recognizes error_34 in JSON and the gettype parenthesized response',
    () {
      const error = '{"status":"error","error_code":"error_34"}';
      expect(isMissingCaptchaConfig(error), isTrue);
      expect(isMissingCaptchaConfig(' ($error) '), isTrue);
    },
  );

  test(
    'does not refresh for success, other errors, or malformed responses',
    () {
      for (final response in [
        '{"status":"success","data":{"type":"fullpage"}}',
        '{"status":"error","error_code":"error_21"}',
        '{"status":"success","error_code":"error_34"}',
        'null',
        '<html>Network error</html>',
      ]) {
        expect(isMissingCaptchaConfig(response), isFalse);
      }
    },
  );

  test('requires a complete fresh registration', () {
    final data = {
      'gee_gt': updated.gt,
      'gee_challenge': updated.challenge,
      'recaptcha_token': updated.token,
    };
    expect(parseLoginCaptcha(data), updated);
    expect(parseLoginCaptcha(null), isNull);
    for (final key in data.keys) {
      expect(parseLoginCaptcha({...data}..remove(key)), isNull);
      expect(parseLoginCaptcha({...data, key: ''}), isNull);
      expect(parseLoginCaptcha({...data, key: 1}), isNull);
    }
  });

  test('preserves a usable registration without refreshing', () async {
    final result = await resolveLoginCaptcha(
      original,
      isUnavailable: (_) async => false,
      refresh: () => throw StateError('Must not refresh a usable registration'),
    );
    expect(result, original);
  });

  test('refreshes gt, challenge, and token together after error_34', () async {
    var refreshCount = 0;
    final checked = <String>[];
    final result = await resolveLoginCaptcha(
      original,
      isUnavailable: (gt) async {
        checked.add(gt);
        return gt == original.gt;
      },
      refresh: () async {
        refreshCount++;
        return updated;
      },
    );
    expect(result, updated);
    expect(checked, [original.gt, updated.gt]);
    expect(refreshCount, 1);
  });

  test(
    'stops after one refresh when the fresh gt is still unavailable',
    () async {
      var refreshCount = 0;
      var checkCount = 0;
      final result = await resolveLoginCaptcha(
        original,
        isUnavailable: (_) async {
          checkCount++;
          return true;
        },
        refresh: () async {
          refreshCount++;
          return updated;
        },
      );
      expect(result, isNull);
      expect(refreshCount, 1);
      expect(checkCount, 2);
    },
  );

  test('does not reuse the old registration when refresh fails', () async {
    final checked = <String>[];
    final result = await resolveLoginCaptcha(
      original,
      isUnavailable: (gt) async {
        checked.add(gt);
        return true;
      },
      refresh: () async => null,
    );
    expect(result, isNull);
    expect(checked, [original.gt]);
  });
}
