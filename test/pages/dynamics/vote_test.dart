import 'dart:typed_data';

import 'package:PiliMax/common/widgets/image/network_img_layer.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/models/dynamics/vote_model.dart';
import 'package:PiliMax/models_new/followee_votes/vote.dart';
import 'package:PiliMax/pages/dynamics/widgets/vote.dart';
import 'package:PiliMax/pages/dynamics/widgets/vote_layout.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  tearDown(() {
    Accounts.accountMode[0] = AnonymousAccount();
    Get.reset();
  });

  test('vote author accepts numeric strings and falls back to uid', () {
    for (final (publisher, id) in [
      ('123', 123),
      (345, 345),
      (null, 12),
      ('bad', 12),
      (0, 12),
    ]) {
      expect(
        VoteInfo.fromJson({'vote_publisher': publisher, 'uid': '12'}).uid,
        id,
      );
    }
  });

  testWidgets('tight vote hosts center content and respect remaining height', (
    tester,
  ) async {
    for (final size in [
      const Size(800, 600),
      const Size(800, 340),
      const Size(260, 120),
    ]) {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const left = SizedBox(
        width: double.infinity,
        height: 130,
        child: Text('left'),
      );
      const right = SizedBox(
        width: double.infinity,
        height: 110,
        child: Text('right'),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: VoteLayout(left: left, right: right),
        ),
      );
      final outer = tester.getRect(find.byType(VoteLayout));
      final l = tester.getRect(find.byWidget(left));
      final r = tester.getRect(find.byWidget(right));
      expect(outer.size, size);
      expect(l.left, size.width > 600 ? 100 : 0);
      expect(r.right, outer.right - l.left);
      expect(r.bottom, lessThanOrEqualTo(outer.bottom));
      if (size.height == 340) {
        expect(r.left - l.right, 12);
        expect(r.top, l.top);
      } else {
        expect(r.top, l.bottom);
        if (size.height == 120) expect(r.height, 0);
      }
      expect(tester.takeException(), isNull);
    }
  });

  for (final (width, height, scale, uid, face, show) in [
    (236, 460, 2.0, 23, 'https://example.invalid/avatar', true),
    (280, 480, 1.0, 43, 'https://example.invalid/avatar', true),
    (320, 520, 1.8, 123, ' //example.invalid/avatar ', true),
    (565, 300, 1.0, 12, 'https://example.invalid/avatar', true),
    (320, 520, 1.0, 0, 'https://example.invalid/avatar', false),
    (320, 520, 1.0, 12, '', false),
    (320, 520, 1.0, 12, 'not an image', false),
  ]) {
    testWidgets('publisher link with $width x $height, uid=$uid, face=$face', (
      tester,
    ) async {
      Get.testMode = true;
      Accounts.accountMode[0] = LoginAccount.fromCookieMap({
        'DedeUserID': '42',
        'SESSDATA': 'synthetic-session',
        'bili_jct': 'synthetic-csrf',
      });
      final routed = <String?>[];
      final title = '这是一个很长的投票标题' * 8;
      final data = VoteInfo.fromJson({
        'vote_id': 123,
        'title': title,
        if (width == 280) 'desc': '详细说明' * 40,
        'vote_publisher': uid,
        'face': face,
        'end_time':
            DateTime.now()
                .add(const Duration(days: 2))
                .millisecondsSinceEpoch ~/
            1000,
        'options': [
          for (int i = 1; i <= 5; i++)
            {'opt_idx': i, 'opt_desc': 'choice$i', 'cnt': i},
        ],
        'choice_cnt': 2,
      });
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: Get.key,
          navigatorObservers: [GetObserver(null, Get.routing)],
          onGenerateRoute: (settings) {
            routed.add(settings.name);
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(),
            );
          },
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: SizedBox(
                width: width.toDouble(),
                height: height.toDouble(),
                child: VotePanel(
                  voteInfo: data,
                  onVote: (_, _) => throw StateError('unexpected submission'),
                  loadFolloweeVotes: ({required voteId}) async => Success([
                    for (int i = 1; i <= 4; i++)
                      FolloweeVote.fromJson({
                        'uid': i,
                        'name': 'voter$i',
                        'face': '',
                        'votes': [i],
                        'ctime': 0,
                      }),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      final image = find.byWidgetPredicate(
        (w) => w is NetworkImgLayer && w.width == 26,
      );
      expect(image, show ? findsOneWidget : findsNothing);
      expect(
        tester.widget<Text>(find.text(title)).overflow,
        TextOverflow.ellipsis,
      );
      expect(find.text(' 匿名'), findsOneWidget);
      expect(find.byType(NetworkImgLayer), findsNWidgets(show ? 4 : 3));
      await tester.tap(find.byIcon(Icons.keyboard_arrow_right));
      await tester.pumpAndSettle();
      expect(find.text('关注的人的投票'), findsOneWidget);
      expect(find.textContaining('voter4', findRichText: true), findsOneWidget);
      Get.key.currentState!.pop();
      await tester.pumpAndSettle();
      if (show) {
        await tester.tap(image);
        await tester.pumpAndSettle();
        expect(routed, ['/member?mid=$uid']);
      } else {
        expect(routed, isEmpty);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
