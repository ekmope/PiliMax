// Adapted from PiliPlus PR #3746 (38e0944e5).
import 'dart:async';
import 'dart:convert' show utf8;

import 'package:PiliMax/models/common/enum_with_label.dart';
import 'package:PiliMax/pilimax/services/crash/crash_breadcrumbs.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:media_kit/media_kit.dart';

enum BackgroundAudioMode implements EnumWithLabel {
  off('关闭'),
  cellular('仅移动网络'),
  always('所有网络');

  const BackgroundAudioMode(this.label);
  @override
  final String label;
  static BackgroundAudioMode parse(Object? raw) =>
      raw is int && raw >= 0 && raw < values.length ? values[raw] : off;
}

// loadfile parses a comma-separated option list. mpv's length prefix counts
// UTF-8 bytes, including any delimiters in a signed URL.
String _mpvString(String value) => '%${utf8.encode(value).length}%$value';

const _externalAudio = 'audio-files-append';
bool hasIndependentAudio(Media media) =>
    media.extras?.containsKey(_externalAudio) == true;

bool selectedTrack(String id) => (int.tryParse(id) ?? 0) > 0;

enum InitialAudioState { pending, ready, missing }

// mpv can report a successful open for a video whose external audio failed.
// Wait for actual video output before treating a disabled audio track as lost.
InitialAudioState initialAudioState(String Function(String) read) {
  final audio = read('aid');
  if (selectedTrack(audio)) return InitialAudioState.ready;
  if (audio == 'no' &&
      selectedTrack(read('vid')) &&
      read('vo-configured') == 'yes') {
    return InitialAudioState.missing;
  }
  return InitialAudioState.pending;
}

Media buildPlaybackMedia({
  required String video,
  required String? audio,
  required bool onlyAudio,
  required Duration? start,
  required Map<String, String>? extras,
  bool independentAudio = false,
}) {
  if (audio == null || audio.isEmpty || onlyAudio) {
    return Media(
      onlyAudio && audio != null && audio.isNotEmpty ? audio : video,
      start: start,
      extras: extras,
    );
  }
  // Re-selecting vid on a multi-stream EDL can flush the audio packet
  // queue as well. A file-local external track keeps the same mpv player
  // and clock, with a separate demuxer that keeps feeding the audio output.
  if (independentAudio && _networkUrl(video) && _networkUrl(audio)) {
    // Keep recently read bytes available to libavformat's seek on vid
    // re-selection. This does not change Range sizes or the read-ahead time.
    final budget = int.tryParse(extras?['demuxer-max-bytes'] ?? '');
    const maxBytes = 4 * 1024 * 1024;
    final bytes = budget == null || budget > maxBytes ? maxBytes : budget;
    return Media(
      video,
      start: start,
      extras: {
        if (bytes > 32768) 'demuxer-lavf-buffersize': bytes.toString(),
        ...?extras,
        _externalAudio: _mpvString(audio),
      },
    );
  }
  return Media(
    'edl://!no_chapters;${_mpvString(video)};'
    '!new_stream;!no_chapters;${_mpvString(audio)}',
    start: start,
    extras: extras,
  );
}

bool _networkUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
}

bool supportsRange(String url, {required bool enabled, bool live = false}) =>
    enabled && !live && _networkUrl(url);

const _options =
    'request_size=524288,short_seek_size=524288,multiple_requests=1';
Media rangedMedia(Media media) => media.copyWith(
  extras: {...?media.extras, 'stream-lavf-o': '%${_options.length}%$_options'},
);

bool rangeError(String error) => RegExp(
  r'\b416\b|range (?:requests? )?(?:not supported|unsupported|not satisfiable)|request_size|stream-lavf-o|short_seek_size',
  caseSensitive: false,
).hasMatch(error);

Future<void> openVod(
  Player player,
  Media media, {
  required bool ranged,
  required bool Function() current,
  void Function()? beforeRetry,
}) async {
  if (!ranged) {
    await player.open(media, play: false);
    return;
  }
  CrashBreadcrumbs.record('vod range 512 KiB');
  var failed = false;
  final errors = player.stream.error.listen((e) {
    if (rangeError(e)) {
      failed = true;
    }
  });
  try {
    try {
      await player.open(rangedMedia(media), play: false);
      await Future<void>.delayed(Duration.zero);
    } catch (e) {
      if (!failed && !rangeError(e.toString())) rethrow;
      failed = true;
    }
  } finally {
    await errors.cancel();
  }
  if (failed && current()) {
    CrashBreadcrumbs.record('vod range rejected, retry without range');
    beforeRetry?.call();
    await player.open(media, play: false);
  }
}

class BackgroundAudio {
  BackgroundAudio(this.changed);
  final void Function() changed;
  Timer? _delay, _debounce;
  StreamSubscription<List<ConnectivityResult>>? _network;
  bool active = false;
  int _epoch = 0;
  static bool cellular(List<ConnectivityResult> values) =>
      values.contains(ConnectivityResult.mobile) &&
      !values.contains(ConnectivityResult.wifi) &&
      !values.contains(ConnectivityResult.ethernet);
  void _set(bool value) {
    if (active == value) return;
    active = value;
    changed();
  }

  void enter(BackgroundAudioMode mode) {
    if (mode == BackgroundAudioMode.off || _delay != null) return;
    final epoch = ++_epoch;
    _delay = Timer(const Duration(seconds: 10), () async {
      if (mode == BackgroundAudioMode.always) {
        _set(true);
        return;
      }
      var received = false;
      void network(List<ConnectivityResult> values) {
        if (epoch != _epoch) return;
        _debounce?.cancel();
        if (values.contains(ConnectivityResult.none)) return;
        _debounce = Timer(const Duration(milliseconds: 400), () {
          if (epoch == _epoch) {
            CrashBreadcrumbs.record('background cellular=${cellular(values)}');
            _set(cellular(values));
          }
        });
      }

      try {
        final connectivity = Connectivity();
        _network = connectivity.onConnectivityChanged.listen((values) {
          received = true;
          network(values);
        }, onError: (Object _) {});
        final snapshot = await connectivity.checkConnectivity();
        if (!received) {
          network(snapshot);
        }
      } catch (_) {
        CrashBreadcrumbs.record('network state unavailable');
      }
    });
  }

  void leave() {
    _epoch++;
    _delay?.cancel();
    _delay = null;
    _debounce?.cancel();
    _debounce = null;
    unawaited(_network?.cancel());
    _network = null;
    _set(false);
  }
}
