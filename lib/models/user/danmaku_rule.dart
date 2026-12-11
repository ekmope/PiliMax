import 'package:PiliMax/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliMax/models/user/danmaku_block.dart';
import 'package:PiliMax/services/logger.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:collection/collection.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

class RuleFilter {
  static final _regExp = RegExp(r'^/(.*)/$');

  final List<String> dmFilterString;
  final List<RegExp> dmRegExp;
  final Set<String> _dmUid;
  late final Set<String> dmUid = UnmodifiableSetView(_dmUid);

  int get count => dmFilterString.length + dmRegExp.length + _dmUid.length;
  int _revision = 0;
  int get revision => _revision;
  Expando<bool> _matchCache = Expando<bool>();

  RuleFilter(Iterable<String> strings, Iterable<RegExp> regexps,
      Iterable<String> uids)
    : dmFilterString = List.unmodifiable(strings),
      dmRegExp = List.unmodifiable(regexps),
      _dmUid = uids.toSet();

  factory RuleFilter.fromRuleTypeEntries(List<List<SimpleRule>> rules) {
    final dmRegExp = <RegExp>[];
    for (final e in rules[1]) {
      final raw = e.filter;
      final normalized = _regExp.matchAsPrefix(raw)?.group(1) ?? raw;
      try {
        dmRegExp.add(RegExp(normalized, caseSensitive: false));
      } catch (error, stackTrace) {
        final displayFilter = _shortText(raw);
        SmartDialog.showToast('"$displayFilter"无法处理，已跳过');

        final message =
            '[DanmakuFilter] skip invalid regex: '
            'id=${e.id}, type=${e.type}, raw=$raw, normalized=$normalized, '
            'error=$error';
        logger.i(message);
        Utils.reportError(message, stackTrace);
      }
    }

    return RuleFilter(
      rules[0].map((e) => e.filter),
      dmRegExp,
      rules[2].map((e) => e.filter),
    );
  }

  RuleFilter.empty() : this(const [], const [], const []);

  bool addUid(String uid) {
    if (!_dmUid.add(uid)) return false;
    _revision++;
    _matchCache = Expando<bool>();
    return true;
  }

  bool remove(DanmakuElem elem) {
    final cached = _matchCache[elem];
    if (cached != null) return cached;
    final blocked =
        dmUid.contains(elem.midHash) ||
        dmFilterString.any((i) => elem.content.contains(i)) ||
        dmRegExp.any((i) => i.hasMatch(elem.content));
    _matchCache[elem] = blocked;
    return blocked;
  }

  static String _shortText(String text, [int maxLength = 40]) {
    if (text.length <= maxLength) {
      return text;
    }
    return '${text.substring(0, maxLength)}...';
  }
}
