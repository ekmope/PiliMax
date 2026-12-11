import 'dart:io';

import 'package:PiliMax/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliMax/models/user/danmaku_rule.dart';
import 'package:PiliMax/models/user/danmaku_rule_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  test('rule matches are cached and invalidated when a UID is added', () {
    final filter = RuleFilter([], [], <String>{});
    final elem = DanmakuElem(content: 'ordinary text', midHash: '123');

    expect(filter.remove(elem), isFalse);
    expect(filter.addUid('123'), isTrue);
    expect(filter.revision, 1);
    expect(filter.remove(elem), isTrue);

    expect(filter.addUid('123'), isFalse);
    expect(filter.revision, 1);
  });

  test('keyword and regular expression rules still match', () {
    final filter = RuleFilter(
      ['blocked'],
      [RegExp('^regex', caseSensitive: false)],
      <String>{},
    );

    expect(filter.remove(DanmakuElem(content: 'blocked phrase')), isTrue);
    expect(filter.remove(DanmakuElem(content: 'Regex content')), isTrue);
    expect(filter.remove(DanmakuElem(content: 'allowed phrase')), isFalse);
  });

  test('constructor copies rules and public collections cannot stale the cache', () {
    final strings = ['blocked'];
    final regexps = <RegExp>[];
    final uids = <String>{};
    final filter = RuleFilter(strings, regexps, uids);
    final elem = DanmakuElem(content: 'allowed', midHash: '123');
    expect(filter.remove(elem), isFalse);
    strings.add('allowed');
    regexps.add(RegExp('allowed'));
    uids.add('123');
    expect(filter.remove(elem), isFalse);
    expect(filter.count, 1);
    expect(() => filter.dmFilterString.add('allowed'), throwsUnsupportedError);
    expect(() => filter.dmRegExp.add(RegExp('allowed')), throwsUnsupportedError);
    expect(() => filter.dmUid.add('123'), throwsUnsupportedError);
    expect(filter.addUid('123'), isTrue);
    expect(filter.remove(elem), isTrue);
    expect(filter.count, 2);
  });

  test('Hive adapter keeps the existing persisted rule format', () async {
    final directory = await Directory.systemTemp.createTemp('pilimax_rules_');
    try {
      Hive.init(directory.path);
      if (!Hive.isAdapterRegistered(12)) {
        Hive.registerAdapter(RuleFilterAdapter());
      }
      final box = await Hive.openBox<RuleFilter>('rules');
      await box.put('filter', RuleFilter(['word'],
        [RegExp('^TEST', caseSensitive: false)], {'123'}));
      await box.close();
      final reopened = await Hive.openBox<RuleFilter>('rules');
      final loaded = reopened.get('filter')!;
      expect(loaded.count, 3);
      expect(loaded.remove(DanmakuElem(content: 'word')), isTrue);
      expect(loaded.remove(DanmakuElem(content: 'test')), isTrue);
      expect(loaded.remove(DanmakuElem(midHash: '123')), isTrue);
      expect(loaded.addUid('456'), isTrue);
      expect(loaded.remove(DanmakuElem(midHash: '456')), isTrue);
    } finally {
      await Hive.close();
      await directory.delete(recursive: true);
    }
  });
}
