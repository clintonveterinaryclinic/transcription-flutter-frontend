// Copies the protos that the app uses from local-dev to .github/local-dev.
//
// Usage: dart run tool/copy_protos.dart
//
// local-dev is another private repo, which the build on GitHub can't read. Run this after
// updating local-dev, and commit the changes together. The build fails if you forget it.
import 'dart:io';

Future<void> main() async {
  // Run from the root of the repo, wherever this is called from
  Directory.current = Directory.fromUri(Platform.script.resolve('..'));

  if (!Directory('local-dev/proto').existsSync()) {
    stderr.writeln('The protos are missing. Run: git submodule update --init');
    exit(1);
  }
  final copy = Directory('.github/local-dev');
  if (copy.existsSync()) copy.deleteSync(recursive: true);

  // Only what is committed, because that's what the version stands for
  final all = await _git(['ls-tree', '-r', '--name-only', 'HEAD', 'proto']);
  // The ones in backend are between our servers, the app can't use them
  final protos = all
      .split('\n')
      .where((path) => path.endsWith('.proto') && !path.contains('/backend/'));
  for (final path in protos) {
    File('${copy.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(await _git(['show', 'HEAD:$path']));
  }
  File('${copy.path}/version')
      .writeAsStringSync(await _git(['rev-parse', 'HEAD']));
  stdout.writeln('Copied ${protos.length} protos');
}

/// Runs git in local-dev
Future<String> _git(List<String> arguments) async {
  final result = await Process.run('git', ['-C', 'local-dev', ...arguments]);
  if (result.exitCode != 0) {
    stderr.write(result.stderr);
    exit(1);
  }
  return result.stdout as String;
}
