import 'package:PiliMax/plugin/pl_player/models/speed_lock_hint.dart';

/// A long press commits its lock or unlock only when the finger is released.
/// Native rate changes remain the player's responsibility.
class SpeedLockState {
  bool holding = false;
  bool locked = false;
  bool armed = false;
  double? _originalSpeed;
  SpeedLockHint hint = SpeedLockHint.none;

  double? begin({
    required double currentSpeed,
    required double acceleratedSpeed,
    required bool enabled,
  }) {
    if (holding) return null;
    holding = true;
    armed = false;
    if (locked) {
      hint = SpeedLockHint.swipeDownToUnlock;
      return null;
    }
    _originalSpeed = currentSpeed;
    hint = enabled ? SpeedLockHint.swipeUpToLock : SpeedLockHint.none;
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
    final directedDelta = locked ? dy : -dy;
    if (!armed && directedDelta >= threshold) {
      armed = true;
    } else if (armed && directedDelta <= threshold - 10) {
      armed = false;
    }
    hint = locked
        ? (armed
              ? SpeedLockHint.releaseToUnlock
              : SpeedLockHint.swipeDownToUnlock)
        : (armed ? SpeedLockHint.releaseToLock : SpeedLockHint.swipeUpToLock);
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
