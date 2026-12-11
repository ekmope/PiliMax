import 'package:PiliMax/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliMax/models/user/danmaku_rule.dart';
import 'package:PiliMax/pages/danmaku/filter_snapshot.dart';
import 'package:PiliMax/pilimax/utils/android/android_mmkv_storage_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<DanmakuElem> snapshot(
    List<DanmakuElem> raw,
    RuleFilter filter, {
    bool enabled = true,
    int weight = 0,
    bool merge = true,
  }) => filterDanmakuBatch(
    raw,
    filters: filter,
    filterEnabled: enabled,
    weight: weight,
    merge: merge,
  );

  test(
    'rule toggles and changes restore raw candidates across seek positions',
    () {
      final first = DanmakuElem(
        content: 'same',
        midHash: 'blocked',
        progress: 1000,
      );
      final second = DanmakuElem(
        content: 'same',
        midHash: 'ok',
        progress: 2000,
      );
      final raw = [first, second];
      final filter = RuleFilter([], [], {'blocked'});
      var visible = snapshot(raw, filter);
      expect(visible.single.progress, 2000);
      expect(visible.single.count, 1);

      visible = snapshot(raw, filter, enabled: false);
      expect(visible.single.progress, 1000);
      expect(visible.single.count, 2);
      expect(first.count, 0);
      expect(second.count, 0);
      expect(snapshot(raw, filter).single.progress, 2000);
      expect(snapshot(raw, RuleFilter.empty()).single.count, 2);
    },
  );

  test(
    'weight filtering happens before merging and never erases originals',
    () {
      final raw = [
        DanmakuElem(content: 'same', weight: 1, progress: 0),
        DanmakuElem(content: 'same', weight: 5, progress: 1000),
      ];
      final filter = RuleFilter.empty();
      expect(snapshot(raw, filter, weight: 5).single.progress, 1000);
      expect(snapshot(raw, filter, weight: 0).single.count, 2);
      expect(snapshot(raw, filter, merge: false), raw);
      expect(raw[0].count, 0);
    },
  );

  test('own messages remain separate and bypass personal rules', () {
    final own = DanmakuElem(content: 'same', midHash: 'me')..isSelf = true;
    final peer = DanmakuElem(content: 'same', midHash: 'peer');
    final raw = [own, peer];
    expect(snapshot(raw, RuleFilter(['same'], [], {})), [own]);
    expect(snapshot(raw, RuleFilter.empty()), hasLength(2));
  });

  test('MMKV rule payload round-trips with immutable public collections', () {
    final filter = RuleFilter(
      ['word'],
      [RegExp('^test', caseSensitive: false)],
      {'123'},
    );
    final payload = AndroidMmkvStorageCodec.encodeLocalCacheValue(filter);
    final decoded =
        AndroidMmkvStorageCodec.decodeLocalCacheValue(payload) as RuleFilter;
    expect(decoded.count, 3);
    expect(decoded.remove(DanmakuElem(content: 'word')), isTrue);
    expect(decoded.remove(DanmakuElem(content: 'TEST')), isTrue);
    expect(decoded.remove(DanmakuElem(midHash: '123')), isTrue);
    expect(decoded.addUid('456'), isTrue);
    expect(decoded.remove(DanmakuElem(midHash: '456')), isTrue);
  });
}
