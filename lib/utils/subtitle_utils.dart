import 'package:PiliMax/models/common/enum_with_label.dart';
import 'package:collection/collection.dart' show IterableExtension;

enum SubtitleFormat implements EnumWithLabel {
  json('JSON'),
  vtt('WEBVTT'),
  srt('SRT');

  @override
  final String label;
  const SubtitleFormat(this.label);
}

abstract final class SubtitleUtils {
  static String? normalizeUrl(String? raw) {
    if (raw == null) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443) ||
        !const ['', 'http', 'https'].contains(uri.scheme)) {
      return null;
    }
    return uri.replace(scheme: 'https').toString();
  }

  static String _timecode(num seconds, String separator) {
    if (!seconds.isFinite || seconds < 0) {
      throw const FormatException('字幕时间无效');
    }
    // 在分解时分秒之前舍入，避免 59.9996 秒产生 60 秒或 1000 毫秒。
    final total = (seconds * 1000).round();
    final h = (total ~/ 3600000).toString().padLeft(2, '0');
    final m = (total ~/ 60000 % 60).toString().padLeft(2, '0');
    final s = (total ~/ 1000 % 60).toString().padLeft(2, '0');
    final ms = (total % 1000).toString().padLeft(3, '0');
    return '$h:$m:$s$separator$ms';
  }

  static String _vttTimecode(num seconds) => _timecode(seconds, '.');

  static String json2Vtt(List list) {
    final sb = StringBuffer('WEBVTT\n\n')
      ..writeAll(
        list.map(
          (item) =>
              '${_vttTimecode(item['from'])} --> ${_vttTimecode(item['to'])}\n${item['content'].trim()}',
        ),
        '\n\n',
      );
    return sb.toString();
  }

  static String _srtTimecode(num seconds) => _timecode(seconds, ',');

  static String json2Srt(List list) {
    final sb = StringBuffer()
      ..writeAll(
        list.mapIndexed(
          (i, e) =>
              '${i + 1}\n${_srtTimecode(e['from'])} --> ${_srtTimecode(e['to'])}\n${e['content'].trim()}',
        ),
        '\n\n',
      );
    return sb.toString();
  }

  // Logic inspired by BiliRoamingX.
  /// Converts a Bilibili BCC body list to SRT while tolerating null entries.
  static String bccToSrt(List list) {
    final sb = StringBuffer();
    for (int i = 0; i < list.length; i++) {
      final item = list[i];
      if (item == null) continue;

      sb
        ..writeln(i + 1)
        ..writeln(
          '${_srtTimecode(item['from'])} --> ${_srtTimecode(item['to'])}',
        )
        ..writeln(item['content'].toString().trim())
        ..writeln();
    }
    return sb.toString();
  }
}
