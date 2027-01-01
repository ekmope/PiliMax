import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/theme_utils.dart';
import 'package:hive_ce/hive.dart';
import 'package:PiliMax/http/live.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/pages/live_room/controller.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/models/common/account_type.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pilimax-live-verification-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    await GStorage.setting.put(SettingBoxKey.buvid, 'tester');
    ThemeUtils.themeMode = ThemeMode.light;
    ThemeUtils.lightTheme = ThemeData.light();
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  final beats = <(int, int, int, String)>[];
  var playing = true;
  var room = 12;
  var source = 1;
  Account login(int id) => LoginAccount.fromCookieMap({
    'SESSDATA': 'synthetic-test-session',
    'DedeUserID': '$id',
    'bili_jct': 'synthetic-test-csrf',
  });
  LiveHeartbeat heart() => LiveHeartbeat(
    isPlaying: (id, up, gen) => playing && id == room && gen == source,
    send:
        ({
          required account,
          required roomId,
          required upId,
          required sequence,
          required uuid,
          required clickId,
        }) async {
          beats.add((account.mid, roomId, sequence, uuid));
          return const Success<void>(null);
        },
  );
  setUp(() {
    final saved = Accounts.heartbeat;
    addTearDown(
      () => Accounts.accountMode[AccountType.heartbeat.index] = saved,
    );
    Accounts.accountMode[AccountType.heartbeat.index] = login(42);
    beats.clear();
    room = 12;
    source = 1;
    playing = true;
  });
  testWidgets(
    'a late exit never cancels the new room, including a return to the original room',
    (tester) async {
      final a = heart(), b = heart();
      a
        ..sync(roomId: 12, upId: 101, source: 1)
        ..sync(roomId: 12, upId: 101, source: 1);
      await tester.pump(const Duration(seconds: 60));
      room = 15;
      b.sync(roomId: 15, upId: 102, source: 1);
      a.stop();
      await tester.pump(const Duration(seconds: 61));
      room = 12;
      a.sync(roomId: 12, upId: 101, source: 2);
      source = 2;
      a.sync(roomId: 12, upId: 101, source: 2);
      await tester.pump(const Duration(seconds: 61));
      expect(beats.map((b) => (b.$2, b.$3)), [
        (12, 1),
        (12, 2),
        (15, 1),
        (15, 2),
        (12, 1),
        (12, 2),
      ]);
      expect(beats[0].$4, beats[1].$4);
      expect(beats[0].$4, isNot(beats[4].$4));
      a.stop();
      b.stop();
    },
  );
  testWidgets(
    'account and source changes, pause, missing identifiers and anonymous sessions stop reporting',
    (tester) async {
      final h = heart();
      void start() => h.sync(roomId: 12, upId: 101, source: source);
      Future<void> cycle() => tester.pump(const Duration(seconds: 61));
      h
        ..sync(roomId: 12, upId: null, source: source)
        ..sync(roomId: 12, upId: 0, source: source)
        ..sync(roomId: 12, upId: 101, source: null);
      expect(beats, isEmpty);
      start();
      playing = false;
      await cycle();
      start();
      playing = true;
      await cycle();
      expect(beats, hasLength(1));
      start();
      source++;
      await cycle();
      expect(beats, hasLength(2));
      start();
      Accounts.accountMode[AccountType.heartbeat.index] = login(59);
      await cycle();
      start();
      await cycle();
      Accounts.accountMode[AccountType.heartbeat.index] = AnonymousAccount();
      await cycle();
      start();
      await cycle();
      expect(beats.map((b) => b.$1), [42, 42, 42, 59, 59]);
      h.stop();
    },
  );
  for (final enabled in [true, false]) {
    testWidgets(
      'SC uses current fullscreen and PiP state before rebuild, enabled=$enabled',
      (tester) async {
        await tester.runAsync(
          () => GStorage.setting.put(SettingBoxKey.enableFullScreenSC, enabled),
        );
        final c = LiveRoomController('room')
          ..roomId = 99
          ..autoScroll = false
          ..scrollController = ScrollController();
        expect(c.enableFSSC, enabled);
        final p = c.plPlayerController;
        p
          ..showDanmaku = true
          ..isDesktopPip = false;
        p.isFullScreen.value = false;
        void publish(int id) {
          final t = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          c.handleLiveMessage({
            'cmd': 'SUPER_CHAT_MESSAGE',
            'data': {
              'id': id,
              'uid': 22,
              'price': 15,
              'start_time': t,
              'end_time': t + 60,
              'message': 'abc',
              'user_info': {'face': '', 'uname': 'author'},
              'token': '',
              'ts': t,
            },
          });
          expect(c.superChatMsg.first.id, id);
        }

        publish(100);
        expect(c.fsSC.value, null);
        p.isFullScreen.value = true;
        publish(101);

        expect(c.fsSC.value?.id, enabled ? 101 : null);
        publish(102);
        expect(c.fsSC.value?.id, enabled ? 102 : null);
        if (enabled) {
          expect(
            c.fsSC.value!.endTime -
                DateTime.now().millisecondsSinceEpoch ~/ 1000,
            inInclusiveRange(9, 10),
          );
        }
        c.fsSC.value = null;
        p.isFullScreen.value = false;
        publish(103);
        expect(c.fsSC.value, isNull);
        p.isDesktopPip = true;
        publish(104);
        expect(c.fsSC.value?.id, enabled ? 104 : null);
        c.fsSC.value = null;
        p.isNativePip.value = true;
        publish(105);
        expect(c.fsSC.value, isNull);
        p.isNativePip.value = false;
        p.showDanmaku = false;
        publish(106);
        expect(c.fsSC.value, isNull);
        expect(c.superChatMsg.map((m) => m.id), [
          106,
          105,
          104,
          103,
          102,
          101,
          100,
        ]);
        p
          ..isDesktopPip = false
          ..showDanmaku = true;
        c.onClose();
      },
    );
  }
}
