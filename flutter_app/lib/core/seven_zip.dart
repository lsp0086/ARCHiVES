import 'dart:convert';
import 'dart:io';

import 'errors.dart';
import 'i18n.dart';
import 'prefs.dart';

/// 7zz / 7z embarqué ou installé : archives protégées par mot de passe (zip AES, 7z, RAR), 7z, RAR et formats exotiques.
/// Le mot de passe passe par -p, seulement pour la durée du traitement.
class SevenZip {
  static String? _cached;
  static bool _resolved = false;

  static String get _exeDir => File(Platform.resolvedExecutable).parent.path;

  /// Emplacements cherchés, dans l'ordre : variable d'environnement, binaire embarqué, emplacements usuels.
  static List<String> get candidates {
    final out = <String>[];
    final env = Platform.environment['ARCHIVES_7ZZ'];
    if (env != null && env.isNotEmpty) out.add(env);
    if (Platform.isMacOS) {
      out.add('$_exeDir/../Resources/7zz');
    } else if (Platform.isWindows) {
      out.add('$_exeDir/7zz.exe');
      out.add('$_exeDir/7z.exe');
      out.add('$_exeDir/7za.exe');
    } else {
      out.add('$_exeDir/7zz');
      out.add('$_exeDir/7z');
    }
    out.addAll(const [
      '/opt/homebrew/bin/7zz',
      '/usr/local/bin/7zz',
      '/usr/bin/7zz',
      '/usr/bin/7z',
      '/usr/bin/7za',
      '/opt/homebrew/bin/7z',
    ]);
    return out;
  }

  /// Chemin du binaire 7zz/7z, null s'il est introuvable.
  static String? get binary {
    if (_resolved) return _cached;
    _resolved = true;
    for (final c in candidates) {
      if (_executable(c)) {
        _cached = c;
        return c;
      }
    }
    for (final name in Platform.isWindows ? const ['7z.exe', '7zz.exe'] : const ['7zz', '7z', '7za']) {
      final found = _which(name);
      if (found != null) {
        _cached = found;
        return found;
      }
    }
    return null;
  }

  static bool get available => binary != null;

  static bool _executable(String path) {
    try {
      return File(path).existsSync() && FileStat.statSync(path).mode & 0x49 != 0; // 0111
    } catch (_) {
      return false;
    }
  }

  static String? _which(String name) {
    final path = Platform.environment['PATH'];
    if (path == null) return null;
    for (final dir in path.split(Platform.isWindows ? ';' : ':')) {
      if (dir.isEmpty) continue;
      final c = '$dir${Platform.pathSeparator}$name';
      if (_executable(c)) return c;
    }
    return null;
  }

  /// Remet la recherche à zéro (tests, changement d'environnement).
  static void resetCache() {
    _resolved = false;
    _cached = null;
  }

  static final RegExp _percent = RegExp(r'(\d{1,3})%(?!.*\d%)');

  static Future<RunResult> run(
    List<String> args, {
    String? cwd,
    CancelFlag? cancel,
    void Function(double)? progress,
  }) async {
    final bin = binary;
    if (bin == null) throw ArchiveError(ArchiveErrorKind.failed, L('7zz introuvable'));
    final Process process;
    try {
      process = await Process.start(bin, args, workingDirectory: cwd);
    } on ProcessException catch (e) {
      throw ArchiveError(ArchiveErrorKind.failed, e.message);
    }
    process.stdin.close();
    final all = StringBuffer();
    var buffer = '';
    void onChunk(List<int> chunk) {
      final s = utf8.decode(chunk, allowMalformed: true);
      all.write(s);
      if (progress == null) return;
      buffer = (buffer + s);
      if (buffer.length > 400) buffer = buffer.substring(buffer.length - 200);
      final m = _percent.firstMatch(buffer);
      if (m != null) {
        final v = double.tryParse(m.group(1)!);
        if (v != null) progress((v / 100).clamp(0.0, 1.0));
      }
    }

    final outDone = process.stdout.listen(onChunk).asFuture<void>();
    final errDone = process.stderr.listen(onChunk).asFuture<void>();
    var finished = false;
    final exitCode = process.exitCode.then((c) {
      finished = true;
      return c;
    });
    while (!finished) {
      if (cancel?.isSet == true) {
        process.kill();
        await Future.wait([outDone.catchError((_) {}), errDone.catchError((_) {})]);
        throw ArchiveError.cancelled();
      }
      await Future.any<void>([
        exitCode.then((_) {}),
        Future<void>.delayed(const Duration(milliseconds: 120)),
      ]);
    }
    await Future.wait([outDone.catchError((_) {}), errDone.catchError((_) {})]);
    if (cancel?.isSet == true) throw ArchiveError.cancelled();
    return RunResult(await exitCode, all.toString());
  }

