import 'package:PiliMax/utils/app_scheme.dart';
import 'package:PiliMax/utils/reply_scheme_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'explicit invalid comment ids reject web, app and clipboard video paths',
    () async {
      for (final key in [rootRpIdKey, secondRpIdKey]) {
        for (final value in [
          '',
          '-1',
          '0',
          '9223372036854775808',
          '2.1',
          'abc',
          '0x10',
          '%2B1',
          '%201',
          '0&$key=123',
        ]) {
          final args = '$key=$value';
          final web = 'https://www.bilibili.com/video/av123?$args';
          for (final link in [
            web,
            'bilibili://video/123?cid=45&$args',
            'bilibili://following/detail/123?$args',
            'https://t.bilibili.com/123?$args',
          ]) {
            expect(
              await PiliScheme.routePushFromUrl(link),
              isFalse,
              reason: link,
            );
          }
          expect(
            await PiliScheme.openClipboardVideo(
              web,
              off: false,
              canNavigate: () => fail('must reject before navigation'),
            ),
            isFalse,
          );
        }
      }
      for (final link in [
        'https://www.bilibili.com/h5/comment/sub?oid=5&root=0',
        'bilibili://comment/detail/1/5/6?anchor=-2',
      ]) {
        expect(await PiliScheme.routePushFromUrl(link), isFalse, reason: link);
      }
      await Future<void>.delayed(Duration.zero);
    },
  );

  testWidgets(
    'a normal video and a deep link install the correct route and targets',
    (tester) async {
      Get.testMode = true;
      addTearDown(Get.reset);
      final calls = <Map>[];
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: Get.key,
          navigatorObservers: [GetObserver(null, Get.routing)],
          home: const Scaffold(),
          onGenerateRoute: (settings) {
            expect(settings.name, '/videoV');
            calls.add(settings.arguments as Map);
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(),
            );
          },
        ),
      );
      for (final (root, second) in [
        (null, null),
        (12, null),
        (12, 9223372036854775807),
      ]) {
        final query = [
          'cid=45',
          if (root != null) '$rootRpIdKey=$root',
          if (second != null) '$secondRpIdKey=$second',
        ].join('&');
        expect(
          await PiliScheme.routePushFromUrl('bilibili://video/123?$query'),
          isTrue,
        );
        await tester.pumpAndSettle();
        expect(calls.last['cid'], 45);
        expect(calls.last['rpid'], root);
        expect(calls.last[rootRpIdKey], root);
        expect(calls.last[secondRpIdKey], second);
        Get.key.currentState!.pop();
        await tester.pumpAndSettle();
      }
      expect(calls, hasLength(3));
      expect(tester.takeException(), isNull);
    },
  );

  test('invalid external routes fail closed without async errors', () async {
    for (final url in [
      '%',
      'bilibili://comment/detail/17/832703053858603029',
      'bilibili://comment/detail/17/-1/238686570016',
      'bilibili://comment/detail/17/9223372036854775808/1',
      'bilibili://video/123?cid=-1',
      'https://www.bilibili.com/video/av123?comment_root_id=-1',
    ]) {
      expect(
        await PiliScheme.routePushFromUrl(url),
        isFalse,
        reason: url,
      );
    }
  });

  test(
    'invalid vote id is rejected without opening a fallback route',
    () async {
      for (final voteId in ['-1', '0', '9223372036854775808']) {
        expect(
          await PiliScheme.routePushFromUrl(
            'https://t.bilibili.com/vote/h5/index?vote_id=$voteId',
            selfHandle: true,
          ),
          isFalse,
          reason: voteId,
        );
      }
    },
  );

  test('clipboard video rejects a malformed authority', () async {
    var navigationChecked = false;

    expect(
      await PiliScheme.openClipboardVideo(
        'https://[invalid]/video/av1',
        off: false,
        canNavigate: () {
          navigationChecked = true;
          return true;
        },
      ),
      isFalse,
    );
    expect(navigationChecked, isFalse);
  });
}
