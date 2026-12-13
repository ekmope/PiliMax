import 'dart:io' show Platform;

import 'package:jnigen/jnigen.dart';

Future<void> main(List<String> args) async {
  final packageRoot = Platform.script.resolve('../');
  final generator = JniGenerator(
    input: Input(
      classes: [
        'com.PiliMax.android.AndroidHelper',
        'java.lang.Runnable',
      ],
      androidSdk: AndroidSdk(addGradleDeps: true),
      sourcePath: [packageRoot.resolve('android/app/src/main/java')],
    ),
    output: Output(
      dart: DartOutput(
        path: packageRoot.resolve('lib/utils/android/bindings.g.dart'),
        structure: OutputStructure.singleFile,
      ),
    ),
  );
  await generator.generate();
}
