import 'package:PiliMax/models/common/video/video_decode_type.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:collection/collection.dart';
import 'package:hive_ce/hive.dart';

abstract final class CodecPreferences {
  static const legacyKeys = ['defaultDecode', 'secondDecode'];

  /// Reject unknown members as a unit so a partially valid import cannot
  /// replace the current order. A set preserves the first occurrence.
  static List<VideoDecodeFormatType>? parse(Object? raw) {
    if (raw is! List || raw.isEmpty) return null;
    final codecs = <VideoDecodeFormatType>{};
    for (final item in raw) {
      final codec = VideoDecodeFormatType.values.firstWhereOrNull(
        (value) => value.name == item || value.codes.contains(item),
      );
      if (codec == null) return null;
      codecs.add(codec);
    }
    return codecs.toList();
  }

  static List<String>? legacyOrder(Object? first, Object? second) {
    if (first == null) return null;
    return parse([first, ?second])?.map((codec) => codec.name).toList();
  }

  static Future<void> migrate(Box<dynamic> box) async {
    if (!box.containsKey(legacyKeys.first)) return;
    if (parse(box.get(SettingBoxKey.preferCodecs)) != null) return;
    final names = legacyOrder(
      box.get(legacyKeys.first),
      box.get(legacyKeys.last),
    );
    if (names == null) return;
    await box.put(SettingBoxKey.preferCodecs, names);
    final saved = box.get(SettingBoxKey.preferCodecs);
    if (saved is List && const ListEquality().equals(saved, names)) {
      await box.deleteAll(legacyKeys);
    }
  }
}
