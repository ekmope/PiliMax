import 'package:PiliMax/plugin/pl_player/models/speed_lock_hint.dart';

/// A long press commits its lock or unlock only when the finger is released.
/// Native rate changes remain the player's responsibility.
class SpeedLockState {
  bool holding = false;
  bool locked = false;
  bool armed = false;
  double? _originalSpeed;
  SpeedSwipe _direction = SpeedSwipe.up;

  SpeedLockHint get _prompt => switch (_direction) {
    SpeedSwipe.up => locked ? .swipeUpToUnlock : .swipeUpToLock,
    SpeedSwipe.down => locked ? .swipeDownToUnlock : .swipeDownToLock,
    SpeedSwipe.both => locked ? .swipeEitherToUnlock : .swipeEitherToLock,
  };
  SpeedLockHint hint = SpeedLockHint.none;

  double? begin({
    required double currentSpeed,
    required double acceleratedSpeed,
    required bool enabled,
    SpeedSwipe lock = SpeedSwipe.up,
    SpeedSwipe unlock = SpeedSwipe.down,
  }) {
    if (holding) return null;
    holding = true;
    _direction = locked ? unlock : lock;
    armed = false;
    if (locked) {
      hint = _prompt;
      return null;
    }
    _originalSpeed = currentSpeed;
    hint = enabled ? _prompt : SpeedLockHint.none;
    return acceleratedSpeed;
  }

  void move(double dy, double playerHeight, {required bool enabled}) {
    if (!holding || !dy.isFinite || !playerHeight.isFinite) return;
    if (!locked && !enabled) {
      armed = false;
      hint = SpeedLockHint.none;
      return;
    }
    final threshold = (playerHeight * 0.22).clamp(48.0, 112.0);
    final directedDelta = switch (_direction) {
      SpeedSwipe.up => -dy,
      SpeedSwipe.down => dy,
      SpeedSwipe.both => dy.abs(),
    };
    if (!armed && directedDelta >= threshold) {
      armed = true;
    } else if (armed && directedDelta <= threshold - 10) {
      armed = false;
    }
    hint = !armed
        ? _prompt
        : locked
        ? SpeedLockHint.releaseToUnlock
        : SpeedLockHint.releaseToLock;
  }

  double? end({required bool cancelled, required bool enabled}) {
    if (!holding) return null;
    final commit = armed && !cancelled && (locked || enabled);
    holding = false;
    armed = false;
    if (locked) {
      if (!commit) {
        hint = SpeedLockHint.none;
        return null;
      }
      locked = false;
      hint = SpeedLockHint.unlockedConfirm;
      return _takeOriginalSpeed();
    }
    if (commit) {
      locked = true;
      hint = SpeedLockHint.lockedConfirm;
      return null;
    }
    hint = SpeedLockHint.none;
    return _takeOriginalSpeed();
  }

  double? release({bool restoreSpeed = true}) {
    final target = restoreSpeed ? _originalSpeed : null;
    _originalSpeed = null;
    holding = false;
    locked = false;
    armed = false;
    hint = SpeedLockHint.none;
    return target;
  }

  double? _takeOriginalSpeed() {
    final speed = _originalSpeed;
    _originalSpeed = null;
    return speed;
  }
}
