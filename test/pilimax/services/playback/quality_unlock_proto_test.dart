import 'dart:typed_data';

import 'package:PiliMax/models/common/video/base_quality.dart';
import 'package:PiliMax/models/video/play/url.dart';
import 'package:PiliMax/pilimax/services/playback/quality_unlock_proto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'parses and merges signed video/audio tracks without losing Web audio',
    () {
      final webAudio = AudioItem()
        ..id = 30280
        ..baseUrl = 'https://web.example/audio.m4s';
      final target = PlayUrlModel(
        acceptQuality: [80],
        supportFormats: [
          FormatItem(
            quality: 80,
            format: 'flv',
            newDesc: '1080P',
            displayDesc: '1080P',
            codecs: ['avc1'],
          ),
        ],
        dash: Dash(
          duration: 600,
          video: [
            VideoItem(
              id: 80,
              baseUrl: 'https://web.example/video.m4s',
              codecs: 'avc1.640028',
              quality: VideoQuality.fromCode(80),
            ),
          ],
          audio: [webAudio],
        ),
      );

      final reply = _playViewUniteReply(
        quality: 125,
        videoUrl: 'https://pink.example/video.m4s',
        audioUrl: 'https://pink.example/audio.m4s',
      );
      final videos = PlayViewUniteCodec.parseVideoStreams(reply);
      final audios = PlayViewUniteCodec.parseAudioStreams(reply);

      expect(videos, hasLength(1));
      expect(videos.single.quality, 125);
      expect(audios, hasLength(1));
      expect(audios.single.id, 30280);

      expect(
        PlayViewUniteCodec.mergeIntoPlayUrl(
          target,
          videos,
          audioStreams: audios,
        ),
        isTrue,
      );

      final unlockVideo = target.dash!.video!.singleWhere(
        (item) => item.quality.code == 125,
      );
      expect(unlockVideo.isUnlockStream, isTrue);
      expect(unlockVideo.isPreview, isFalse);
      expect(unlockVideo.baseUrl, 'https://pink.example/video.m4s');
      expect(target.playableQualityIds, contains(125));
      expect(target.acceptQuality, contains(125));
      expect(target.isPreviewQuality(125), isFalse);

      final unlockAudio = target.dash!.audio!.single;
      expect(unlockAudio.isUnlockStream, isTrue);
      expect(unlockAudio.baseUrl, 'https://pink.example/audio.m4s');
      expect(target.httpAudioBackups?[30280], contains(same(webAudio)));
    },
  );

  test('wraps requests in an uncompressed gRPC frame', () {
    final frame = PlayViewUniteCodec.wrapGrpcFrame(Uint8List.fromList([8, 1]));

    expect(frame, [0, 0, 0, 0, 2, 8, 1]);
  });
}

Uint8List _playViewUniteReply({
  required int quality,
  required String videoUrl,
  required String audioUrl,
}) {
  final dashVideo = _message([
    _stringField(1, videoUrl),
    _varintField(3, 4000000),
    _varintField(4, 12),
    _stringField(9, '60.000'),
    _varintField(10, 3840),
    _varintField(11, 2160),
  ]);
  final streamInfo = _message([
    _varintField(1, quality),
    _stringField(2, 'dash'),
    _stringField(11, 'HDR'),
    _stringField(12, 'HDR'),
  ]);
  final stream = _message([
    _bytesField(1, streamInfo),
    _bytesField(2, dashVideo),
  ]);
  final dashAudio = _message([
    _varintField(1, 30280),
    _stringField(2, audioUrl),
    _varintField(4, 192000),
  ]);
  final vodInfo = _message([
    _bytesField(5, stream),
    _bytesField(6, dashAudio),
  ]);
  final reply = _message([_bytesField(1, vodInfo)]);
  return Uint8List.fromList(reply);
}

List<int> _message(List<List<int>> fields) => [
  for (final field in fields) ...field,
];

List<int> _bytesField(int field, List<int> value) => [
  ..._varint((field << 3) | 2),
  ..._varint(value.length),
  ...value,
];

List<int> _stringField(int field, String value) =>
    _bytesField(field, value.codeUnits);

List<int> _varintField(int field, int value) => [
  ..._varint(field << 3),
  ..._varint(value),
];

List<int> _varint(int value) {
  final bytes = <int>[];
  var remaining = value;
  while (remaining >= 0x80) {
    bytes.add((remaining & 0x7f) | 0x80);
    remaining >>= 7;
  }
  bytes.add(remaining);
  return bytes;
}
