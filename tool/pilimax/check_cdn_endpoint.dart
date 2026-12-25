import 'package:PiliMax/pilimax/services/playback/cdn_endpoint.dart';

void main() {
  void check(bool value) {
    if (!value) throw StateError('CDN endpoint regression');
  }

  final source = Uri.parse(
    'https://upos-sz-mirrorcoso1.bilivideo.com:4483/upgcxcode/a.m4s?x=a%2Bb&os=mcdn',
  );
  final replaced = Uri.parse(
    replaceCdnEndpoint(source, 'upos-sz-mirrorali.bilivideo.com'),
  );
  check(replaced.port == 443 && !replaced.hasPort);
  check(replaced.query == source.query && replaced.path == source.path);
  check(replaceCdnEndpoint(source, source.host) == source.toString());
  check(replaceCdnEndpoint(source, null) == source.toString());
  final http = Uri.parse(
    replaceCdnEndpoint(Uri.parse('http://old.example:4483/v'), 'new.example'),
  );
  check(http.port == 80);
  // ignore: avoid_print
  print('CDN endpoint checks passed');
}
