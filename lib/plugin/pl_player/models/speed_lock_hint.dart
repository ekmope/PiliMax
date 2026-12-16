enum SpeedSwipe {
  up('上滑'),
  down('下滑'),
  both('上下滑均可');

  const SpeedSwipe(this.label);
  final String label;

  static SpeedSwipe read(Object? value, SpeedSwipe fallback) =>
      values.where((item) => item.name == value).firstOrNull ?? fallback;
}

enum SpeedLockHint {
  none,
  swipeUpToLock,
  swipeDownToLock,
  swipeEitherToLock,
  releaseToLock,
  lockedConfirm,
  swipeDownToUnlock,
  swipeUpToUnlock,
  swipeEitherToUnlock,
  releaseToUnlock,
  unlockedConfirm;

  bool get isNone => this == none;
}
