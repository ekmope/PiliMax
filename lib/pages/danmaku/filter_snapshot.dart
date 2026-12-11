import 'package:PiliMax/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliMax/models/user/danmaku_rule.dart';

/// Keeps the original candidates intact so toggling rules can restore them.
/// Exact-content merging retains the existing scope: one downloaded batch.
List<DanmakuElem> filterDanmakuBatch(
  Iterable<DanmakuElem> candidates, {
  required RuleFilter filters,
  required bool filterEnabled,
  required int weight,
  required bool merge,
}) {
  final visible = <DanmakuElem>[];
  final uniques = merge ? <String, DanmakuElem>{} : null;
  for (final elem in candidates) {
    if (!elem.isSelf &&
        (elem.weight < weight || (filterEnabled && filters.remove(elem)))) {
      continue;
    }
    if (uniques == null || elem.isSelf) {
      visible.add(elem);
      continue;
    }
    final existing = uniques[elem.content];
    if (existing == null) {
      final representative = elem.deepCopy()..count = 1;
      uniques[elem.content] = representative;
      visible.add(representative);
    } else {
      existing.count++;
    }
  }
  return visible;
}
