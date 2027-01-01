import 'package:PiliMax/pages/dynamics_create/schedule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('定时发布最早整分钟保留完整六分钟，跨小时和跨年也成立', () {
    expect(
      earliestPublishMinute(DateTime(2026, 1, 1, 10, 54)),
      DateTime(2026, 1, 1, 11),
    );
    expect(
      earliestPublishMinute(DateTime(2026, 1, 1, 10, 58, 1)),
      DateTime(2026, 1, 1, 11, 5),
    );
    expect(
      earliestPublishMinute(DateTime(2026, 12, 31, 23, 58, 0, 0, 1)),
      DateTime(2027, 1, 1, 0, 5),
    );
  });
}
