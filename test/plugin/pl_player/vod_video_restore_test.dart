import 'package:PiliMax/plugin/pl_player/utils/vod_video_restore.dart';
import 'package:flutter_test/flutter_test.dart';

const _vid = 'file-local-options/vid';
const _wait = 'file-local-options/cache-pause-wait';
const _frame = 'video-frame-info/estimated-smpte-timecode';

class _Player {
  final properties = <String, String>{
    'vid': 'no',
    'audio-pts': '131.0',
    'current-tracks/audio/external': 'yes',
    'vo-configured': 'no',
    'paused-for-cache': 'no',
    'cache-pause-wait': '1.000000',
  };
  final writes = <(String, String)>[];
  final events = <String>[];
  bool current = true;
  bool buffering = false;
  bool defer = false;
  bool failSelection = false;
  late final restore = VodVideoRestore(
    read: (key) => properties[key] ?? '',
    write: (key, value) {
      writes.add((key, value));
      if (failSelection && key == _vid) throw StateError('unavailable');
    },
    current: () => current,
    buffering: () => buffering,
    grace: (hidden) => defer = hidden,
    log: events.add,
  );

  void start({bool independent = true}) =>
      restore.start(independentAudio: independent, previousId: '4');

  void frame(int number, {bool audio = true}) {
    properties['vid'] = '4';
    properties['vo-configured'] = 'yes';
    properties[_frame] = '00:02:11;$number';
    if (audio) properties['audio-pts'] = (131 + number / 30).toString();
  }
}

