import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart' hide ArchiveFormat;

import 'errors.dart';
import 'i18n.dart';
import 'prefs.dart';
import 'seven_zip.dart';

/// Moteur de secours en Dart pur (paquet `archive`), sans 7zz : zip, tar, gz, bz2, xz, zst.
/// Pas de RAR, pas de 7z, pas de création chiffrée : ces cas passent par 7zz (voir [SevenZip]).
class DartEngine {
  static const Set<String> _compressed = {'gz', 'bz2', 'xz', 'zst', 'lz', 'lzma', 'z'};

  /// Extensions que le moteur Dart sait extraire.
  static bool supportsExtraction(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.tar.gz') || lower.endsWith('.tar.bz2') || lower.endsWith('.tar.xz') || lower.endsWith('.tar.zst')) {
      return true;
    }
    final ext = NameHelpers.extensionOf(lower);
    return ext == 'zip' || ext == 'tar' || ext == 'tgz' || ext == 'tbz2' || ext == 'txz' || _compressed.contains(ext);
  }

  /// Extrait [archive] dans [dir] (dossier existant).
  static Future<void> extract(
    String archive,
    String dir, {
    String? password,
    CancelFlag? cancel,
    void Function(double)? progress,
  }) async {
    if (!supportsExtraction(archive)) throw ArchiveError(ArchiveErrorKind.failed, L('7zz introuvable'));
    final lower = archive.toLowerCase();
    final ext = NameHelpers.extensionOf(lower);
    Archive decoded;
    InputFileStream? input;
    try {
      if (ext == 'zip') {
        input = InputFileStream(archive);
        decoded = ZipDecoder().decodeStream(input, password: password);
      } else if (ext == 'tar') {
        input = InputFileStream(archive);
        decoded = TarDecoder().decodeStream(input);
      } else {
        // flux compressé : on décompresse en mémoire, puis tar si c'en est un, sinon un fichier unique
        final bytes = await File(archive).readAsBytes();
        final raw = _decompress(ext, bytes);
        if (_looksLikeTar(raw)) {
          decoded = TarDecoder().decodeBytes(raw);
        } else {
          final name = NameHelpers.stripArchiveExtension(NameHelpers.nameOf(archive));
          final out = File('$dir${Platform.pathSeparator}$name');
          await out.parent.create(recursive: true);
          await out.writeAsBytes(raw);
          progress?.call(1);
          return;
        }
      }
    } on ArchivePasswordException {
      throw password == null ? ArchiveError.needsPassword() : ArchiveError.wrongPassword();
    } on ArchiveException catch (e) {
      throw ArchiveError(ArchiveErrorKind.failed, e.message);
    }

    final files = decoded.files.where((f) => !_skip(f.name)).toList();
    final total = files.isEmpty ? 1 : files.length;
    // Les dossiers reçoivent leurs dates à la fin : écrire dedans les modifie.
    final dirs = <(String, ArchiveFile)>[];
    var done = 0;
    for (final f in files) {
      if (cancel?.isSet == true) throw ArchiveError.cancelled();
      final name = _safe(f.name);
      if (name == null) continue;
      final target = '$dir${Platform.pathSeparator}$name';
      try {
        if (f.isDirectory) {
          await Directory(target).create(recursive: true);
          dirs.add((target, f));
        } else if (f.isSymbolicLink) {
          final link = f.symbolicLink;
          if (link != null && link.isNotEmpty && !link.startsWith('/') && _safe(link) != null) {
            await Directory(File(target).parent.path).create(recursive: true);
            await Link(target).create(link, recursive: true);
          }
        } else {
          await Directory(File(target).parent.path).create(recursive: true);
          final out = OutputFileStream(target);
          try {
            f.writeContent(out);
          } finally {
            out.closeSync();
          }
          _applyAttributes(target, f);
        }
      } on ArchivePasswordException {
        throw password == null ? ArchiveError.needsPassword() : ArchiveError.wrongPassword();
      } on ArchiveMacException {
        throw ArchiveError.wrongPassword();
      } on ArchiveException catch (e) {
        throw ArchiveError(ArchiveErrorKind.failed, e.message);
      } on FileSystemException catch (e) {
        throw ArchiveError(ArchiveErrorKind.failed, "${L('Lecture impossible : {name}', {'name': name})} (${e.osError?.errorCode ?? e.message})");
      }
      done += 1;
      progress?.call(done / total);
      // rend la main à l'interface entre deux entrées
      await Future<void>.delayed(Duration.zero);
    }
    await input?.close();
    for (final (path, entry) in dirs.reversed) {
      _applyAttributes(path, entry);
    }
    progress?.call(1);
  }

  /// Applique les permissions (bit exécutable) et la date de modification
  /// enregistrées dans l'archive — équivalent de ce que fait libarchive côté Swift.
  static void _applyAttributes(String path, ArchiveFile entry) {
    if (entry.lastModTime > 0) {
      final when = DateTime.fromMillisecondsSinceEpoch(entry.lastModTime * 1000);
      try {
        if (entry.isDirectory) {
          // Dart n'expose pas la date d'un dossier : on passe par touch.
          if (!Platform.isWindows) {
            final t = when;
            String two(int v) => v.toString().padLeft(2, '0');
            final stamp = '${t.year}${two(t.month)}${two(t.day)}${two(t.hour)}${two(t.minute)}.${two(t.second)}';
            Process.runSync('touch', ['-m', '-t', stamp, path]);
          }
        } else {
          File(path).setLastModifiedSync(when);
        }
      } catch (_) {}
    }
    final mode = entry.mode & 0x1FF;
    if (mode == 0) return;
    try {
      final stat = entry.isDirectory ? Directory(path).statSync() : File(path).statSync();
      final current = stat.mode & 0x1FF;
      if (entry.isDirectory) {
        // Un dossier : on restaure le mode complet (755, 700…), une fois son
        // contenu écrit, sinon la copie le remodifierait.
        if (current != mode) Process.runSync('chmod', [mode.toRadixString(8), path]);
      } else if ((mode & 0x40) != 0 && (current & 0x40) == 0) {
        // Un fichier : seul le bit exécutable compte vraiment (scripts, binaires).
        // Le reste garde le masque par défaut de l'utilisateur.
        Process.runSync('chmod', ['u+x', path]);
      }
    } catch (_) {}
  }

  /// Crée une archive zip (sans mot de passe) à partir de [sources].
  static Future<void> create(
    List<String> sources,
    String output, {
    required ArchiveFormat format,
    required int level,
    CancelFlag? cancel,
    void Function(double)? progress,
  }) async {
    if (format != ArchiveFormat.zip) throw ArchiveError(ArchiveErrorKind.failed, L('7zz introuvable'));
    if (sources.isEmpty) throw ArchiveError(ArchiveErrorKind.failed, L('erreur inconnue'));
    final archive = Archive();
    for (final s in sources) {
      final base = NameHelpers.nameOf(s);
      if (Directory(s).existsSync()) {
        final rootStat = FileStat.statSync(s);
        archive.add(ArchiveFile.directory('$base/')
          ..mode = rootStat.mode & 0xfff
          ..lastModTime = rootStat.modified.millisecondsSinceEpoch ~/ 1000);
        await _addDirectory(archive, s, base, cancel);
      } else {
        final stat = FileStat.statSync(s);
        archive.add(ArchiveFile.stream(base, InputFileStream(s))
          ..mode = stat.mode & 0xfff
          ..lastModTime = stat.modified.millisecondsSinceEpoch ~/ 1000);
      }
      if (cancel?.isSet == true) throw ArchiveError.cancelled();
    }
    if (archive.isEmpty) throw ArchiveError(ArchiveErrorKind.failed, L('erreur inconnue'));

    var ok = false;
    try {
      final out = OutputFileStream(output);
      var written = 0;
      ZipEncoder().encodeStream(
        archive,
        out,
        level: _deflateLevel(level),
        autoClose: false,
        callback: (entry) {
          written += 1;
          progress?.call(written / archive.length);
        },
      );
      out.closeSync();
      ok = true;
    } on ArchiveException catch (e) {
      throw ArchiveError(ArchiveErrorKind.failed, e.message);
    } finally {
      if (!ok) {
        try {
          File(output).deleteSync();
        } catch (_) {}
      }
    }
    progress?.call(1);
  }

  static Future<void> _addDirectory(Archive archive, String dir, String prefix, CancelFlag? cancel) async {
    final entries = Directory(dir).listSync(followLinks: false)..sort((a, b) => a.path.compareTo(b.path));
    for (final e in entries) {
      if (cancel?.isSet == true) throw ArchiveError.cancelled();
      final name = NameHelpers.nameOf(e.path);
      if (name == '.DS_Store') continue;
      final rel = '$prefix/$name';
      if (e is Directory) {
        final stat = e.statSync();
        archive.add(ArchiveFile.directory('$rel/')
          ..mode = stat.mode & 0xfff
          ..lastModTime = stat.modified.millisecondsSinceEpoch ~/ 1000);
        await _addDirectory(archive, e.path, rel, cancel);
      } else if (e is Link) {
        final target = await e.target();
        archive.add(ArchiveFile.symlink(rel, target)
          ..lastModTime = e.statSync().modified.millisecondsSinceEpoch ~/ 1000);
      } else if (e is File) {
        final stat = e.statSync();
        archive.add(ArchiveFile.stream(rel, InputFileStream(e.path))
          ..mode = stat.mode & 0xfff
          ..lastModTime = stat.modified.millisecondsSinceEpoch ~/ 1000);
      }
    }
  }

  static int _deflateLevel(int level) {
    if (level <= 0) return DeflateLevel.none;
    if (level <= 3) return DeflateLevel.bestSpeed;
    if (level >= 8) return DeflateLevel.bestCompression;
    return DeflateLevel.defaultCompression;
  }

  static Uint8List _decompress(String ext, Uint8List bytes) {
    switch (ext) {
      case 'gz':
      case 'tgz':
        return GZipDecoder().decodeBytes(bytes);
      case 'bz2':
      case 'tbz2':
        return BZip2Decoder().decodeBytes(bytes);
      case 'xz':
      case 'txz':
        return XZDecoder().decodeBytes(bytes);
      case 'zst':
        return ZstdDecoder().decodeBytes(bytes);
      default:
        throw ArchiveError(ArchiveErrorKind.failed, L('7zz introuvable'));
    }
  }

  static bool _looksLikeTar(Uint8List bytes) {
    if (bytes.length < 262) return false;
    final magic = String.fromCharCodes(bytes.sublist(257, 262));
    return magic == 'ustar';
  }

  static bool _skip(String name) {
    final last = NameHelpers.nameOf(name);
    return name.startsWith('__MACOSX') || last == '.DS_Store' || last.startsWith('._');
  }

  /// Chemin sûr (pas de « .. », pas de chemin absolu) ; null si l'entrée doit être ignorée.
  static String? _safe(String name) {
    final parts = name.split('/').where((p) => p.isNotEmpty && p != '.').toList();
    if (parts.isEmpty || parts.contains('..')) return null;
    return parts.join(Platform.pathSeparator);
  }
}

/// Petites aides sur les chemins (sans dépendance externe).
class NameHelpers {
  static String nameOf(String path) {
    final i = path.lastIndexOf(Platform.pathSeparator);
    return i < 0 ? path : path.substring(i + 1);
  }

  static String extensionOf(String path) {
    final name = nameOf(path);
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '' : name.substring(dot + 1);
  }

  static String stripArchiveExtension(String fileName) {
    final lower = fileName.toLowerCase();
    for (final e in const ['tar.gz', 'tar.bz2', 'tar.xz', 'tar.zst']) {
      if (lower.endsWith('.$e')) return fileName.substring(0, fileName.length - e.length - 1);
    }
    final ext = extensionOf(fileName);
    return ext.isEmpty ? fileName : fileName.substring(0, fileName.length - ext.length - 1);
  }
}
