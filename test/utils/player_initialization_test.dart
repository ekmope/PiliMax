import 'dart:io';

import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pilimax-player-test-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('a stale route cannot clear the next playback owner', () {
    const next = (tag: 'next', type: String);
    const old = (tag: 'old', type: String);
    addTearDown(() => PlPlayerController.setPlayCallBack(null));
    PlPlayerController.setPlayCallBack(() async {}, playOwner: next);
    PlPlayerController.getInstance().onPopInvokedWithResult(
      true,
      null,
      owner: old,
    );
    PlPlayerController.clearPlayCallbackFor(old);
    expect(PlPlayerController.playOwner, next);
    PlPlayerController.clearPlayCallbackFor(next);
    expect(PlPlayerController.playOwner, isNull);
  });

  test(
    'overlay can check completion and handle taps before player creation',
    () async {
      final controller = PlPlayerController.getInstance();
      expect(controller.videoPlayerController, isNull);
      expect(controller.isCompleted, isFalse);
      await controller.onDoubleTapCenter();
    },
  );
}
