/// 选择器只支持整分钟，向上取整，避免实际间隔不足六分钟。
DateTime earliestPublishMinute(DateTime now) {
  final earliest = now.add(const Duration(minutes: 6));
  final rest = earliest.microsecondsSinceEpoch % Duration.microsecondsPerMinute;
  if (rest == 0) return earliest;
  return earliest.add(
    Duration(microseconds: Duration.microsecondsPerMinute - rest),
  );
}
