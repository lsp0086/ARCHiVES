import 'dart:io';

import 'package:archives_desktop/core/dart_engine.dart';
import 'package:archives_desktop/core/prefs.dart';
import 'package:flutter_test/flutter_test.dart';

/// Vérifie que le moteur Dart (sans 7zz) conserve les permissions et les dates,
/// comme le fait libarchive côté Swift.
void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('arch_attrs');
  });

  tearDown(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('extraction zip : bit exécutable et date conservés', () async {
    final zipPath = '${tmp.path}/exec.zip';
    final sevenZip = Platform.environment['ARCHIVES_7ZZ'] ?? '/opt/homebrew/bin/7zz';

    // On fabrique l'archive avec 7zz quand il est là : c'est lui qui écrit les
    // permissions dans le zip (en-tête « unix »), comme le ferait un vrai outil.
    if (!File(sevenZip).existsSync() && !File('/Users/mir002/liuyang/ARCHiVES/flutter_app/third_party/7zz').existsSync()) {
      return;
    }
    final zzz = File(sevenZip).existsSync() ? sevenZip : '/Users/mir002/liuyang/ARCHiVES/flutter_app/third_party/7zz';

    final src = Directory('${tmp.path}/src')..createSync(recursive: true);
    final script = File('${src.path}/run.sh')..writeAsStringSync('#!/bin/sh\necho hi\n');
    Process.runSync('chmod', ['755', script.path]);
    final plain = File('${src.path}/note.txt')..writeAsStringSync('note');
    Process.runSync('chmod', ['644', plain.path]);
    // date fixe pour comparer ensuite
    Process.runSync('touch', ['-t', '202001021234.56', script.path, plain.path]);
    Process.runSync(zzz, ['a', '-bso0', '-bse1', zipPath, 'src'], workingDirectory: tmp.path);

    final out = '${tmp.path}/out';
    await DartEngine.extract(zipPath, out);

    final gotScript = File('$out/src/run.sh');
    final gotPlain = File('$out/src/note.txt');
    expect(gotScript.existsSync(), isTrue);
    expect(gotPlain.existsSync(), isTrue);

    expect(gotScript.statSync().mode & 0x40, isNonZero, reason: 'le bit exécutable doit revenir');
    expect(gotPlain.statSync().mode & 0x40, isZero, reason: 'un fichier ordinaire ne devient pas exécutable');

    final stamp = gotScript.lastModifiedSync();
    expect(stamp.year, 2020);
    expect(stamp.month, 1);
    expect(stamp.day, 2);
  });

  test('création zip : permissions et dates écrites dans l\'archive', () async {
    final src = Directory('${tmp.path}/data')..createSync(recursive: true);
    final script = File('${src.path}/tool.sh')..writeAsStringSync('#!/bin/sh\n');
    Process.runSync('chmod', ['755', script.path]);
    Process.runSync('touch', ['-t', '202102030405.06', script.path]);

    final zipPath = '${tmp.path}/data.zip';
    await DartEngine.create(
      [src.path],
      zipPath,
      format: ArchiveFormat.zip,
      level: 5,
    );
    expect(File(zipPath).existsSync(), isTrue);

    // On relit avec notre propre extracteur : si le mode et la date ont été
    // écrits dans le zip, ils ressortent.
    final out = '${tmp.path}/back';
    await DartEngine.extract(zipPath, out);
    final back = File('$out/data/tool.sh');
    expect(back.existsSync(), isTrue);
    expect(back.statSync().mode & 0x40, isNonZero);
    expect(back.lastModifiedSync().year, 2021);
  });
}
