import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:PiliMax/pilimax/forks/services/audio_session.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';

class _Session implements AudioSession {
  final events = StreamController<AudioInterruptionEvent>.broadcast();
  final routes = StreamController<void>.broadcast();
  final activations = <bool>[];
  bool grant = true;
  @override
  Future<void> configure(AudioSessionConfiguration c) async {}
  @override
  Stream<AudioInterruptionEvent> get interruptionEventStream => events.stream;
  @override
  Stream<void> get becomingNoisyEventStream => routes.stream;
  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName == #setActive) {
      activations.add(i.positionalArguments.first as bool);
      return Future.value(grant);
    }
    return super.noSuchMethod(i);
  }

  Future<void> event(
    bool begin, [
    AudioInterruptionType type = AudioInterruptionType.pause,
  ]) async {
    events.add(AudioInterruptionEvent(begin, type));
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> noisy() async {
    routes.add(null);
    await Future<void>.delayed(Duration.zero);
  }
}

class _Playback {
  bool playing = true;
  int revision = 0;
  int interrupts = 0, plays = 0, pauses = 0;
  final ducks = <bool>[];
  Completer<void>? delaying;
  late final client = AudioFocusClient(
    revision: () => revision,
    isPlaying: () => playing,
    play: () async {
      plays++;
      revision++;
      playing = true;
    },
    pause: () async {
      pauses++;
      revision++;
      playing = false;
    },
    pauseForInterruption: () async {
      interrupts++;
      await delaying?.future;
      playing = false;
    },
    duck: (begin) async {
      ducks.add(begin);
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Session session;
  late _Playback audio;
  late AudioSessionHandler handler;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pilimax-focus-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  setUp(() async {
    session = _Session();
    audio = _Playback();
    handler = AudioSessionHandler(audioSession: session)
      ..attachAudio(audio.client);
    await Future<void>.delayed(Duration.zero);
  });
  tearDown(() async {
    await session.events.close();
    await session.routes.close();
  });

  test(
    'independent player pauses, resumes once and pauses on unplug',
    () async {
      await session.event(true);
      await session.event(true);
      await session.event(false);
      await session.event(false);
      await session.noisy();
      await session.noisy();
      expect([audio.interrupts, audio.plays, audio.pauses], [1, 1, 1]);
    },
  );
  for (final reason in ['manual', 'unplug', 'switch', 'close', 'new owner']) {
    test('no resume after $reason during the interruption', () async {
      await session.event(true);
      switch (reason) {
        case 'manual':
          await audio.client.pause();
        case 'unplug':
          await session.noisy();
        case 'switch':
          audio.revision++;
        case 'close':
          await handler.detachAudio(audio.client);
        case 'new owner':
          final second = _Playback();
          handler.attachAudio(second.client);
          await handler.detachAudio(audio.client);
          await session.noisy();
          expect(second.pauses, 1);
      }
      await session.event(false);
      expect(audio.plays, 0);
    });
  }
  test(
    'duck events do not clear a pending pause or multiply the volume',
    () async {
      await session.event(true, AudioInterruptionType.duck);
      await session.event(true, AudioInterruptionType.duck);
      await session.event(true);
      await session.event(false, AudioInterruptionType.duck);
      await session.event(false, AudioInterruptionType.duck);
      await session.event(false);
      expect(audio.ducks, [true, false]);
      expect(audio.plays, 1);
    },
  );
  test(
    'an early end waits for asynchronous pause and rechecks intent',
    () async {
      audio.delaying = Completer<void>();
      await session.event(true);
      await session.event(false);
      await session.event(false);
      expect(audio.plays, 0);
      audio.delaying!.complete();
      await Future<void>.delayed(Duration.zero);
      expect(audio.plays, 1);
    },
  );
  test('only the current session can request or abandon focus', () async {
    final stale = handler.setAudioActive(audio.client, true);
    audio.revision++;
    expect(await stale, false);
    expect(await handler.setAudioActive(audio.client, true), true);
    final replacement = _Playback();
    handler.attachAudio(replacement.client);
    await handler.detachAudio(audio.client);
    expect(await handler.setAudioActive(audio.client, false), false);
    await handler.setActive(false);
    expect(session.activations, [true]);
    session.grant = false;
    expect(await handler.setAudioActive(replacement.client, true), false);
    await handler.detachAudio(replacement.client);
    expect(session.activations, [true, true, false]);
  });
}
