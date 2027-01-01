import 'dart:io';

import 'package:PiliMax/common/widgets/flutter/text/text.dart' as apptext;
import 'package:PiliMax/common/widgets/pendant_avatar.dart';
import 'package:PiliMax/common/widgets/svg/level_icon.dart';
import 'package:PiliMax/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Member, ReplyInfo;
import 'package:PiliMax/pages/save_panel/view.dart';
import 'package:PiliMax/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliMax/pages/video/reply/widgets/zan_grpc.dart';
import 'package:PiliMax/pages/video/reply_reply/controller.dart';
import 'package:PiliMax/pages/video/reply_reply/tree.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/reply_author.dart';
import 'package:PiliMax/utils/reply_utils.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pilimax-tag-check-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.reply = null;
    GStorage.video = await Hive.openBox('video');
    await GStorage.setting.put(SettingBoxKey.buvid, 'test-buvid');
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  testWidgets('交换点赞点踩按钮时，计数始终跟随点赞控件', (tester) async {
    final old = ZanButtonGrpc.swapButtons.value;
    addTearDown(() => ZanButtonGrpc.swapButtons.value = old);
    ZanButtonGrpc.swapButtons.value = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ZanButtonGrpc(replyItem: ReplyInfo(like: Int64(23))),
        ),
      ),
    );
    double x(String label) => tester
        .getCenter(
          find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == label),
        )
        .dx;
    expect(x('点踩'), lessThan(x('点赞')));
    expect(x('点赞'), lessThan(tester.getCenter(find.text('23')).dx));
    ZanButtonGrpc.swapButtons.value = true;
    await tester.pump();
    expect(x('点赞'), lessThan(tester.getCenter(find.text('23')).dx));
    expect(tester.getCenter(find.text('23')).dx, lessThan(x('点踩')));
  });

  testWidgets('3831 translated message appears and can return to original', (
    tester,
  ) async {
    final item = ReplyInfo();
    item.ensureContent().message = 'original';
    item.ensureTranslatedContent().message = 'translated';
    for (final translated in [false, true, false]) {
      item.ensureReplyControl().showTranslation = translated;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ReplyItemGrpc(replyItem: item, replyLevel: 0)),
        ),
      );
      await tester.pump();
      final message = tester
          .widget<apptext.Text>(find.byType(apptext.Text))
          .textSpan!
          .toPlainText();
      expect(message, translated ? 'translated' : 'original');
    }
  });
  testWidgets('3842 actual reply header after a newly sent HTTP reply', (
    tester,
  ) async {
    final item = ReplyUtils.replyCast({
      'rpid': 31,
      'mid': 21,
      'member': {
        'mid': '21',
        'uname': 'test-user',
        'avatar': 'test-avatar',
        'level_info': {'current_level': 6},
        'vip': {'vipType': 0, 'vipStatus': 0},
        'official_verify': {'type': 0},
        'is_senior_member': 0,
        'pendant': {'image': ''},
      },
      'content': {'message': 'mock reply'},
    });
    expect(item.memberV2.basic.name, 'test-user');
    expect(item.memberV2.basic.level.toInt(), 6);
    expect(item.memberV2.basic.face, 'test-avatar');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReplyItemGrpc(replyItem: item, replyLevel: 0)),
      ),
    );
    await tester.pump();
    final rendered = [
      find.text('test-user').evaluate().length,
      tester.widget<PendantAvatar>(find.byType(PendantAvatar)).url,
      tester.widget<UserLevel>(find.byType(UserLevel)).level,
    ];
    expect(rendered, [1, 'test-avatar', 6]);
  });
  test(
    'partial V2 fields retain legacy levels and do not rewrite cached replies',
    () {
      final item = ReplyInfo(
        mid: Int64(32),
        member: Member(
          name: 'old',
          face: 'legacy-face',
          level: Int64(4),
          vipStatus: Int64.ONE,
        ),
      );
      expect(item.authorMid, Int64(32));
      expect(item.authorName, 'old');
      item.ensureMemberV2().ensureBasic()
        ..name = 'new'
        ..mid = Int64(99);
      final before = item.writeToBuffer();
      expect(item.authorMember.name, 'new');
      expect(item.authorMember.face, 'legacy-face');
      expect(item.authorMember.level, Int64(4));
      expect(item.authorMember.vipStatus, Int64.ONE);
      expect(item.authorMid, Int64(99));
      item.memberV2.basic.level = Int64.ZERO;
      expect(item.authorMember.level, Int64.ZERO);
      item.memberV2.basic.clearLevel();
      expect(item.writeToBuffer(), before);
    },
  );

  testWidgets(
    'tree menu distinguishes single and chain, hides duplicates on root and flat items',
    (tester) async {
      Get.testMode = true;
      addTearDown(Get.reset);
      final ctr = VideoReplyReplyController(
        hasRoot: true,
        id: null,
        oid: 1,
        rpid: 10,
        dialog: null,
        replyType: 1,
      );
      addTearDown(ctr.onClose);
      ReplyInfo reply(int id) =>
          ReplyInfo(id: Int64(id))..ensureContent().message = 'reply-$id';
      final root = reply(10);
      final parent = ReplyTreeNode(reply: reply(20), depth: 0);
      final leaf = ReplyTreeNode(reply: reply(30), depth: 1, parent: parent);
      leaf.reply.ensureMemberV2().ensureBasic()
        ..name = 'child'
        ..mid = Int64(123);
      final chain = ctr.getTreeParentChain(leaf, root);
      expect(chain.map((e) => e.id.toInt()), [10, 20, 30]);
      Future<void> open(
        ReplyInfo item,
        Iterable<ReplyInfo> Function()? parents,
      ) async {
        final tile = ReplyItemGrpc(
          replyItem: item,
          replyLevel: 2,
          getReplyChain: parents,
        );
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: Get.key,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (ctx) => tile.morePanel(
                      context: ctx,
                      item: item,
                      onDelete: () {},
                      isSubReply: false,
                    ),
                  ),
                  child: const Text('more'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('more'));
        await tester.pumpAndSettle();
        expect(find.text('保存评论'), findsOneWidget);
        expect(find.text('删除'), findsNothing);
      }

      for (final parents in [
        null,
        () => [root],
      ]) {
        await open(root, parents);
        expect(find.text('保存评论链'), findsNothing);
        Get.key.currentState!.pop();
        await tester.pumpAndSettle();
      }
      for (final all in [false, true]) {
        await open(leaf.reply, () => chain);
        expect(find.text('屏蔽用户'), findsOneWidget);
        expect(find.text('保存评论链'), findsOneWidget);
        await tester.tap(find.text(all ? '保存评论链' : '保存评论'));
        await tester.pumpAndSettle();
        final item = tester.widget<SavePanel>(find.byType(SavePanel)).item;
        if (all) {
          expect((item as Iterable<ReplyInfo>).map((e) => e.id.toInt()), [
            10,
            20,
            30,
          ]);
        } else {
          expect(item, same(leaf.reply));
        }
        Get.key.currentState!.pop();
        await tester.pumpAndSettle();
      }
    },
  );
}
