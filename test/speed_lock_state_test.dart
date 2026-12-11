import 'package:PiliMax/plugin/pl_player/models/speed_lock_hint.dart';
import 'package:PiliMax/plugin/pl_player/models/speed_lock_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SpeedLockState begin({bool enabled = true}) =>
      SpeedLockState()
        ..begin(currentSpeed: 1.25, acceleratedSpeed: 3, enabled: enabled);

  test('ordinary long press restores its original speed', () {
    final state = begin();
    expect(state.holding, isTrue);
    expect(state.end(cancelled: false, enabled: true), 1.25);
    expect(state.locked, isFalse);
  });

  test('crossing upward threshold only arms until release', () {
    final state = begin()..move(-66, 300, enabled: true);
    expect(state.armed, isTrue);
    expect(state.locked, isFalse);
    expect(state.hint, SpeedLockHint.releaseToLock);
    expect(state.end(cancelled: false, enabled: true), isNull);
    expect(state.locked, isTrue);
    expect(state.hint, SpeedLockHint.lockedConfirm);
  });

  test('hysteresis permits arming and cancelling repeatedly', () {
    final state = begin()
      ..move(-66, 300, enabled: true)
      ..move(-60, 300, enabled: true);
    expect(state.armed, isTrue);
    state.move(-55, 300, enabled: true);
    expect(state.armed, isFalse);
    expect(state.hint, SpeedLockHint.swipeUpToLock);
    state.move(-80, 300, enabled: true);
    expect(state.armed, isTrue);
  });

  test('cancel never commits an armed lock', () {
    final state = begin()..move(-80, 300, enabled: true);
    expect(state.end(cancelled: true, enabled: true), 1.25);
    expect(state.locked, isFalse);
    expect(state.hint, SpeedLockHint.none);
  });

  test(
    'locked long press never doubles again and unlock restores original',
    () {
      final state = begin()
        ..move(-80, 300, enabled: true)
        ..end(cancelled: false, enabled: true);
      expect(
        state.begin(currentSpeed: 3, acceleratedSpeed: 6, enabled: true),
        isNull,
      );
      state.move(80, 300, enabled: true);
      expect(state.end(cancelled: false, enabled: true), 1.25);
      expect(state.locked, isFalse);
    },
  );

  test('cancelled unlock keeps the previously committed lock', () {
    final state = begin()
      ..move(-80, 300, enabled: true)
      ..end(cancelled: false, enabled: true)
      ..begin(currentSpeed: 3, acceleratedSpeed: 6, enabled: true)
      ..move(80, 300, enabled: true);
    expect(state.end(cancelled: true, enabled: true), isNull);
    expect(state.locked, isTrue);
    expect(state.release(), 1.25);
  });

  test('disabled option retains temporary acceleration but cannot lock', () {
    final state = begin(enabled: false)..move(-300, 300, enabled: false);
    expect(state.armed, isFalse);
    expect(state.hint, SpeedLockHint.none);
    expect(state.end(cancelled: false, enabled: false), 1.25);
    expect(state.locked, isFalse);
  });

  test('switching option off during armed press prevents commit', () {
    final state = begin()..move(-80, 300, enabled: true);
    expect(state.end(cancelled: false, enabled: false), 1.25);
    expect(state.locked, isFalse);
  });

  test('source change or background release clears every transient state', () {
    final state = begin()
      ..move(-80, 300, enabled: true)
      ..end(cancelled: false, enabled: true);
    expect(state.release(), 1.25);
    expect(state.holding, isFalse);
    expect(state.locked, isFalse);
    expect(state.armed, isFalse);
    expect(state.hint, SpeedLockHint.none);
  });

  test(
    'manual speed selection clears lock without restoring over new rate',
    () {
      final state = begin()
        ..move(-80, 300, enabled: true)
        ..end(cancelled: false, enabled: true);
      expect(state.release(restoreSpeed: false), isNull);
      expect(state.locked, isFalse);
      expect(state.release(), isNull);
    },
  );

  test('threshold stays reachable in tiny and tall player surfaces', () {
    final small = begin()..move(-47, 20, enabled: true);
    expect(small.armed, isFalse);
    small.move(-48, 20, enabled: true);
    expect(small.armed, isTrue);
    final tall = begin()..move(-112, 2000, enabled: true);
    expect(tall.armed, isTrue);
  });
}
