import 'dart:io';

import 'package:PiliMax/utils/storage_key.dart';
import 'package:PiliMax/utils/global_data.dart';
import 'package:PiliMax/utils/image_utils.dart';
import 'package:PiliMax/pilimax/forks/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-image-thumbnail-test-',
    );
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.buvid, 'test-buvid');
    GStorage.localCache = await Hive.openBox('localCache');
  });

  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.localCache.clear();
    await GStorage.setting.put(SettingBoxKey.buvid, 'test-buvid');
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('image thumbnail test', () {
    const quality = 50;
    GlobalData().imgQuality = 10;
    expect(
      ImageUtils.thumbnailUrl(_httpImage, 1),
      '$_httpsImage@${GlobalData().imgQuality}q$_suffix',
    );
    expect(
      ImageUtils.thumbnailUrl(_httpImage, quality),
      '$_httpsImage@${quality}q$_suffix',
    );
    expect(ImageUtils.thumbnailUrl(_httpImage, 100), _httpsImage);

    GlobalData().imgQuality = 100;
    expect(ImageUtils.thumbnailUrl(_httpImage, 1), _httpsImage);
    expect(ImageUtils.thumbnailUrl(_httpImage, 100), _httpsImage);
    expect(ImageUtils.thumbnailUrl(_httpImage, quality), _httpsImage);

    GlobalData().imgQuality = 100;
    expect(ImageUtils.thumbnailUrl(_httpImage2), _httpsImage2);
    expect(
      ImageUtils.thumbnailUrl(_httpImage2, quality),
      _httpsImage2,
    );

    GlobalData().imgQuality = 10;
    expect(
      ImageUtils.thumbnailUrl(_httpImage2),
      '$_https${_image2}_${GlobalData().imgQuality}q$_suffix',
    );
    expect(
      ImageUtils.thumbnailUrl(_httpImage2, quality),
      '$_https${_image2}_${quality}q$_suffix',
    );
  });
}

const _suffix = '.webp';

const _http = 'http';
const _https = 'https';
const _image = '://a.com/b.jpg';
const _httpImage = '$_http$_image';
const _httpsImage = '$_https$_image';

const _image2 = '$_image@10w_10h';
const _httpImage2 = '$_http$_image2$_suffix';
const _httpsImage2 = '$_https$_image2$_suffix';
