// Generates Dart code from the .proto files in local-dev/proto.
//
// Usage: dart run tool/apply_proto.dart
//
// Needs protoc on the PATH. The Dart plugin comes from the protoc_plugin dev
// dependency, so its version is pinned by pubspec.lock.
import 'dart:io';
import 'dart:isolate';

Future<void> main() async {
  // Run from the root of the repo, wherever this is called from
  Directory.current = Directory.fromUri(Platform.script.resolve('..'));

  final protoDir = Directory('local-dev/proto');
  final outDir = Directory('lib/generated');

  if (!protoDir.existsSync()) {
    _fail('${protoDir.path} is missing. Run: git submodule update --init');
  }

  try {
    await Process.run('protoc', ['--version']);
  } on ProcessException {
    _fail(
      'protoc was not found on the PATH. See the Protobuf section of README.md.',
    );
  }

  // The ones in backend are between our servers, the app can't use them
  final protoFiles = [
    for (final entity in protoDir.listSync(recursive: true))
      if (entity is File &&
          entity.path.endsWith('.proto') &&
          !entity.uri.path.contains('/cvc/transcription/backend/'))
        entity.path,
  ]..sort();

  // Remove the old generated code, so deleted protos don't leave files behind
  if (outDir.existsSync()) outDir.deleteSync(recursive: true);
  outDir.createSync(recursive: true);

  final protoc = await Process.start('protoc', [
    '--proto_path=${protoDir.path}',
    '--plugin=protoc-gen-dart=${await _writePluginLauncher()}',
    '--dart_out=grpc:${outDir.path}',
    ...protoFiles,
  ], mode: ProcessStartMode.inheritStdio);

  exitCode = await protoc.exitCode;
  if (exitCode == 0) {
    stdout.writeln('Generated ${outDir.path} from ${protoFiles.length} protos');
  }
}

/// protoc can only start a plugin that is a single executable, so this writes
/// a small script that runs protoc_plugin with the current Dart SDK.
Future<String> _writePluginLauncher() async {
  final library = await Isolate.resolvePackageUri(
    Uri.parse('package:protoc_plugin/protoc.dart'),
  );
  final packages = await Isolate.packageConfig;
  if (library == null || packages == null) {
    _fail('protoc_plugin was not found. Run: flutter pub get');
  }

  final dart = Platform.resolvedExecutable;
  final plugin = library.resolve('../bin/protoc_plugin.dart').toFilePath();
  final command = '"$dart" "--packages=${packages.toFilePath()}" "$plugin"';

  final launcher = File(
    '.dart_tool/protoc-gen-dart${Platform.isWindows ? '.bat' : ''}',
  ).absolute;
  if (Platform.isWindows) {
    launcher.writeAsStringSync('@echo off\r\n$command\r\n');
  } else {
    launcher.writeAsStringSync('#!/bin/sh\nexec $command\n');
    await Process.run('chmod', ['+x', launcher.path]);
  }
  return launcher.path;
}

Never _fail(String message) {
  stderr.writeln(message);
  exit(1);
}
