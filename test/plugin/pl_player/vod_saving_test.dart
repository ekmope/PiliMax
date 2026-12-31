import 'package:flutter_test/flutter_test.dart';
import 'package:PiliMax/plugin/pl_player/utils/vod_saving.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:media_kit/media_kit.dart';

void main() {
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
}
