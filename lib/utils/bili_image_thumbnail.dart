/// Limits the transferred size of ordinary Bilibili card covers. Decode-cache
/// dimensions alone only reduce decoded memory after the full file downloads.
abstract final class BiliImageThumbnail {
  static final _host = RegExp(r'^i\d+\.hdslb\.com$');
  static final _qualityOnly = RegExp(
    r'^(.*\.(?:jpe?g|png|webp|avif))@(\d+q)\.(webp|avif|jpe?g|png)$',
    caseSensitive: false,
  );

  /// Receives an already quality-normalized URL. Existing resize/crop/animation
  /// instructions and signed URLs remain untouched. A single axis keeps the
  /// source aspect ratio; 64px buckets avoid a cache entry for each layout pixel.
  static String forLayout(String url, {int? width, int? height}) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        !_host.hasMatch(uri.host) ||
        !uri.path.startsWith('/bfs/') ||
        uri.hasQuery ||
        uri.hasFragment) {
      return url;
    }
    final match = _qualityOnly.firstMatch(uri.path);
    if (match == null || match[1]!.contains('@')) return url;
    final size = width ?? height;
    // Unknown or unusually large dimensions should keep the original request.
    if (size == null || size <= 0 || size > 4096) return url;
    final bucket = ((size + 63) ~/ 64) * 64;
    final axis = width != null ? 'w' : 'h';
    return uri
        .replace(
          path: '${match[1]}@$bucket${axis}_${match[2]}.${match[3]}',
        )
        .toString();
  }
}
