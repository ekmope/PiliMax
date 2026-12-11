enum SpeedLockHint {
  none,
  swipeUpToLock,
  releaseToLock,
  lockedConfirm,
  swipeDownToUnlock,
  releaseToUnlock,
  unlockedConfirm;

  bool get isNone => this == none;
}
