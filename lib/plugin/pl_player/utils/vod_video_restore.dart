import 'dart:async';

/// One return from temporary audio. All mpv writes are local to the current
/// file. A selected track or an advancing audio clock alone cannot prove
/// that the video output has restarted.
final class VodVideoRestore {
  VodVideoRestore({
    required this.read,
    required this.write,
    required this.current,
    required this.buffering,
    required this.grace,
    required this.log,
  });

  final String Function(String) read;
  final void Function(String, String) write;
  final bool Function() current;
  final bool Function() buffering;
  final void Function(bool) grace;
  final void Function(String) log;

  static const _period = Duration(milliseconds: 150);
  final _clock = Stopwatch();
  Timer? _probe;
  Timer? _grace;
  String? _cacheWait;
  String? _lastFrame;
  double? _lastAudio;
  int _audioStallMs = 0;
  int _maxAudioStallMs = 0;
  bool _retried = false;
  bool _selected = false;
  String? _previousId;
  void Function()? _pendingRetry;

  bool get active => _clock.isRunning;

  String _get(String name) {
    try {
      return read(name).trim();
    } catch (_) {
      return '';
    }
  }

  double? get _audioPts {
    final value = double.tryParse(_get('audio-pts'));
    return value != null && value.isFinite ? value : null;
  }

  void record(String event) {
    if (active) log('$event ms=${_clock.elapsedMilliseconds}');
  }

  // Closing an old video request during a track switch can generate a read
  // error. Keep one existing CDN retry only if output really fails to resume.
  void deferReadRetry(void Function() retry) {
    if (!active || _pendingRetry != null) return;
    _pendingRetry = retry;
    record('deferred read error');
  }

  void start({required bool independentAudio, required String previousId}) {
    if (_previousId != null) return;
    _previousId = previousId;
    _clock.start();
    _lastAudio = _audioPts;
    // The main demuxer's video queue is empty at this point. Avoid making
    // healthy external audio wait for a full second of video prebuffer.
    // Keep cache pauses enabled and restore the user's threshold promptly.
    if (independentAudio &&
        !buffering() &&
        _lastAudio != null &&
        _get('current-tracks/audio/external') == 'yes' &&
        _get('paused-for-cache') == 'no') {
      final wait = _get('cache-pause-wait');
      if ((double.tryParse(wait) ?? 0) > 0.05) {
        _cacheWait = wait;
        try {
          write('file-local-options/cache-pause-wait', '0.05');
        } catch (_) {
          _cacheWait = null;
        }
      }
    }
    try {
      write('file-local-options/vid', 'auto');
    } catch (_) {
      cancel('selection failed');
      rethrow;
    }
    grace(true);
    _grace = Timer(const Duration(milliseconds: 500), () => grace(false));
    _probe = Timer.periodic(_period, _sample);
    record('start independentAudio=$independentAudio');
  }

  void _sample(Timer timer) {
    if (!current()) {
      cancel('interrupted');
      return;
    }
    final elapsed = timer.tick * _period.inMilliseconds;
    final vid = _get('vid');
    final cache = _get('paused-for-cache');
    final audio = _audioPts;
    final audioMoving =
        audio != null && _lastAudio != null && audio > _lastAudio!;
    if (audio != null && _lastAudio != null && !audioMoving) {
      _audioStallMs += _period.inMilliseconds;
      if (_audioStallMs > _maxAudioStallMs) _maxAudioStallMs = _audioStallMs;
    } else {
      _audioStallMs = 0;
    }
    _lastAudio = audio;
    final selected = (int.tryParse(vid) ?? 0) > 0;
    if (selected && !_selected) record('track selected');
    _selected = selected;
    final frame = selected && _get('vo-configured') == 'yes'
        ? _get('video-frame-info/estimated-smpte-timecode')
        : '';
    final videoMoving =
        frame.isNotEmpty && _lastFrame != null && frame != _lastFrame;
    _lastFrame = frame.isEmpty ? null : frame;
    final waiting = cache == 'yes' || buffering();

    // On a cache miss the first frame can arrive near the 1.5 s mark.
    // Raising the threshold between that frame and the next can pause the
    // still-healthy audio. The overall 3 s timeout bounds this exception.
    if (videoMoving ||
        (elapsed >= 1500 && (!selected || !audioMoving || waiting))) {
      _restoreCacheWait();
    }
    if (videoMoving && audioMoving && !waiting) {
      // The decoder may begin to buffer after an early frame. Observe the
      // original verification window even if track selection was immediate.
      if (elapsed >= 900) {
        cancel('ready frame=$frame audioPts=$audio avsync=${_get("avsync")}');
      }
      return;
    }
    if (elapsed >= 3000) {
      final retry = _pendingRetry;
      cancel('timeout vid=$vid frame=$frame audioPts=$audio cache=$cache');
      if (retry != null && current()) retry();
      return;
    }
    if (elapsed >= 900 && !_retried && vid == 'no' && !waiting) {
      // Only a confirmed, still-disabled video track warrants a retry.
      // Never seek or reopen the media to chase a slow frame.
      _retried = true;
      record('retry disabled track');
      try {
        write('file-local-options/vid', _previousId!);
      } catch (_) {
        cancel('retry failed');
      }
    }
    if (elapsed == 900 || elapsed == 1500 || _audioStallMs == 300) {
      record('probe vid=$vid frame=$frame audioPts=$audio cache=$cache');
    }
  }

  void _restoreCacheWait() {
    final wait = _cacheWait;
    if (wait == null) return;
    _cacheWait = null;
    try {
      write('file-local-options/cache-pause-wait', wait);
    } catch (_) {
      record('cache setting unavailable');
    }
  }

  void cancel(String reason) {
    if (!active) return;
    _pendingRetry = null;
    _probe?.cancel();
    _grace?.cancel();
    grace(false);
    _restoreCacheWait();
    record('$reason maxAudioStallMs=$_maxAudioStallMs');
    _clock.stop();
  }
}
