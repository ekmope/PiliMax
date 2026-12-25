import 'package:PiliMax/pilimax/services/playback/player_diagnostics.dart';

void main() {
  void check(bool condition, String message) {
    if (!condition) throw StateError(message);
  }

  PlayerDiagnostics.beginSource();
  for (var i = 0; i < 60; i++) {
    PlayerDiagnostics.record('native-event-$i ', native: true);
  }
  var output = PlayerDiagnostics.exportText();
  check(output.contains('native-event-39 '), 'Native evidence missing');
  check(!output.contains('native-event-40 '), 'Native limit exceeded');
  for (var i = 0; i < 110; i++) {
    PlayerDiagnostics.record('bounded-event-$i ');
  }
  PlayerDiagnostics.record('https://example.com/video?token=secret-marker');
  PlayerDiagnostics.snapshot = () => throw StateError('disposed');
  output = PlayerDiagnostics.exportText();
  check(!output.contains('native-event-'), 'Old events not evicted');
  check(!output.contains('secret-marker'), 'URL secret leaked');
  check(output.contains('snapshot unavailable'), 'Snapshot failure escaped');
  check(output.split('\n').length <= 102, 'History limit exceeded');
  // ignore: avoid_print
  print('Player diagnostics checks passed');
}
