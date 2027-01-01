import 'dart:convert' show utf8;

import 'package:flutter_test/flutter_test.dart';
import 'package:PiliMax/plugin/pl_player/utils/vod_saving.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:media_kit/media_kit.dart';

void main() {
  const video = 'https://cdn.example/video?start=1,2';
  const audio = 'https://cdn.example/音轨?x=%3A;part=1,2&y=abc';
  const anchor = Duration(seconds: 131);
  const options = {'af': 'filter', 'video-rotate': '90'};

  Media source({
    String url = video,
    String? track = audio,
    bool onlyAudio = false,
    bool independent = true,
    Map<String, String> extras = options,
  }) => buildPlaybackMedia(
    video: url,
    audio: track,
    onlyAudio: onlyAudio,
    start: anchor,
    extras: extras,
    independentAudio: independent,
  );

  test('DASH audio is one file-local option even with URL separators', () {
    final media = source();
    expect(media.uri, video);
    expect(hasIndependentAudio(media), isTrue);
    expect(media.extras, {
      ...options,
      'demuxer-lavf-buffersize': '4194304',
      'audio-files-append': '%${utf8.encode(audio).length}%$audio',
    });
    final ranged = rangedMedia(media);
    expect(
      ranged.extras!['audio-files-append'],
      media.extras!['audio-files-append'],
    );
    expect(ranged.start, anchor);
    expect(ranged.extras!['af'], 'filter');
    expect(options.length, 2);
  });

  test('reuse is limited by the configured buffer without changing Range', () {
    const key = 'demuxer-lavf-buffersize';
    const limit = 'demuxer-max-bytes';
    for (final (budget, expected) in [
      ('0', null),
      ('32768', null),
      ('1048576', '1048576'),
      ('33554432', '4194304'),
    ]) {
      final media = source(
        extras: {limit: budget, 'stream-lavf-o': 'existing'},
      );
      expect(media.extras![key], expected);
      expect(media.extras![limit], budget);
      expect(media.extras!['stream-lavf-o'], 'existing');
    }
    expect(source(extras: {key: '65536'}).extras![key], '65536');
    expect(source(onlyAudio: true).extras!.containsKey(key), isFalse);
    expect(source(independent: false).extras!.containsKey(key), isFalse);
  });

  test(
    'only confirmed missing audio on a configured video merits fallback',
    () {
      final props = <String, String>{};
      InitialAudioState check() => initialAudioState((key) => props[key] ?? '');
      expect(check(), InitialAudioState.pending);
      props['aid'] = 'no';
      props['vid'] = '1';
      expect(check(), InitialAudioState.pending);
      props['vo-configured'] = 'yes';
      expect(check(), InitialAudioState.missing);
      for (final audioId in ['', 'auto', '0']) {
        props['aid'] = audioId;
        expect(check(), InitialAudioState.pending);
      }
      props['aid'] = '2';
      props['vid'] = 'no';
      expect(check(), InitialAudioState.ready);
      props['aid'] = 'no';
      expect(check(), InitialAudioState.pending);
    },
  );

  test(
    'existing combined, standalone and manual audio sources are preserved',
    () {
      final combined = source(independent: false);
      expect(
        combined.uri,
        'edl://!no_chapters;%${utf8.encode(video).length}%$video;'
        '!new_stream;!no_chapters;%${utf8.encode(audio).length}%$audio',
      );
      expect(combined.extras, options);
      expect(combined.start, anchor);
      expect(source(onlyAudio: true).uri, audio);
      expect(source(track: null, onlyAudio: true).uri, video);
      expect(source(track: '').uri, video);
      for (final media in [
        combined,
        source(onlyAudio: true),
        source(url: 'file:///local.mp4'),
        source(track: 'file:///local.m4a'),
        source(url: 'edl://!no_chapters;other'),
        source(track: null),
      ]) {
        expect(hasIndependentAudio(media), isFalse);
      }
    },
  );

  test('preserve filters and playback anchor', () {
    const media = Media(
      'https://cdn.example/v',
      start: Duration(seconds: 8),
      extras: {'af': 'filter'},
    );
    final result = rangedMedia(media);
    expect(result.start, media.start);
    expect(result.extras!['af'], 'filter');
    expect(result.extras!['stream-lavf-o'], contains('request_size=524288'));
    expect(media.extras!.length, 1);
  });
  test('exclude live, files, disabled and auth errors', () {
    expect(
      supportsRange('https://cdn.example/v', enabled: true, live: true),
      isFalse,
    );
    expect(supportsRange('file:///tmp/v', enabled: true), isFalse);
    expect(supportsRange('https://cdn.example/v', enabled: false), isFalse);
    expect(rangeError('HTTP 403'), isFalse);
    expect(rangeError('HTTP 416'), isTrue);
    expect(BackgroundAudioMode.parse(90), BackgroundAudioMode.off);
    expect(
      BackgroundAudio.cellular([
        ConnectivityResult.wifi,
        ConnectivityResult.mobile,
      ]),
      isFalse,
    );
  });
  testWidgets('short background trips cancel pending switch', (tester) async {
    var count = 0;
    final audio = BackgroundAudio(() => count++)
      ..enter(BackgroundAudioMode.always);
    await tester.pump(const Duration(seconds: 9));
    expect(audio.active, isFalse);
    audio.leave();
    await tester.pump(const Duration(seconds: 2));
    expect(count, 0);
    audio.enter(BackgroundAudioMode.always);
    await tester.pump(const Duration(milliseconds: 9999));
    expect(audio.active, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(audio.active, isTrue);
    audio.leave();
    expect(count, 2);
  });

  testWidgets(
    'two long trips and paired show/resume callbacks switch once per trip',
    (tester) async {
      final changes = <bool>[];
      late final BackgroundAudio audioMode;
      audioMode = BackgroundAudio(() => changes.add(audioMode.active));
      for (final duration in [12, 16]) {
        audioMode.enter(BackgroundAudioMode.always);
        await tester.pump(Duration(seconds: duration));
        audioMode
          ..leave()
          ..leave();
      }
      expect(changes, [true, false, true, false]);
    },
  );
}
