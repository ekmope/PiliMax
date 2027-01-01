import 'package:PiliMax/pilimax/services/playback/volume_boost.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'continuous boost updates one labelled filter and preserves other afs',
    () async {
      final commands = <List<String>>[];
      final volumes = <double>[];
      var attached = false;
      final boost = VolumeBoost(
        setNativeVolume: (value) async {
          volumes.add(value);
        },
        command: (args) async {
          commands.add(args);
          if (args[1] == 'add') attached = true;
          if (args[1] == 'remove') attached = false;
        },
        hasFilter: () => attached,
        isDisposed: () => false,
      );
      await Future.wait([boost.setVolume(1.5), boost.setVolume(2)]);
      expect(commands, hasLength(2));
      expect(commands.first, [
        'af',
        'add',
        '@${VolumeBoost.label}:lavfi=[alimiter=level_in=3.375000:limit=1:level=0]',
      ]);
      expect(commands.last, [
        'af-command',
        VolumeBoost.label,
        'level_in',
        '8.000000',
        'alimiter',
      ]);
      expect(volumes, [100, 100]);
      await boost.setVolume(0.5);
      expect(commands, hasLength(3));
      expect(commands.last, ['af', 'remove', '@${VolumeBoost.label}']);
      expect(volumes.last, 50);
    },
  );
  test(
    'failed limiter falls back until new source and rejected input is inert',
    () async {
      var commands = 0;
      var attached = false;
      var unavailable = true;
      final volumes = <double>[];
      final boost = VolumeBoost(
        setNativeVolume: (value) async {
          volumes.add(value);
        },
        command: (args) async {
          commands++;
          if (unavailable) throw StateError('missing filter');
          attached = args[1] == 'add';
        },
        hasFilter: () => attached,
        isDisposed: () => false,
      );
      await boost.setVolume(2);
      expect(volumes.last, 200);
      await boost.setVolume(1.6);
      expect(commands, 1);
      unavailable = false;
      await boost.setVolume(1.6, newSource: true);
      expect(attached, isTrue);
      expect(commands, 2);
      expect(() => boost.setVolume(double.nan), throwsArgumentError);
      expect(() => boost.setVolume(-1), throwsArgumentError);
    },
  );
  test('disposed player is never touched', () async {
    final boost = VolumeBoost(
      setNativeVolume: (_) => fail('disposed'),
      command: (_) => fail('disposed'),
      hasFilter: () {
        fail('disposed');
      },
      isDisposed: () => true,
    );
    await boost.setVolume(2);
  });
  test(
    'failed filter removal silences stale gain and permits recovery',
    () async {
      var attached = true;
      var failRemove = true;
      final volumes = <double>[];
      final boost = VolumeBoost(
        setNativeVolume: (value) async {
          volumes.add(value);
        },
        command: (args) async {
          if (failRemove) throw StateError('filter unavailable');
          if (args[1] == 'remove') attached = false;
        },
        hasFilter: () => attached,
        isDisposed: () => false,
      );
      await boost.setVolume(0.5);
      expect(volumes.last, 0);
      await boost.setVolume(2);
      expect(volumes.last, 0);
      failRemove = false;
      await boost.setVolume(0.5);
      expect(volumes.last, 50);
    },
  );
}
