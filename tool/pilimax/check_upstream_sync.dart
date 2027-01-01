import 'dart:convert';
import 'dart:io';

/// Offline drift audit. No fetch, merge, checkout or deletion is performed.
const _kinds = {'fork', 'modified', 'deleted', 'moved', 'local', 'retired'};

Future<String?> _commit(String ref) async {
  final result = await Process.run('git', [
    'rev-parse',
    '--verify',
    '--quiet',
    '--end-of-options',
    '$ref^{commit}',
  ]);
  if (result.exitCode != 0) return null;
  return (result.stdout as String).trim();
}

Future<Map<String, String>> _diff(String snapshot, [String? tip]) async {
  // Compare both sides of renames as delete + add, keeping path bytes intact.
  final result = await Process.run('git', [
    '--no-optional-locks',
    'diff',
    '--name-status',
    '--no-renames',
    '-z',
    snapshot,
    ?tip,
    '--',
  ], stdoutEncoding: utf8);
  if (result.exitCode != 0) {
    throw StateError('git diff failed: ${result.stderr}');
  }
  final parts = (result.stdout as String).split('\x00');
  final changes = {
    for (var i = 0; i + 1 < parts.length; i += 2) parts[i + 1]: parts[i],
  };
  if (tip == null) {
    // git diff does not include new files until they are staged.
    final untracked = await Process.run('git', [
      '--no-optional-locks',
      'ls-files',
      '--others',
      '--exclude-standard',
      '-z',
    ], stdoutEncoding: utf8);
    if (untracked.exitCode != 0) throw StateError('git ls-files failed');
    for (final path in (untracked.stdout as String).split('\x00')) {
      if (path.isNotEmpty) changes.putIfAbsent(path, () => 'A');
    }
  }
  return changes;
}

void _status(String line, {bool warning = false}) {
  stdout.writeln(line);
  if (Platform.environment['GITHUB_STEP_SUMMARY'] case final path?
      when path.isNotEmpty) {
    File(path).writeAsStringSync('- $line\n', mode: FileMode.append);
    if (warning) stdout.writeln('::warning::$line');
  }
}

Future<void> main(List<String> args) async {
  final warnOnly = args.contains('--warn-only');
  final upstreamRef =
      Platform.environment['PILIMAX_UPSTREAM'] ?? 'upstream/main';
  final mapFile = File('tool/pilimax/fork_map.tsv');
  final rows = <String, (String, String)>{};
  String? snapshot;
  for (final line in mapFile.readAsLinesSync()) {
    if (line.startsWith('# snapshot=')) {
      if (snapshot != null) throw const FormatException('Duplicate snapshot');
      snapshot = line.substring('# snapshot='.length).trim();
    }
    if (line.trim().isEmpty || line.startsWith('#')) continue;
    final columns = line.split('\t');
    if (columns.length != 3 ||
        !_kinds.contains(columns[0]) ||
        columns[1].isEmpty ||
        rows.containsKey(columns[1])) {
      throw FormatException('Invalid or duplicate map entry: $line');
    }
    rows[columns[1]] = (columns.first, columns.last);
  }
  if (snapshot == null ||
      !RegExp(r'^[0-9a-f]{40}$').hasMatch(snapshot) ||
      rows.isEmpty) {
    throw const FormatException('Missing snapshot or map entries');
  }
  if (await _commit(snapshot) == null) {
    _status('SKIPPED missing snapshot $snapshot', warning: true);
    if (!warnOnly) exitCode = 1;
    return;
  }

  final local = await _diff(snapshot);
  var missing = 0;
  final additions = <String>{};
  for (final entry in local.entries) {
    final path = entry.key;
    if (entry.value == 'A') {
      additions.add(path);
      continue;
    }
    final kind = rows[path]?.$1;
    final expected = entry.value == 'D'
        ? const {'deleted', 'moved'}
        : const {'fork', 'modified'};
    if (!expected.contains(kind)) {
      stdout.writeln('UNCOVERED ${entry.value} $path');
      missing++;
    }
  }
  var adapted = 0;
  for (final entry in rows.entries) {
    final path = entry.key;
    final (kind, target) = entry.value;
    if (kind == 'fork' && local[path] == 'M') {
      adapted++;
      stdout.writeln(
        'ADAPTED-ANCHOR $path (compare with the snapshot for exact upstream content)',
      );
    }
    final valid = switch (kind) {
      'modified' => local[path] == 'M' || local[path] == 'T',
      'deleted' => local[path] == 'D',
      'moved' => local[path] == 'D' && File(target).existsSync(),
      'fork' => File(path).existsSync() && File(target).existsSync(),
      'local' => additions.contains(path),
      'retired' => !File(path).existsSync(),
      _ => false,
    };
    if (!valid) {
      missing++;
      stdout.writeln('REVIEW-MAPPING $kind $path -> $target');
    }
  }
  _status(
    'LOCAL ${rows.length} map entries, $adapted adapted comparison files, '
    '${additions.length} local additions, $missing coverage issues. Baseline $snapshot',
    warning: missing > 0,
  );
  if (missing > 0 && !warnOnly) exitCode = 1;

  final upstream = await _commit(upstreamRef);
  if (upstream == null) {
    _status(
      'SKIPPED upstream comparison, missing ref $upstreamRef',
      warning: true,
    );
    if (!warnOnly) exitCode = 1;
    return;
  }
  final changed = await _diff(snapshot, upstream);
  var hits = 0;
  for (final path in changed.keys) {
    // Upstream may independently introduce a path currently owned by this fork.
    final row = rows[path];
    if (row == null && !local.containsKey(path)) continue;
    final (kind, target) =
        row ?? (additions.contains(path) ? 'local' : 'unmapped', '-');
    stdout.writeln(
      '${kind.toUpperCase()}-DRIFT $path -> $target (review manually)',
    );
    hits++;
  }
  final status = hits > 0
      ? 'DRIFT'
      : missing > 0
      ? 'LOCAL-ISSUES'
      : 'CHECKED';
  _status(
    '$status $snapshot..$upstream ($upstreamRef), ${changed.length} upstream paths changed, '
    '$hits overlapping paths, ${warnOnly ? "warn-only" : "strict"}.',
    warning: hits > 0 || missing > 0,
  );
  if (hits > 0 && !warnOnly) exitCode = 1;
}
