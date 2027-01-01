import 'dart:io';

/// On Windows a closed file can briefly remain open by another process or
/// pending deletion. Only retry fixture cleanup, never the operation under test.
Future<void> deleteTestDirectory(Directory directory) async {
  for (var attempt = 0; ; attempt++) {
    try {
      await directory.delete(recursive: true);
      return;
    } on FileSystemException catch (error) {
      final code = error.osError?.errorCode;
      if (!Platform.isWindows || (code != 32 && code != 145) || attempt >= 5) {
        rethrow;
      }
      await Future<void>.delayed(Duration(milliseconds: 25 << attempt));
    }
  }
}
