import 'package:PiliMax/models_new/history/list.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('history item progress', () {
    final item = HistoryItemModel(history: .new());
    expect(item.progress, null);
    const progressInSeconds = 100;
    item.progress = progressInSeconds;
    expect(item.progress, progressInSeconds);
    expect(
      item.takePlaybackProgress(),
      progressInSeconds * Duration.millisecondsPerSecond,
    );
    expect(item.takePlaybackProgress(), null);
    expect(item.progress, progressInSeconds);

    const finish = -1;
    final item2 = HistoryItemModel(history: .new())..progress = finish;
    expect(item2.progress, finish);
    expect(item2.takePlaybackProgress(), 0);
    expect(item2.takePlaybackProgress(), null);
    expect(item2.progress, finish);
  });
}
