abstract final class ExternalUriParser {
  static final BigInt _maxSignedInt64 = BigInt.parse('9223372036854775807');
  static final double _maxSignedInt64AsDouble = _maxSignedInt64.toDouble();

  static bool isWebUri(Uri uri) =>
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;

  static bool matchesHost(String host, String domain) =>
      host == domain || host.endsWith('.$domain');

  static bool isShortHost(String host) =>
      matchesHost(host, 'b23.tv') || matchesHost(host, 'bili2233.cn');

  /// Normalize only for route selection. Keep the original URL for web fallback.
  static String? biliRouteHost(String host) {
    for (final domain in const ['bilibili.com', 'bilibili.cn', 'bilibili.tv']) {
      if (matchesHost(host, domain)) {
        return '${host.substring(0, host.length - domain.length)}bilibili.com';
      }
    }
    return null;
  }

  static int? positiveInt(String? value) {
    final parsed = nonNegativeInt(value);
    return parsed == null || parsed == 0 ? null : parsed;
  }

  static int? nonNegativeInt(String? value) {
    if (value == null || value.isEmpty) {
      return null;
    }

    final parsed = BigInt.tryParse(value);
    if (parsed == null || parsed < BigInt.zero || parsed > _maxSignedInt64) {
      return null;
    }
    return parsed.toInt();
  }

  static int? nonNegativeSecondsToMilliseconds(String? value) {
    if (value == null || value.isEmpty) {
      return null;
    }

    final seconds = double.tryParse(value);
    if (seconds == null || !seconds.isFinite || seconds < 0) {
      return null;
    }
    final milliseconds = seconds * Duration.millisecondsPerSecond;
    if (!milliseconds.isFinite || milliseconds >= _maxSignedInt64AsDouble) {
      return null;
    }
    return milliseconds.toInt();
  }

  static int? positivePathSegment(List<String> segments, int index) {
    if (index < 0 || index >= segments.length) {
      return null;
    }
    return positiveInt(segments[index]);
  }
}
