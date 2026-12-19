// File operations must not block the UI isolate.
// ignore_for_file: avoid_slow_async_io
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'dart:isolate';

import 'package:PiliMax/pilimax/services/crash/crash_reporter.dart';

import 'package:PiliMax/services/logger.dart';
import 'package:PiliMax/pilimax/utils/log_redactor.dart';
import 'package:catcher_2/catcher_2.dart';

class JsonFileHandler extends ReportHandler {
  final bool enableDeviceParameters;
  final bool enableApplicationParameters;
  final bool enableStackTrace;
  final bool enableCustomParameters;
  final bool printLogs;
  final bool handleWhenRejected;

  static const limit = 2 * 1024 * 1024;
  static Future<void> _tail = Future.value();
  static int failures = 0, rotations = 0;
  static DateTime? lastWrite;
  static bool active = false;
  @visibleForTesting
  static File? testFile;
  static Future<T> serial<T>(Future<T> Function(File) action) {
    final result = _tail.then(
      (_) async => action(testFile ?? await LoggerUtils.getLogsPath()),
    );
    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {
        failures++;
      },
    );
    return result;
  }

  static List<File> files(File f) => [
    f,
    File('${f.path}.1'),
    File('${f.path}.2'),
  ];

  static String? _environment;
  static Future<void> clear() => serial((f) async {
    for (final file in files(f)) {
      if (await file.exists()) await file.delete();
    }
    lastWrite = null;
    _environment = null;
  });

  static Future<void> append(String line) => serial((f) async {
    final record = jsonDecode(line) as Map<String, dynamic>;
    final environment = jsonEncode([
      record['deviceParameters'],
      record['applicationParameters'],
    ]);
    final full = utf8.encode('$line\n');
    var bytes = full;
    if (environment == _environment &&
        await f.exists() &&
        await f.length() > 0) {
      record
        ..remove('deviceParameters')
        ..remove('applicationParameters')
        ..['reuseEnvironment'] = true;
      bytes = utf8.encode('${jsonEncode(record)}\n');
    }
    if (full.length > limit) throw const FormatException('Record too large');
    final parts = files(f);
    if (await f.exists() && await f.length() + bytes.length > limit) {
      if (await parts.last.exists()) await parts.last.delete();
      if (await parts[1].exists()) await parts[1].rename(parts[2].path);
      await f.rename(parts[1].path);
      rotations++;
      bytes = full;
    }
    await f.writeAsBytes(bytes, mode: FileMode.append);
    _environment = environment;
    lastWrite = DateTime.now();
  });

  static Future<({List<String> lines, int bytes, int damaged})> read({
    int? count,
  }) => serial(
    (f) => Isolate.run(() {
      final lines = <String>[];
      var bytes = 0, damaged = 0;
      for (final file in files(f)) {
        if (!file.existsSync()) continue;
        final length = file.lengthSync();
        bytes += length;
        if (count != null && lines.length >= count) continue;
        final handle = file.openSync();
        try {
          if (length > limit) {
            handle.setPositionSync(length - limit);
            damaged++;
          }
          final raw = utf8
              .decode(handle.readSync(limit), allowMalformed: true)
              .split('\n');
          if (length > limit) raw.removeAt(0);
          final records = <Map<String, dynamic>>[];
          Object? device, app;
          for (final line in raw) {
            if (line.trim().isEmpty) continue;
            try {
              final decoded = jsonDecode(line) as Map<String, dynamic>;
              if (DateTime.tryParse(decoded['dateTime'] as String) == null) {
                throw const FormatException();
              }
              Report.fromJson(decoded);
              if (decoded.remove('reuseEnvironment') == true) {
                if (device != null) decoded['deviceParameters'] = device;
                if (app != null) decoded['applicationParameters'] = app;
              } else {
                device = decoded['deviceParameters'];
                app = decoded['applicationParameters'];
              }
              final previous = records.lastOrNull;
              if (previous != null &&
                  previous['error'] == decoded['error'] &&
                  previous['stackTrace'] == decoded['stackTrace'] &&
                  previous['customParameters']?['diagnosticSession'] != null &&
                  previous['customParameters']['diagnosticSession'] ==
                      decoded['customParameters']?['diagnosticSession'] &&
                  DateTime.parse(decoded['dateTime'])
                          .difference(DateTime.parse(previous['dateTime']))
                          .inMilliseconds
                          .abs() <
                      2000) {
                final custom = previous['customParameters'];
                custom['occurrences'] = (custom['occurrences'] ?? 1) + 1;
                custom['lastAt'] = decoded['dateTime'];
              } else {
                records.add(decoded);
              }
            } catch (_) {
              damaged++;
            }
          }
          for (final item in records.reversed) {
            lines.add(jsonEncode(LogRedactor.redact(item)));
            if (count != null && lines.length >= count) break;
          }
        } finally {
          handle.closeSync();
        }
      }
      return (lines: lines, bytes: bytes, damaged: damaged);
    }),
  );

  JsonFileHandler._({
    this.enableDeviceParameters = true,
    this.enableApplicationParameters = true,
    this.enableStackTrace = true,
    this.enableCustomParameters = true,
    this.printLogs = false,
    this.handleWhenRejected = false,
  });

  static Future<JsonFileHandler?> init({
    bool enableDeviceParameters = true,
    bool enableApplicationParameters = true,
    bool enableStackTrace = true,
    bool enableCustomParameters = true,
    bool printLogs = false,
    bool handleWhenRejected = false,
  }) async {
    try {
      active = true;
      return JsonFileHandler._(
        enableDeviceParameters: enableDeviceParameters,
        enableApplicationParameters: enableApplicationParameters,
        enableStackTrace: enableStackTrace,
        enableCustomParameters: enableCustomParameters,
        printLogs: printLogs,
        handleWhenRejected: handleWhenRejected,
      );
    } catch (e, s) {
      logger.e('Init log file', error: e, stackTrace: s);
      return null;
    }
  }

  @override
  Future<bool> handle(Report report) async {
    try {
      await _processReport(report);
      return true;
    } catch (_) {
      // Reporting a failed write via Catcher would recursively enqueue it.
      return false;
    }
  }

  Future<void> _processReport(Report report) {
    if (printLogs) {
      logger.d('Writing report to file');
    }
    final json = report.toJson(
      enableDeviceParameters: enableDeviceParameters,
      enableApplicationParameters: enableApplicationParameters,
      enableStackTrace: enableStackTrace,
      enableCustomParameters: enableCustomParameters,
    );
    return append(
      jsonEncode(
        LogRedactor.redact({
          ...json,
          'customParameters': {
            ...report.customParameters,
            'diagnosticSession': CrashReporter.sessionId,
            'eventId': DateTime.now().microsecondsSinceEpoch,
          },
        }),
      ),
    );
  }
}
