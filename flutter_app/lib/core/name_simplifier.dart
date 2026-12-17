import 'dart:io';

/// Nom du dossier d'extraction : nom de l'archive sans extension, allégé si besoin.
class NameSimplifier {
  static const List<String> multiExt = ['tar.gz', 'tar.bz2', 'tar.xz', 'tar.zst', 'tar.lz', 'tar.z'];

  static const Set<String> archiveExt = {
    'zip', 'rar', '7z', 'tar', 'gz', 'tgz', 'bz2', 'tbz', 'tbz2', 'xz', 'txz', 'zst', 'lz', 'lzma', 'z', 'cab',
    'iso', 'cpio', 'jar', 'war', 'xar', 'pkg', 'lha', 'lzh', 'arj', 'zipx', 'cbz', 'cbr', 'cb7', 'img', 'dmg',
  };

  static final RegExp _volume = RegExp(r'\.(?:\d{3}|[rz]\d{2})$', caseSensitive: false);
  static final RegExp _partRar = RegExp(r'\.part0*\d+\.(?:rar)$', caseSensitive: false);
  static final RegExp _tags = RegExp(r'\s*[\[\(][^\]\)]*[\]\)]');
  static final RegExp _trailingIds = RegExp(r'(?:[-_ ]\d+){3,}$');
  static final RegExp _slashes = RegExp(r'[/:]');
  static final RegExp _spaces = RegExp(r'\s+');

  /// Nom sans extension d'archive (gère .tar.gz, .part1.rar, .zip.001, .r00).
  static String baseName(String fileName) {
    var name = fileName;
    final lower = name.toLowerCase();
    for (final e in multiExt) {
      if (lower.endsWith('.$e')) return name.substring(0, name.length - e.length - 1);
    }
    // .001 / .r00 / .z01 : numéro de volume
    final volume = _volume.firstMatch(name);
    if (volume != null) {
      name = name.substring(0, volume.start);
      final dot = name.lastIndexOf('.');
      if (dot >= 0) {
        final ext = name.substring(dot + 1);
        if (archiveExt.contains(ext.toLowerCase())) name = name.substring(0, dot);
      }
      return name;
    }
    // .part01.rar
    final part = _partRar.firstMatch(name);
    if (part != null) return name.substring(0, part.start);
    final ext = pathExtension(name);
    if (ext.isNotEmpty && archiveExt.contains(ext.toLowerCase())) {
      return name.substring(0, name.length - ext.length - 1);
    }
    return name;
  }

  /// Extension d'un nom de fichier (sans le point), '' s'il n'y en a pas.
  static String pathExtension(String name) {
    final slash = name.lastIndexOf('/');
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || (slash >= 0 && dot < slash)) return '';
    return name.substring(dot + 1);
  }

  /// Simplifie un nom : retire les étiquettes [..] (..), les identifiants numériques de fin
  /// (Nexus : -1234-1-0-1700000000), remplace _ et . par des espaces, tronque proprement.
  static String simplify(String base, {int maxLength = 40}) {
    var s = base;
    // étiquettes entre crochets ou parenthèses
    final stripped = s.replaceAll(_tags, '');
    if (stripped.trim().isNotEmpty) s = stripped;
    // identifiants numériques de fin
    final ids = _trailingIds.firstMatch(s);
    if (ids != null) {
      final tail = ids.group(0)!;
      final groups = tail.split(RegExp(r'[-_ ]')).where((g) => g.isNotEmpty).toList();
      if (groups.isNotEmpty && (groups.last.length >= 9 || groups.length >= 5)) {
        final head = s.substring(0, ids.start);
        if (head.isNotEmpty) s = head;
      }
    }
    s = s.replaceAll('_', ' ');
    // points entre mots → espaces ; points de version (entre chiffres) conservés
    final chars = s.runes.toList();
    final out = StringBuffer();
    for (var i = 0; i < chars.length; i++) {
      final c = chars[i];
      if (c == 0x2E /* . */) {
        final prevIsDigit = i > 0 && _isDigit(chars[i - 1]);
        final nextIsDigit = i + 1 < chars.length && _isDigit(chars[i + 1]);
        out.write(prevIsDigit && nextIsDigit ? '.' : ' ');
      } else {
        out.writeCharCode(c);
      }
    }
    s = out.toString().replaceAll(_slashes, '-').replaceAll(_spaces, ' ').trim();
    s = _trimChars(s, ' -_.');
    if (s.runes.length > maxLength) {
      final cut = String.fromCharCodes(s.runes.take(maxLength));
      final sp = cut.lastIndexOf(' ');
      if (sp > 0 && sp > maxLength ~/ 2) {
        s = cut.substring(0, sp);
      } else {
        s = cut;
      }
      s = _trimChars(s, ' -_.');
    }
    return s.isEmpty ? base : s;
  }

  /// Nom de dossier pour une archive.
  static String folderName(String archiveFile, {required bool simplifyName, required int maxLength}) {
    final base = baseName(archiveFile);
    return simplifyName ? simplify(base, maxLength: maxLength) : base;
  }

  /// Premier nom libre dans [dir] : « nom », « nom 2 », « nom 3 »…
  static String unique(String name, String dir, {String ext = ''}) {
    final suffix = ext.isEmpty ? '' : '.$ext';
    var candidate = '$dir/$name$suffix';
    var n = 2;
    while (File(candidate).existsSync() || Directory(candidate).existsSync() || Link(candidate).existsSync()) {
      candidate = '$dir/$name $n$suffix';
      n += 1;
    }
    return candidate;
  }

  static bool _isDigit(int code) => code >= 0x30 && code <= 0x39;

  static String _trimChars(String s, String chars) {
    var start = 0;
    var end = s.length;
    while (start < end && chars.contains(s[start])) {
      start++;
    }
    while (end > start && chars.contains(s[end - 1])) {
      end--;
    }
    return s.substring(start, end);
  }
}
