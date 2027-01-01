import 'dart:async' show unawaited;
import 'dart:io';

import 'package:PiliMax/plugin/pl_player/controller.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:audio_session/audio_session.dart';

/// Only the currently bound independent player may receive system events.
/// [revision] changes with every explicit play, pause or source change.
class AudioFocusClient {
  const AudioFocusClient({
    required this.revision,
    required this.isPlaying,
    required this.pauseForInterruption,
    required this.pause,
    required this.play,
    required this.duck,
  });

  final int Function() revision;
  final bool Function() isPlaying;
  final Future<void> Function() pauseForInterruption;
  final Future<void> Function() pause;
  final Future<void> Function() play;
  final Future<void> Function(bool begin) duck;
}

class AudioSessionHandler {
  late AudioSession session;
  late final Future<void> _initialized;
  Future<void> _operationQueue = Future<void>.value();
  bool _playInterrupted = false;
  bool _forceMixWithOthers = false;

  bool get mixWithOthers => Pref.mixWithOthers || _forceMixWithOthers;

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final run = _operationQueue.then<T>(
      (_) => operation(),
      onError: (Object _, StackTrace _) => operation(),
    );
    _operationQueue = run.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return run;
  }

  AudioFocusClient? _audio;
  ({int revision, Future<void> pause})? _interrupted;
  bool _ducked = false;

  void attachAudio(AudioFocusClient client) {
    if (identical(_audio, client)) return;
    _playInterrupted = false;
    _interrupted = null;
    _ducked = false;
    _audio = client;
  }

  Future<void> detachAudio(AudioFocusClient client) async {
    if (!identical(_audio, client)) return;
    _audio = null;
    _interrupted = null;
    _ducked = false;
    await _enqueue(() async {
      await _initialized;
      if (_audio == null &&
          PlPlayerController.instance?.hasPlaybackIntent != true) {
        await session.setActive(false);
      }
    });
  }

  Future<bool> setAudioActive(AudioFocusClient client, bool active) {
    final revision = client.revision();
    bool current() =>
        identical(client, _audio) && client.revision() == revision;
    if (current()) _interrupted = null;
    return _enqueue(() async {
      await _initialized;
      if (!current()) return false;
      final accepted = await session.setActive(active);
      return accepted && current();
    });
  }

  Future<bool> setActive(bool active) {
    return _enqueue(() async {
      await _initialized;
      // An old video route may finish disposing after audio has taken over.
      if (_audio != null && !active) return true;
      return session.setActive(active);
    });
  }

  AudioSessionHandler({AudioSession? audioSession}) {
    _initialized = _initSession(audioSession);
  }

  Future<void> _configureSession() async {
    if (mixWithOthers && Platform.isIOS) {
      await session.configure(
        const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playback,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.mixWithOthers,
          avAudioSessionMode: AVAudioSessionMode.defaultMode,
          avAudioSessionRouteSharingPolicy:
              AVAudioSessionRouteSharingPolicy.defaultPolicy,
          avAudioSessionSetActiveOptions: AVAudioSessionSetActiveOptions.none,
        ),
      );
    } else {
      await session.configure(const AudioSessionConfiguration.music());
    }
  }

  Future<void> reconfigure({bool? active}) async {
    await _enqueue(() async {
      await _initialized;
      final controller = PlPlayerController.instance;
      final shouldActivate =
          active ??
          _audio?.isPlaying() ??
          (controller?.hasPlaybackIntent ?? false);
      await session.setActive(false);
      await _configureSession();
      if (shouldActivate) {
        await session.setActive(true);
      }
    });
  }

  void cancelInterruptedPlayback() {
    _playInterrupted = false;
  }

  Future<void> setForceMixWithOthers(bool value, {bool? active}) async {
    await _enqueue(() async {
      await _initialized;
      // Android's audio_session recipe does not expose an equivalent of
      // AVAudioSessionCategoryOptions.mixWithOthers. Do not tear down and
      // recreate Android audio focus just to change an iOS-only preference.
      if (!Platform.isIOS) {
        if (active != null) {
          await session.setActive(active);
        }
        return;
      }
      if (_forceMixWithOthers == value) {
        if (active != null) {
          await session.setActive(active);
        }
        return;
      }
      _forceMixWithOthers = value;
      final controller = PlPlayerController.instance;
      final shouldActivate =
          active ??
          _audio?.isPlaying() ??
          (controller?.hasPlaybackIntent ?? false);
      await session.setActive(false);
      await _configureSession();
      if (shouldActivate) {
        await session.setActive(true);
      }
    });
  }

  Future<void> _interruptAudio(
    AudioFocusClient client,
    AudioInterruptionEvent event,
  ) async {
    if (event.type == AudioInterruptionType.duck) {
      if (_ducked == event.begin || (event.begin && !client.isPlaying())) {
        return;
      }
      _ducked = event.begin;
      await client.duck(event.begin);
      return;
    }
    if (event.begin) {
      if ((_interrupted?.revision == client.revision()) ||
          !client.isPlaying()) {
        return;
      }
      if (Platform.isIOS &&
          mixWithOthers &&
          event.type == AudioInterruptionType.pause) {
        return;
      }
      if (Platform.isAndroid && event.type == AudioInterruptionType.unknown) {
        // Permanent focus loss has no matching resume permission.
        _interrupted = null;
        await client.pause();
        return;
      }
      final pending = (
        revision: client.revision(),
        pause: client.pauseForInterruption(),
      );
      _interrupted = pending;
      await pending.pause;
      return;
    }
    final pending = _interrupted;
    if (pending == null) return;
    await pending.pause;
    if (!identical(client, _audio) || _interrupted != pending) return;
    _interrupted = null;
    if (client.revision() == pending.revision && !client.isPlaying()) {
      await client.play();
    }
  }

  Future<void> _initSession(AudioSession? provided) async {
    session = provided ?? await AudioSession.instance;
    await _configureSession();

    session.interruptionEventStream.listen((event) {
      if (_audio case final client?) {
        unawaited(_interruptAudio(client, event));
        return;
      }
      final player = PlPlayerController.instance;
      if (event.begin) {
        if (player == null || !player.hasPlaybackIntent) return;
        switch (event.type) {
          case AudioInterruptionType.duck:
            player.handleDuck(true);
            break;
          case AudioInterruptionType.pause:
            // 接收到其他 App 播放音频的通知，如果允许了同时播放，就无视
            // Android 仍使用独占 media AudioFocus，不能忽略焦点丢失，
            // 否则播放器会保持 playing 但实际没有音频输出。
            if (Platform.isIOS && mixWithOthers) return;
            _playInterrupted = true;
            unawaited(PlPlayerController.pauseIfExists(isInterrupt: true));
            break;
          case AudioInterruptionType.unknown:
            // Android unknown means permanent audio-focus loss; iOS unknown
            // represents the start of an interruption.
            if (Platform.isAndroid && mixWithOthers) return;
            _playInterrupted = true;
            unawaited(PlPlayerController.pauseIfExists(isInterrupt: true));
            break;
        }
      } else {
        switch (event.type) {
          case AudioInterruptionType.duck:
            player?.handleDuck(false);
            break;
          case AudioInterruptionType.pause:
            if (_playInterrupted) {
              unawaited(PlPlayerController.playIfExists());
            }
            break;
          case AudioInterruptionType.unknown:
            if (_playInterrupted) {
              unawaited(PlPlayerController.playIfExists());
            }
            break;
        }
        _playInterrupted = false;
      }
    });

    // 耳机拔出暂停
    session.becomingNoisyEventStream.listen((_) {
      _playInterrupted = false;
      if (_audio case final client?) {
        final wasInterrupted = _interrupted != null;
        _interrupted = null;
        if (client.isPlaying() || wasInterrupted) unawaited(client.pause());
      } else {
        unawaited(PlPlayerController.pauseIfExists());
      }
    });
  }
}
