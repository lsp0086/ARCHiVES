import 'dart:io';
import 'dart:math';

import 'dart_engine.dart';
import 'errors.dart';
import 'name_simplifier.dart';
import 'prefs.dart';
import 'seven_zip.dart';
import 'volumes.dart';

/// Extraction : 7zz quand il est là (mots de passe, RAR, 7z), sinon moteur Dart (zip, tar, gz, bz2, xz, zst).
class Extractor {
  /// Extrait [archive] dans un nouveau dossier de [parent] et renvoie ce dossier.
  /// [password] null = sans mot de passe (lève `needsPassword` si l'archive est protégée).
  static Future<String> extract(
    String archive, {
    required String parent,
    required Prefs prefs,
    String? password,
    CancelFlag? cancel,
    void Function(double)? progress,
  }) async {
    final first = Volumes.first(archive);
    final tmp = '$parent${Platform.pathSeparator}.ARCHiVES-${_randomSuffix()}';
    Directory(tmp).createSync();
    var done = false;
    try {
      if (SevenZip.available) {
        await SevenZip.extract(first, tmp, password: password, cancel: cancel, progress: progress);
      } else {
        await DartEngine.extract(first, tmp, password: password, cancel: cancel, progress: progress);
      }
      if (cancel?.isSet == true) throw ArchiveError.cancelled();

      final name = NameSimplifier.folderName(
        NameHelpers.nameOf(first),
        simplifyName: prefs.simplifyName,
        maxLength: prefs.maxNameLength,
      );
      final target = NameSimplifier.unique(name, parent);
      final children = Directory(tmp).listSync(followLinks: false);
      if (prefs.flattenSingleRoot && children.length == 1 && children.first is Directory) {
        Directory(children.first.path).renameSync(target);
        Directory(tmp).deleteSync(recursive: true);
      } else {
        Directory(tmp).renameSync(target);
      }
      done = true;
      return target;
    } finally {
      if (!done) {
        try {
          Directory(tmp).deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  static String _randomSuffix() {
    const chars = '0123456789ABCDEF';
    final rnd = Random();
    return List.generate(8, (_) => chars[rnd.nextInt(chars.length)]).join();
  }
}
