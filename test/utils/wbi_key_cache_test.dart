import 'package:PiliMax/pilimax/forks/utils/wbi_sign.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 2, 3);
  final fresh = 'a' * 32;
  final old = 'b' * 32;
  late int attempts;
  late int timestamp;
  late String key;
  late bool fail;
  late WbiKeyManager manager;

  setUp(() {
    attempts = 0;
    timestamp = DateTime(2026, 1, 3).millisecondsSinceEpoch;
    key = old;
    fail = false;
    manager = WbiKeyManager(
      clock: () => now,
      readCachedKey: () => key,
      readCachedTimestamp: () => timestamp,
      fetchKey: () async {
        attempts++;
        if (fail) throw StateError('offline');
        return fresh;
      },
      writeCachedKey: (value) async {
        key = value;
      },
      writeCachedTimestamp: (value) async {
        timestamp = value;
      },
    );
  });

  test(
    'same day of another month refreshes once for concurrent callers',
    () async {
      expect(await Future.wait([manager.getKey(), manager.getKey()]), [
        fresh,
        fresh,
      ]);
      expect(await manager.getKey(), fresh);
      expect(attempts, 1);
    },
  );

  test('fallback leaves timestamp stale and allows immediate retry', () async {
    final previous = timestamp;
    fail = true;
    expect(await manager.getKey(), old);
    expect(timestamp, previous);
    fail = false;
    expect(await manager.getKey(), fresh);
    expect(attempts, 2);
  });
}
