import 'dart:async';
import 'dart:math' as math;

/// Serializes volume/filter updates for one player without replacing other afs.
/// The adapter must throw when a native command fails.
class VolumeBoost {
  VolumeBoost({
    required this.setNativeVolume,
    required this.command,
    required this.hasFilter,
    required this.isDisposed,
  });

  static const label = 'pilimax_volume_boost';
  final Future<void> Function(double) setNativeVolume;
  final Future<void> Function(List<String>) command;
  final bool Function() hasFilter;
  final bool Function() isDisposed;
  Future<void> _pending = Future.value();
  bool _nativeOnly = false;

  Future<void> setVolume(double volume, {bool newSource = false}) {
    if (!volume.isFinite || volume < 0) {
      throw ArgumentError.value(volume, 'volume');
    }
    final previous = _pending;
    return _pending = () async {
      try {
        await previous;
      } catch (_) {}
      if (isDisposed()) return;
      if (newSource) _nativeOnly = false;
      if (volume <= 1) {
        final removed = await _remove();
        // A stale gain must not defeat a request to lower or mute the volume.
        await setNativeVolume(removed ? volume * 100 : 0);
        return;
      }
      if (_nativeOnly) {
        await setNativeVolume(volume * 100);
        return;
      }
      final gain = math.pow(volume, 3).toStringAsFixed(6);
      try {
        await setNativeVolume(100);
        if (hasFilter()) {
          try {
            await command(['af-command', label, 'level_in', gain, 'alimiter']);
          } catch (_) {
            if (isDisposed()) return;
            await command(['af', 'add',
              '@$label:lavfi=[alimiter=level_in=$gain:limit=1:level=0]']);
            if (!hasFilter()) throw StateError('Limiter was not attached');
          }
        } else {
          await command([
            'af',
            'add',
            '@$label:lavfi=[alimiter=level_in=$gain:limit=1:level=0]',
          ]);
          if (!hasFilter()) throw StateError('Limiter was not attached');
        }
      } catch (_) {
        if (isDisposed()) return;
        // A missing limiter is retried for the next source. Remove only ours.
        if (!await _remove()) {
          await setNativeVolume(0);
          return;
        }
        _nativeOnly = true;
        await setNativeVolume(volume * 100);
      }
    }();
  }

  Future<bool> _remove() async {
    try {
      if (hasFilter()) await command(['af', 'remove', '@$label']);
      return !hasFilter();
    } catch (_) {
      return false;
    }
  }
}
