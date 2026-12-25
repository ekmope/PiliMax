/// A replacement CDN uses its own protocol-default port. Ports belonging to
/// the original endpoint must not leak into another host.
String replaceCdnEndpoint(Uri source, String? host) {
  if (host == null || host.toLowerCase() == source.host.toLowerCase()) {
    return source.toString();
  }
  return source
      .replace(host: host, port: source.scheme == 'http' ? 80 : 443)
      .toString();
}
