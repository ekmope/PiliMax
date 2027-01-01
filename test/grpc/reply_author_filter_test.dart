import 'dart:io';

import 'package:PiliMax/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:PiliMax/grpc/reply.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/pilimax/utils/filter_pattern_compiler.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('pilimax-reply-author-');
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.localCache = await Hive.openBox<dynamic>('localcache');
    GStorage.video = await Hive.openBox<dynamic>('video');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  setUp(() {
    GlobalData()
      ..blackMids = {}
      ..whitelistMids = {}
      ..remarkMids = {};
    ReplyGrpc.antiGoodsReply = false;
  });

  test(
    'matches the original nickname independently of body and local remarks',
    () {
      _resetFilters();
      GlobalData().remarkMids = {1: 'blocked-name'};
      expect(ReplyGrpc.needRemoveGrpc(_reply('clean', 'clean')), isFalse);
      expect(ReplyGrpc.needRemoveGrpc(_reply('BLOCKED-NAME', 'clean')), isTrue);
      expect(
        ReplyGrpc.needRemoveGrpc(_reply('clean', 'blocked-name')),
        isFalse,
      );
    },
  );

  test(
    'preserves whitelist and UP-owner exemptions and explicit block priority',
    () {
      _resetFilters();
      final reply = _reply('blocked-name', 'clean');
      GlobalData().whitelistMids = {1: 'allowed'};
      expect(ReplyGrpc.needRemoveGrpc(reply), isFalse);
      ReplyGrpc.replyBlockedMids = {1: 'blocked'};
      expect(ReplyGrpc.needRemoveGrpc(reply), isTrue);
      ReplyGrpc.replyBlockedMids = {};
      GlobalData().whitelistMids = {};
      ReplyGrpc.keepUpOwnerReply = true;
      expect(ReplyGrpc.needRemoveGrpc(reply, upMid: Int64.ONE), isFalse);
      GlobalData().blackMids = {1};
      expect(ReplyGrpc.needRemoveGrpc(reply, upMid: Int64.ONE), isTrue);
    },
  );

  test('V2 author identity drives name, level, block and UP checks', () {
    _resetFilters();
    final reply = _reply('legacy', 'clean');
    reply.ensureMemberV2().ensureBasic()
      ..mid = Int64(9)
      ..name = 'blocked-name'
      ..level = Int64(6);
    expect(ReplyGrpc.needRemoveGrpc(reply), isTrue);
    ReplyGrpc.keepUpOwnerReply = true;
    expect(ReplyGrpc.needRemoveGrpc(reply, upMid: Int64(9)), isFalse);
    reply.memberV2.basic.name = 'clean';
    ReplyGrpc.replyMinLevel = 5;
    expect(ReplyGrpc.needRemoveGrpc(reply), isFalse);
    ReplyGrpc.replyBlockedMids = {9: 'blocked'};
    expect(ReplyGrpc.needRemoveGrpc(reply, upMid: Int64(9)), isTrue);
  });

  test('empty nicknames do not match an all-matching author pattern', () {
    _resetFilters();
    ReplyGrpc.replyUpNameRegExp = FilterPatternCompiler.compileRules(['.*']);
    expect(ReplyGrpc.needRemoveGrpc(_reply('', 'clean')), isFalse);
    expect(ReplyGrpc.needRemoveGrpc(_reply('someone', 'clean')), isTrue);
  });
}

void _resetFilters() {
  ReplyGrpc.antiGoodsReply = false;
  ReplyGrpc.replyBlockedMids = {};
  ReplyGrpc.replyMinLevel = 0;
  ReplyGrpc.keepUpOwnerReply = false;
  ReplyGrpc.keepUpTopReply = false;
  ReplyGrpc.keepUpLikeReply = false;
  ReplyGrpc.keepUpReplyReply = false;
  ReplyGrpc.blockAtOnlyReply = false;
  ReplyGrpc.blockReplyAtCount = null;
  ReplyGrpc.enableFilter = false;
  ReplyGrpc.replyUpNameRegExp = FilterPatternCompiler.compileRules([
    'blocked-name',
  ]);
  ReplyGrpc.enableUpNameFilter = true;
}

ReplyInfo _reply(String name, String message) => ReplyInfo(
  mid: Int64.ONE,
  member: Member(mid: Int64.ONE, name: name),
  content: Content(message: message),
);
