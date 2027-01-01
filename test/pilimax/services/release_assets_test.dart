import 'package:PiliMax/pilimax/services/release_assets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const tag = 'test/rc1';
  Map<String, String> asset(String name) => {
    'name': name,
    'browser_download_url':
        'https://github.com/ekmope/PiliMax/releases/download/test%2Frc1/$name',
  };

  test('Android 按完整 ABI 和平台匹配，避免 x86 命中 x86_64', () {
    const prefix = 'PiliMax_android_2.2.2-abc123def+1234_';
    final release = ReleaseAssets(tag, [
      asset('PiliMax_linux_2.2.2+1234_x86.apk'),
      asset('${prefix}x86_64.apk'),
      asset('${prefix}x86.apk.sha256'),
      asset('${prefix}universal.apk'),
      asset('${prefix}armeabi-v7a.apk'),
      asset('${prefix}arm64-v8a.apk'),
    ]);
    expect(release.android(['x86'])?.name, '${prefix}universal.apk');
    final best = release.android(['arm64-v8a', 'armeabi-v7a'])!;
    expect(best.name, '${prefix}arm64-v8a.apk');
    expect(ReleaseAssets.versionCode(best), 1234);
  });

  test('空附件、其他仓库和其他标签只能回到所选版本', () {
    const name = 'PiliMax_android_2.2.2+1_x86.apk';
    for (final source in [
      null,
      [],
      [asset('PiliMax_android_2.2.2+1_x86_64.apk')],
      [
        {
          'name': name,
          'browser_download_url':
              'https://github.com/other/repo/releases/download/test%2Frc1/$name',
        },
      ],
      [
        {
          'name': name,
          'browser_download_url':
              'https://github.com/ekmope/PiliMax/releases/download/rc2/$name',
        },
      ],
    ]) {
      final release = ReleaseAssets(tag, source);
      expect(release.android(['x86']), isNull);
      expect(
        release.releaseUrl,
        'https://github.com/ekmope/PiliMax/releases/tag/test%2Frc1',
      );
      expect(release.commitsUrl, endsWith('/commits/test%2Frc1'));
    }
  });

  test('同一平台存在多个构建或版本号不明时不猜测安装包', () {
    final release = ReleaseAssets(tag, [
      asset('PiliMax_linux_2.2.2+1234_amd64.deb'),
      asset('PiliMax_linux_2.2.2+1235_amd64.deb'),
      asset('PiliMax_linux_2.2.2+1234_amd64.rpm'),
      asset('PiliMax_linux_2.2.2+1235_amd64.tar.gz'),
      asset('PiliMax_linux_snapshot_amd64.AppImage'),
      asset('PiliMax_macos_2.2.2-rc.2.4+1234.dmg'),
      asset('PiliMax_windows_2.2.2-rc.2.4.1234_x64_setup.exe'),
    ]);
    expect(release.desktop('linux', 'deb'), isNull);
    final rpm = release.desktop('linux', 'rpm')!;
    expect(
      ReleaseAssets.commonVersionCode([
        rpm,
        release.desktop('linux', 'tar.gz')!,
      ]),
      isNull,
    );
    expect(
      ReleaseAssets.commonVersionCode([
        rpm,
        release.desktop('linux', 'AppImage')!,
      ]),
      isNull,
    );
    expect(
      ReleaseAssets.commonVersionCode([
        rpm,
        release.desktop('macos', 'dmg')!,
        release.desktop('windows', 'exe')!,
      ]),
      1234,
    );
  });

  test('工作流的 AppImage、压缩包和 Windows 安装程序使用准确后缀', () {
    final release = ReleaseAssets(tag, [
      asset('PiliMax_linux_2.2.2+1234_amd64.AppImage'),
      asset('PiliMax_linux_2.2.2+1234_amd64.tar.gz'),
      asset('PiliMax_windows_2.2.2+1234_x64_setup.exe'),
      asset('PiliMax_windows_2.2.2+1234_x64_portable.zip'),
    ]);
    expect(release.desktop('linux', 'AppImage'), isNotNull);
    expect(release.desktop('linux', 'tar.gz'), isNotNull);
    expect(release.desktop('linux', 'gz'), isNull);
    expect(release.desktop('windows', 'exe'), isNotNull);
    expect(release.desktop('windows', 'zip'), isNotNull);
    expect(release.desktop('linux', 'zip'), isNull);
  });
}
