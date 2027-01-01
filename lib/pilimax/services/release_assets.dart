import 'package:PiliMax/common/constants.dart';

typedef ReleaseAsset = ({String name, String url});

/// GitHub releases may contain multiple platforms, detached signatures and
/// partial uploads. Only accept download links for the selected PiliMax tag.
final class ReleaseAssets {
  ReleaseAssets(this.tag, Object? assets) {
    if (assets is! List) return;
    for (final item in assets) {
      if (item case {
        'name': final String name,
        'browser_download_url': final String url,
      }) {
        final uri = Uri.tryParse(url);
        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host != 'github.com' ||
            uri.hasPort ||
            uri.userInfo.isNotEmpty ||
            uri.hasQuery ||
            uri.hasFragment) {
          continue;
        }
        final parts = uri.pathSegments;
        if (parts.length < 6 ||
            parts.take(4).join('/') != _downloadRoot ||
            parts.sublist(4, parts.length - 1).join('/') != tag ||
            parts.last != name ||
            name.contains('/') ||
            name.contains('\\')) {
          continue;
        }
        _assets.add((name: name, url: uri.toString()));
      }
    }
  }

  final String tag;
  final _assets = <ReleaseAsset>[];
  static final _downloadRoot =
      '${Uri.parse(Constants.sourceCodeUrl).pathSegments.join('/')}/releases/download';

  String get releaseUrl =>
      '${Constants.sourceCodeUrl}/releases/tag/${Uri.encodeComponent(tag)}';
  String get commitsUrl =>
      '${Constants.sourceCodeUrl}/commits/${Uri.encodeComponent(tag)}';

  ReleaseAsset? android(Iterable<String> supportedAbis) {
    for (final abi in [...supportedAbis, 'universal']) {
      if (abi.isEmpty) continue;
      final asset = _find('android', '_${abi.toLowerCase()}.apk');
      if (asset != null) return asset;
    }
    return null;
  }

  ReleaseAsset? desktop(String platform, String extension) {
    final suffix = switch ((platform, extension.toLowerCase())) {
      ('windows', 'exe') => '_x64_setup.exe',
      ('windows', 'zip') => '_x64_portable.zip',
      ('linux', 'deb' || 'rpm' || 'tar.gz' || 'appimage') =>
        '_amd64.${extension.toLowerCase()}',
      ('macos', 'dmg') => '.dmg',
      _ => null,
    };
    return suffix == null ? null : _find(platform, suffix);
  }

  ReleaseAsset? _find(String platform, String suffix) {
    final prefix = 'pilimax_${platform}_';
    ReleaseAsset? found;
    for (final asset in _assets) {
      final name = asset.name.toLowerCase();
      if (name.length > prefix.length + suffix.length &&
          name.startsWith(prefix) &&
          name.endsWith(suffix)) {
        // An upload containing several builds for one target is ambiguous.
        if (found != null && found != asset) return null;
        found = asset;
      }
    }
    return found;
  }

  // lib/scripts/build.ps1 embeds +<commit count> in each packaged filename.
  // Some uploaders convert + to a dot. Do not rank arbitrary numbers in tags.
  static final _buildName = RegExp(
    r'^PiliMax_[a-z]+_\d+\.\d+\.\d+(?:-[a-zA-Z0-9.-]+)?[+.](\d+)(?:_|\.dmg$)',
    caseSensitive: false,
  );
  static int? commonVersionCode(Iterable<ReleaseAsset> assets) {
    final codes = assets.map(versionCode).toSet();
    return codes.length == 1 ? codes.single : null;
  }

  static int? versionCode(ReleaseAsset asset) {
    final match = _buildName.firstMatch(asset.name);
    return match == null ? null : int.tryParse(match[1]!);
  }
}