void main() {
  const tick = Duration(milliseconds: 150);
  testWidgets(
    'audio stays live while a selected video track has no advancing frame',
    (
      tester,
    ) async {
      final p = _Player()..start();
      expect(p.writes, [(_wait, '0.05'), (_vid, 'auto')]);
      p.frame(1);
      await tester.pump(const Duration(milliseconds: 499));
      expect(p.defer, isTrue);
      await tester.pump(const Duration(milliseconds: 1));
      expect(p.defer, isFalse);
      p.properties['audio-pts'] = '131.9';
      await tester.pump(const Duration(milliseconds: 550));
      expect(p.restore.active, isTrue);
      expect(p.writes.length, 2);
      p.frame(36);
      await tester.pump(tick);
      expect(p.restore.active, isFalse);
      expect(p.events.last, startsWith('ready'));
      expect(p.writes.last, (_wait, '1.000000'));
      await tester.pump(const Duration(seconds: 4));
      expect(p.writes.length, 3);
    },
  );

  testWidgets('moving frames alone do not hide an audio stall', (tester) async {
    final p = _Player()..start();
    for (var n = 1; n <= 8; n++) {
      p.frame(n, audio: false);
      await tester.pump(tick);
    }
    expect(p.restore.active, isTrue);
    expect(p.writes.last, (_wait, '1.000000'));
    p.frame(9);
    await tester.pump(tick);
    expect(p.events.last, startsWith('ready'));
    expect(p.events.last, contains('maxAudioStallMs=1200'));
  });

  testWidgets('a late first frame cannot re-buffer healthy audio at 1.5s', (
    tester,
  ) async {
    for (final secondFrame in [true, false]) {
      final p = _Player()..start();
      p.properties['vid'] = '4';
      for (var n = 1; n <= 10; n++) {
        p.properties['audio-pts'] = (131 + n * 0.15).toString();
        if (n == 10) p.frame(45);
        await tester.pump(tick);
      }
      expect(p.writes, [(_wait, '0.05'), (_vid, 'auto')]);
      expect(p.defer, isFalse);
      if (secondFrame) {
        p.frame(50);
        await tester.pump(tick);
        expect(p.events.last, startsWith('ready'));
      } else {
        for (var n = 11; n <= 20; n++) {
          p.properties['audio-pts'] = (131 + n * 0.15).toString();
          await tester.pump(tick);
        }
        expect(p.events.last, startsWith('timeout'));
      }
      expect(p.writes.last, (_wait, '1.000000'));
      expect(p.restore.active, isFalse);
    }
  });

  testWidgets(
    'only a confirmed disabled video can retry, once, on the same file',
    (
      tester,
    ) async {
      final p = _Player()
        ..start()
        ..start();
      await tester.pump(const Duration(milliseconds: 899));
      expect(p.writes.where((w) => w.$1 == _vid), [(_vid, 'auto')]);
      await tester.pump(const Duration(milliseconds: 1));
      expect(p.writes.last, (_vid, '4'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(p.writes.last, (_wait, '1.000000'));
      await tester.pump(const Duration(seconds: 4));
      expect(p.events.last, startsWith('timeout'));
      expect(p.restore.active, isFalse);
      expect(p.writes.where((w) => w.$1 == _vid).length, 2);
    },
  );

  testWidgets(
    'real buffering, unknown properties or late selection cannot force a retry',
    (
      tester,
    ) async {
      for (final scenario in ['cache', 'buffer', 'unavailable', 'selected']) {
        final p = _Player();
        switch (scenario) {
          case 'cache':
            p.properties['paused-for-cache'] = 'yes';
          case 'buffer':
            p.buffering = true;
          case 'unavailable':
            p.properties.clear();
          case 'selected':
            p.properties['vid'] = '4';
        }
        p.start();
        await tester.pump(const Duration(seconds: 3));
        expect(p.events.last, startsWith('timeout'));
        expect(p.defer, isFalse);
        expect(p.writes.where((w) => w.$1 == _vid), [(_vid, 'auto')]);
        if (scenario != 'selected') {
          expect(p.writes.length, 1);
        }
      }
    },
  );

  testWidgets(
    'a new source or user action retires timers and restores the cache policy',
    (
      tester,
    ) async {
      for (final viaCallback in [true, false]) {
        final p = _Player()..start();
        if (viaCallback) {
          p.current = false;
        } else {
          p.restore.cancel('seek');
        }
        await tester.pump(const Duration(seconds: 4));
        expect(p.defer, isFalse);
        expect(p.restore.active, isFalse);
        expect(p.writes, [
          (_wait, '0.05'),
          (_vid, 'auto'),
          (_wait, '1.000000'),
        ]);
      }
    },
  );

  testWidgets(
    'combined audio and already short cache thresholds are left alone',
    (
      tester,
    ) async {
      for (final external in [true, false]) {
        final p = _Player();
        p.properties['current-tracks/audio/external'] = external ? 'yes' : 'no';
        if (external) p.properties['cache-pause-wait'] = '0.03';
        p.start();
        p.restore.cancel('pause');
        expect(p.writes, [(_vid, 'auto')]);
      }
      final p = _Player()..start(independent: false);
      p.restore.cancel('pause');
      expect(p.writes, [(_vid, 'auto')]);
    },
  );

  test('a failed selection immediately restores the file-local threshold', () {
    final p = _Player()..failSelection = true;
    expect(p.start, throwsStateError);
    expect(p.writes.last, (_wait, '1.000000'));
    expect(p.defer, isFalse);
    expect(p.restore.active, isFalse);
  });

  testWidgets('a transient read error cannot reopen recovered playback', (
    tester,
  ) async {
    final p = _Player()..start();
    var fallbacks = 0;
    p.restore.deferReadRetry(() => fallbacks++);
    for (var n = 1; n <= 6; n++) {
      p.frame(n);
      await tester.pump(tick);
    }
    expect(p.restore.active, isFalse);
    expect(p.defer, isFalse);
    expect(p.events.last, startsWith('ready'));
    p.start();
    await tester.pump(const Duration(seconds: 4));
    expect(fallbacks, 0);
    expect(p.writes.where((write) => write.$1 == _vid).length, 1);
  });

  testWidgets(
    'a real read failure retains one retry for the same source only',
    (tester) async {
      for (final scenario in ['stalled', 'changed', 'seek', 'pip', 'paused']) {
        final p = _Player()
          ..start()
          ..frame(1);
        var fallbacks = 0;
        p.restore
          ..deferReadRetry(() => fallbacks++)
          ..deferReadRetry(() => fallbacks++);
        await tester.pump(const Duration(milliseconds: 1500));
        expect(fallbacks, 0);
        if (scenario == 'changed') {
          p.current = false;
        } else if (scenario != 'stalled') {
          p.restore.cancel(scenario);
        }
        await tester.pump(const Duration(seconds: 4));
        expect(fallbacks, scenario == 'stalled' ? 1 : 0);
        expect(p.restore.active, isFalse);
        expect(p.writes.where((write) => write.$1 == _vid).length, 1);
      }
    },
  );
}
