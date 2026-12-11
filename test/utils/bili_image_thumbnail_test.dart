import 'package:PiliMax/utils/bili_image_thumbnail.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cover = 'https://i0.hdslb.com/bfs/archive/cover.jpg@10q.webp';

  test('uses a single height axis without a crop or quality change', () {
    expect(
      BiliImageThumbnail.forLayout(cover, height: 304),
      'https://i0.hdslb.com/bfs/archive/cover.jpg@320h_10q.webp',
    );
  });

  test('portrait dimensions use a width bucket and retain source format', () {
    expect(
      BiliImageThumbnail.forLayout(
        'https://i2.hdslb.com/bfs/archive/cover.png@80q.avif',
        width: 481,
      ),
      'https://i2.hdslb.com/bfs/archive/cover.png@512w_80q.avif',
    );
  });

  test('neighboring layout pixels reuse one CDN and disk-cache URL', () {
    expect(
      BiliImageThumbnail.forLayout(cover, height: 270),
      BiliImageThumbnail.forLayout(cover, height: 304),
    );
    expect(
      BiliImageThumbnail.forLayout(cover, height: 320),
      endsWith('@320h_10q.webp'),
    );
  });

  for (final url in [
    'https://i0.hdslb.com/bfs/archive/cover.jpg',
    'https://i0.hdslb.com/bfs/archive/cover.jpg@1000w_600h_1c_80q.webp',
    'https://i0.hdslb.com/bfs/archive/cover.jpg@672w_378h_!cover.webp',
    'https://i0.hdslb.com/bfs/archive/cover.jpg@672w.webp@10q.webp',
    'https://i0.hdslb.com/bfs/archive/cover.gif@10q.webp',
    'https://i0.hdslb.com/bfs/archive/cover.jpg@10q.webp?token=example',
    'https://i0.hdslb.com/bfs/archive/cover.jpg@10q.webp#frame',
    'https://i0.hdslb.com.example.com/bfs/archive/cover.jpg@10q.webp',
    'https://example.com/bfs/archive/cover.jpg@10q.webp',
    'https://i0.hdslb.com/other/cover.jpg@10q.webp',
    'http://i0.hdslb.com/bfs/archive/cover.jpg@10q.webp',
    'data:image/png;base64,abcdef',
    'not a URL',
  ]) {
    test('preserves existing transforms, unsupported or signed URL: $url', () {
      expect(BiliImageThumbnail.forLayout(url, width: 480), url);
    });
  }

  for (final size in [null, 0, -1, 4097]) {
    test('preserves unknown or unsupported dimension $size', () {
      expect(BiliImageThumbnail.forLayout(cover, width: size), cover);
    });
  }
}
