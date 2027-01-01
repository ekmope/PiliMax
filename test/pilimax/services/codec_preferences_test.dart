import 'package:PiliMax/pilimax/services/codec_preferences.dart';
import 'package:PiliMax/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _CodecBox extends Fake implements Box<dynamic> {
  final entriesByKey = <String, dynamic>{
    'defaultDecode': 'avc1',
    'secondDecode': 'av01',
  };
  bool failWrite = false;
  bool ignoreWrite = false;

  @override
  bool containsKey(dynamic key) => entriesByKey.containsKey(key);
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      entriesByKey[key] ?? defaultValue;
  @override
  Future<void> put(dynamic key, dynamic value) async {
    if (failWrite) throw StateError('write failed');
    if (!ignoreWrite) entriesByKey[key] = value;
  }

  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async {
    for (final key in keys) {
      entriesByKey.remove(key);
    }
  }
}

void main() {
  test('迁移写入并读回，二次执行不更改有效顺序', () async {
    final box = _CodecBox();
    await CodecPreferences.migrate(box);
    await CodecPreferences.migrate(box);
    expect(box.entriesByKey, {
      SettingBoxKey.preferCodecs: ['AVC', 'AV1'],
    });
    box.entriesByKey['defaultDecode'] = 'hev1';
    await CodecPreferences.migrate(box);
    expect(box.entriesByKey[SettingBoxKey.preferCodecs], ['AVC', 'AV1']);
  });

  test('无效旧值、写入抛错或静默失败均不先删除原始顺序', () async {
    final box = _CodecBox()..failWrite = true;
    final previous = Map.of(box.entriesByKey);
    await expectLater(CodecPreferences.migrate(box), throwsStateError);
    expect(box.entriesByKey, previous);
    box
      ..failWrite = false
      ..ignoreWrite = true;
    await CodecPreferences.migrate(box);
    expect(box.entriesByKey, previous);
    box.ignoreWrite = false;
    box.entriesByKey['secondDecode'] = 'old';
    await CodecPreferences.migrate(box);
    expect(box.entriesByKey['defaultDecode'], 'avc1');
    expect(box.entriesByKey.containsKey(SettingBoxKey.preferCodecs), isFalse);
  });
}
