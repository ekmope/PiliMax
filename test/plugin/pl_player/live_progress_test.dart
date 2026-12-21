import 'package:flutter_test/flutter_test.dart';
import 'package:PiliMax/plugin/pl_player/utils/live_progress.dart';

void main() {
  bool check({
    bool audio = true,
    bool playing = true,
    bool cache = false,
    bool media = true,
    bool clock = false,
    bool pts = false,
  }) => liveStreamAdvancing(
    audioOnly: audio,
    playing: playing,
    cacheStalled: cache,
    mediaAdvanced: media,
    hasAudioClock: clock,
    audioAdvanced: pts,
  );
  test('missing audio clock falls back to moving media time', () {
    expect(check(), isTrue);
    expect(check(media: false), isFalse);
  });
  test('frozen audio clock is not masked by advancing media', () {
    expect(check(clock: true), isFalse);
    expect(check(clock: true, pts: true), isTrue);
  });
  test('cache underrun and stopped playback do not extend activity', () {
    expect(check(cache: true), isFalse);
    expect(check(playing: false), isFalse);
  });
  test('normal live video still follows its media clock', () {
    expect(check(audio: false, clock: true), isTrue);
  });
}