  static bool isPasswordProblem(String out) {
    final o = out.toLowerCase();
    return o.contains('wrong password') ||
        o.contains('enter password') ||
        o.contains('cannot open encrypted archive') ||
        (o.contains('encrypted') && (o.contains('data error') || o.contains('crc failed')));
  }

  /// Extrait [archive] dans [dir] (dossier existant). [password] null = aucun.
  static Future<void> extract(
    String archive,
    String dir, {
    String? password,
    CancelFlag? cancel,
    void Function(double)? progress,
  }) async {
    final args = <String>[
      'x', '-y', '-bsp1', '-bso0', '-bse1', '-aou', '-o$dir',
      '-xr!__MACOSX', '-xr!.DS_Store', '-xr!._*',
      // « -p » seul : échoue au lieu de demander (stdin fermé)
      if (password != null) '-p$password' else '-p',
      archive,
    ];
    final r = await run(args, cancel: cancel, progress: progress);
    if (r.status == 0) return;
    if (isPasswordProblem(r.output)) {
      throw password == null ? ArchiveError.needsPassword() : ArchiveError.wrongPassword();
    }
    throw ArchiveError(ArchiveErrorKind.failed, lastLines(r.output));
  }

  /// Crée une archive. Avec mot de passe : 7z chiffre aussi les noms de fichiers, zip en AES-256.
  static Future<void> create(
    List<String> sources,
    String output, {
    required ArchiveFormat format,
    String? password,
    int level = 5,
    CancelFlag? cancel,
    void Function(double)? progress,
  }) async {
    final args = <String>['a', '-y', '-bsp1', '-bso0', '-bse1', '-snl', '-xr!.DS_Store'];
    switch (format) {
      case ArchiveFormat.zip:
        args.addAll(const ['-tzip', '-mem=AES256']);
      case ArchiveFormat.sevenZip:
        args.addAll(const ['-t7z', '-mhe=on']);
    }
    args.add('-mx=$level');
    if (password != null && password.isNotEmpty) args.add('-p$password');
    args.add(output);
    // chemins relatifs au dossier parent commun : l'archive contient « nom/… », pas le chemin complet
    final parent = File(sources.first).parent.path;
    args.addAll(sources.map((s) => s.split(Platform.pathSeparator).last));
    final r = await run(args, cwd: parent, cancel: cancel, progress: progress);
    if (r.status != 0) {
      try {
        File(output).deleteSync();
      } catch (_) {}
      throw ArchiveError(ArchiveErrorKind.failed, lastLines(r.output));
    }
  }

  static String lastLines(String s) {
    final lines = s
        .split(RegExp(r'\r?\n'))
        .where((l) => l.trim().isNotEmpty && !l.contains('%'))
        .toList();
    return lines.length <= 3 ? lines.join(' ') : lines.sublist(lines.length - 3).join(' ');
  }
}

class RunResult {
  RunResult(this.status, this.output);
  final int status;
  final String output;
}
