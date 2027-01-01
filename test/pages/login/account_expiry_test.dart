import 'package:PiliMax/common/widgets/radio_widget.dart';
import 'package:PiliMax/pages/login/controller.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final now = DateTime(2027, 1, 31, 23, 58);
  final login = LoginAccount.fromCookieMap({
    'DedeUserID': '123',
    'SESSDATA': 'synthetic-session',
    'bili_jct': 'synthetic-csrf',
  });
  String? label(DateTime? date) {
    login.expiresAt = date == null ? null : date.millisecondsSinceEpoch ~/ 1000;
    return LoginPageController.accountExpiryLabel(login, now: now);
  }

  test('expiry is relative to the local calendar and exact instant', () {
    expect(label(DateTime(2027, 2, 20)), '20 天后到期');
    expect(label(DateTime(2027, 2)), '明天到期');
    expect(label(DateTime(2027, 1, 31, 23, 59)), '今天到期');
    expect(label(now), '已过期');
    expect(label(DateTime(2027, 1, 31, 23, 57)), '已过期');
    expect(label(DateTime(2026, 12)), '已过期');
    expect(label(null), isNull);
    for (final invalid in [-1, 0, 9223372036854775807]) {
      login.expiresAt = invalid;
      expect(LoginPageController.accountExpiryLabel(login), isNull);
    }
    expect(LoginPageController.accountExpiryLabel(AnonymousAccount()), isNull);
  });

  testWidgets('quick selector displays only the ID and relative expiry', (
    tester,
  ) async {
    Account? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 180,
            child: RadioGroup<Account>(
              groupValue: AnonymousAccount(),
              onChanged: (value) => picked = value,
              child: RadioWidget<Account>(
                value: login,
                title: login.mid.toString(),
                subtitle: label(DateTime(2027, 2)),
                mainAxisSize: MainAxisSize.max,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('123'), findsOneWidget);
    expect(find.textContaining('synthetic'), findsNothing);
    await tester.tap(find.text('明天到期'));
    await tester.pump();
    expect(picked, same(login));
    expect(tester.takeException(), isNull);
  });
}
