import 'dart:io';

/// Audits fork routing: reports forks nobody imports and upstream originals
/// that are still referenced somewhere (dual-implementation risk).
///
///   dart tool/pilimax/check_fork_references.dart
String _normalizePosix(String path) {
  final parts = path.split('/');
  final normalized = <String>[];
  for (final part in parts) {
    if (part.isEmpty || part == '.') {
      continue;
    }
    if (part == '..') {
      if (normalized.isNotEmpty && normalized.last != '..') {
        normalized.removeLast();
      } else {
        normalized.add(part);
      }
      continue;
    }
    normalized.add(part);
  }
  return normalized.join('/');
}

// Scan the directive preamble, including split lines and conditional URIs.
// Keep this check runnable before Flutter packages are fetched.
final _preambleToken = RegExp(
  r'''//[^\r\n]*|/\*[\s\S]*?\*/|r?'(?:\\.|[^'\\])*'|r?"(?:\\.|[^"\\])*"|[\w$]+|[;()]''',
);

Iterable<String> _dependencies(String file) sync* {
  final src = File(file).readAsStringSync();
  var directive = false;
  var depth = 0;
  for (final match in _preambleToken.allMatches(src)) {
    final token = match[0]!;
    if (token.startsWith('/')) continue;
    if (!directive) {
      if (const {'import', 'export', 'part'}.contains(token)) {
        directive = true;
      } else if (const {
        'class',
        'enum',
        'mixin',
        'extension',
        'typedef',
        'final',
        'const',
        'void',
        'abstract',
        'sealed',
        'var',
      }.contains(token)) {
        break;
      }
      continue;
    }
    if (token == ';' || token == 'of') {
      directive = false;
      depth = 0;
      continue;
    }
    if (token == '(') depth++;
    if (token == ')') depth--;
    if (depth != 0 || !(token.endsWith("'") || token.endsWith('"'))) continue;
    final uri = token.substring(
      token.startsWith('r') ? 2 : 1,
      token.length - 1,
    );
    if (uri.startsWith('package:PiliMax/')) {
      yield _normalizePosix('lib/${uri.substring('package:PiliMax/'.length)}');
    } else if (!uri.contains(':')) {
      final directory = file.substring(0, file.lastIndexOf('/'));
      yield _normalizePosix('$directory/$uri');
    }
  }
}

void main() {
  final mapFile = File('tool/pilimax/fork_map.tsv');
  final forks = <String, String>{};
  final targets = <String>{};
  final issues = <String>[];
  for (final line in mapFile.readAsLinesSync()) {
    final columns = line.split('\t');
    if (columns.first != 'fork') continue;
    if (columns.length != 3 ||
        !columns[1].startsWith('lib/') ||
        !columns[2].startsWith('lib/pilimax/forks/') ||
        columns
            .skip(1)
            .any((p) => p != _normalizePosix(p) || p.contains('\\'))) {
      issues.add('INVALID-MAPPING $line');
      continue;
    }
    final original = columns[1];
    final target = columns[2];
    if (forks.containsKey(original) || !targets.add(target)) {
      issues.add('DUPLICATE-MAPPING $line');
      continue;
    }
    forks[original] = target;
    for (final path in [original, target]) {
      if (!File(path).existsSync()) issues.add('MISSING-FILE $path');
    }
  }
  if (forks.isEmpty) issues.add('EMPTY-FORK-MAP');
  final seen = <String>{};
  final pending = <String>['lib/main.dart'];
  if (!File(pending.first).existsSync()) {
    issues.add('MISSING-ENTRY lib/main.dart');
  }
  while (pending.isNotEmpty) {
    final file = pending.removeLast();
    if (!seen.add(file) || !File(file).existsSync()) continue;
    if (forks.containsKey(file)) {
      issues.add('ORIGINAL-STILL-REFERENCED $file');
      // An upstream comparison file must never make its own fork appear live.
      continue;
    }
    try {
      pending.addAll(_dependencies(file).where((p) => p.startsWith('lib/')));
    } on Object catch (error) {
      issues.add('SOURCE-READ-ERROR $file: $error');
    }
  }
  for (final target in targets.difference(seen)) {
    issues.add('UNUSED-FORK $target (not reachable from lib/main.dart)');
  }
  final root = Directory('lib/pilimax/forks');
  if (root.existsSync()) {
    for (final file
        in root
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()) {
      final path = file.path.replaceAll('\\', '/');
      if (!path.endsWith('.dart') || targets.contains(path)) continue;
      // This legacy search card has no upstream counterpart or production route.
      // Keep it visible until the owner decides whether to reintroduce its layout.
      if (path ==
              'lib/pilimax/forks/pages/search_panel/all/widgets/pgc_card_v_search.dart' &&
          !seen.contains(path)) {
        stdout.writeln('UNMAPPED-INACTIVE $path (legacy search card)');
      } else {
        issues.add('UNMAPPED-FORK $path');
      }
    }
  }
  if (issues.isNotEmpty) {
    for (final issue in issues) {
      stderr.writeln(issue);
    }
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Validated ${forks.length} fork routes from lib/main.dart. '
    'Tests, tools and comparison files do not count as production imports.',
  );
}
