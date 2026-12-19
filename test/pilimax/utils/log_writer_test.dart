import 'dart:io';
import 'dart:convert';

import 'package:PiliMax/utils/json_file_handler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('failed open does not poison writes and clear is ordered', () async {
    final root = Directory.systemTemp.createTempSync();
    addTearDown(() {
      JsonFileHandler.testFile = null;
      root.deleteSync(recursive: true);
    });
    final file = File('${root.path}/missing/log');
    JsonFileHandler.testFile = file;
    String row(String text) => jsonEncode({
      'error': text,
      'dateTime': '2026-01-01T10:00:00',
      'customParameters': {'diagnosticSession': 'one'},
      'deviceParameters': {'model': 'test'},
    });
    await expectLater(
      JsonFileHandler.append(row('fail')),
      throwsA(isA<FileSystemException>()),
    );
    file.parent.createSync();
    await JsonFileHandler.append(row('before'));
    await JsonFileHandler.append(row('before'));
    final first = await JsonFileHandler.read();
    expect(first.lines, hasLength(1));
    expect(
      jsonDecode(first.lines.single)['customParameters']['occurrences'],
      2,
    );
    await Future.wait([
      JsonFileHandler.clear(),
      JsonFileHandler.append(row('after')),
    ]);
    file.writeAsStringSync('broken\n', mode: FileMode.append);
    final after = await JsonFileHandler.read();
    expect(after.damaged, 1);
    expect(jsonDecode(after.lines.single)['error'], 'after');
  });
}
