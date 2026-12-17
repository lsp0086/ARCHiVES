import 'dart:io';

import 'dart_engine.dart';
import 'errors.dart';
import 'i18n.dart';
import 'name_simplifier.dart';
import 'prefs.dart';
import 'seven_zip.dart';

/// Compression : 7zz quand il est là (7z, mots de passe), sinon moteur Dart (zip sans mot de passe).
class Compressor {
  /// Nom et emplacement de l'archive : « nom.zip » à côté d'une source unique, « Archive.zip » pour plusieurs.
  static String outputPath(List<String> sources, ArchiveFormat format, {required String multiName}) {
    final parent = File(sources.first).parent.path;
    String base;
    if (sources.length == 1) {
      final n = NameHelpers.nameOf(sources.first);
      base = Directory(sources.first).existsSync() ? n : NameHelpers.stripArchiveExtension(n);
    } else {
      base = multiName;
    }
    return NameSimplifier.unique(base, parent, ext: format.ext);
  }

  static Future<void> create(
    List<String> sources,
    String output, {
    required ArchiveFormat format,
    String? password,
    int level = 5,
    CancelFlag? cancel,
    void Function(double)? progress,
  }) async {
    if (sources.isEmpty) throw ArchiveError(ArchiveErrorKind.failed, L('erreur inconnue'));
    if (SevenZip.available) {
      await SevenZip.create(sources, output, format: format, password: password, level: level, cancel: cancel, progress: progress);
      return;
    }
    if (password != null && password.isNotEmpty) throw ArchiveError(ArchiveErrorKind.failed, L('7zz introuvable'));
    await DartEngine.create(sources, output, format: format, level: level, cancel: cancel, progress: progress);
  }
}
