import 'dart:collection';

import 'package:PiliMax/pilimax/utils/log_redactor.dart';

/// Bounded, process-local evidence. This does not change playback or retry it.
abstract final class PlayerDiagnostics {
  static final _events = Queue<String>();
  static String Function()? snapshot;
  static String? _lastEvent;
  static int _nativeEvents = 0;
  static void Function(String)? persistFailure;
  static bool _failurePersisted = false;

  static void beginSource() {
    _nativeEvents = 0;
    _failurePersisted = false;
    _lastEvent = null;
  }

  static void record(String message, {bool native = false}) {
    if (native && _nativeEvents >= 40) return;
    final safe = LogRedactor.redactText(message);
    final bounded = safe.length > 1400 ? safe.substring(0, 1400) : safe;
    if (_lastEvent == bounded) return;
    _lastEvent = bounded;
    if (native) _nativeEvents++;
    if (_events.length >= 100) _events.removeFirst();
    _events.add('${DateTime.now().toIso8601String()} $bounded');
    if (!_failurePersisted &&
        (bounded.contains('No video or audio streams selected') ||
            bounded.contains('surface wait >=10s'))) {
      _failurePersisted = true;
      try {
        persistFailure?.call(exportText());
      } catch (_) {
        // Diagnostics must not interrupt playback.
      }
    }
  }

  static String exportText() {
    String current;
    try {
      current = snapshot?.call() ?? 'No active player';
    } catch (_) {
      current = 'Player snapshot unavailable';
    }
    return LogRedactor.redactText(
      '===== Player diagnostics (current process, bounded history) =====\n'
      'Export snapshot: $current\n${_events.join('\n')}',
    );
  }
}
