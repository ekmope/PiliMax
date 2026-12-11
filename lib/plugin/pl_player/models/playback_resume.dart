/// Tracks a pending startup resume or a user seek made while media is loading.
///
/// The page and player share one instance so a page that is leaving can still
/// avoid reporting stale progress until its own resume target is confirmed.
class PlaybackResume {
  PlaybackResume([Duration? target]) : _pendingTarget = target;

  Duration? _pendingTarget;
  Duration? get pendingTarget => _pendingTarget;

  bool _userSelected = false;
  bool _needsSeek = false;
  int _revision = 0;
  int _seekRetries = 0;

  int get revision => _revision;

  bool get hasUserTarget => _userSelected && _pendingTarget != null;

  void selectByUser(Duration position) {
    _revision++;
    _seekRetries = 0;
    _pendingTarget = position;
    _userSelected = true;
    _needsSeek = true;
  }

  Duration? takeUserSeek() {
    if (!_needsSeek) return null;
    _needsSeek = false;
    return _pendingTarget;
  }

  /// mpv clamps a seek beyond EOF. Confirm against that reachable position,
  /// rather than blocking history reports forever on an unreachable target.
  void constrainToDuration(Duration duration) {
    if (duration <= Duration.zero) return;
    final target = _pendingTarget;
    if (target != null && target > duration) _pendingTarget = duration;
  }

  /// A failed old seek cannot re-arm a newer selection, even at the same time.
  /// Retry once; subsequent failures retain history protection until a new
  /// explicit seek or source reload instead of causing an endless retry loop.
  bool retryUserSeek(int expectedRevision) {
    if (expectedRevision != _revision || !hasUserTarget || _seekRetries >= 1) {
      return false;
    }
    _seekRetries++;
    _needsSeek = true;
    return true;
  }

  bool confirm(Duration position) {
    final target = _pendingTarget;
    if (target == null ||
        position < Duration.zero ||
        (!_userSelected && position == Duration.zero)) {
      return false;
    }
    final toleranceMs = _userSelected
        ? 1000
        : (target.inMilliseconds ~/ 2).clamp(0, 2000);
    if ((position - target).inMilliseconds.abs() > toleranceMs) {
      return false;
    }
    cancel();
    return true;
  }

  void cancel() {
    _revision++;
    _seekRetries = 0;
    _pendingTarget = null;
    _userSelected = false;
    _needsSeek = false;
  }
}
