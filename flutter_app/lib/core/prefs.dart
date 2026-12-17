import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ArchiveFormat {
  zip('zip'),
  sevenZip('7z');

  const ArchiveFormat(this.ext);
  final String ext;

  static ArchiveFormat fromExt(String ext) => ArchiveFormat.values.firstWhere(
        (f) => f.ext == ext,
        orElse: () => ArchiveFormat.zip,
      );
}

/// Réglages, lus à chaque travail et modifiables depuis l'interface.
class Prefs extends ChangeNotifier {
  bool trashAfter = false;
  bool simplifyName = true;
  int maxNameLength = 40;
  bool flattenSingleRoot = true;
  bool revealAfter = false;
  ArchiveFormat defaultFormat = ArchiveFormat.zip;

  /// 0 = aucune, 1 = rapide, 5 = normal, 9 = maximale
  int compressionLevel = 5;

  /// « auto » (langue du système) ou un code de `kLangs`.
  String appLang = 'auto';

  Prefs();

  Prefs copy() => Prefs()
    ..trashAfter = trashAfter
    ..simplifyName = simplifyName
    ..maxNameLength = maxNameLength
    ..flattenSingleRoot = flattenSingleRoot
    ..revealAfter = revealAfter
    ..defaultFormat = defaultFormat
    ..compressionLevel = compressionLevel
    ..appLang = appLang;

  static Future<Prefs> load() async {
    final p = Prefs();
    final d = await SharedPreferences.getInstance();
    p.trashAfter = d.getBool('trashAfter') ?? p.trashAfter;
    p.simplifyName = d.getBool('simplifyName') ?? p.simplifyName;
    p.maxNameLength = (d.getInt('maxNameLength') ?? p.maxNameLength).clamp(10, 120);
    p.flattenSingleRoot = d.getBool('flattenSingleRoot') ?? p.flattenSingleRoot;
    p.revealAfter = d.getBool('revealAfter') ?? p.revealAfter;
    p.defaultFormat = ArchiveFormat.fromExt(d.getString('defaultFormat') ?? p.defaultFormat.ext);
    p.compressionLevel = (d.getInt('compressionLevel') ?? p.compressionLevel).clamp(0, 9);
    p.appLang = d.getString('appLang') ?? p.appLang;
    return p;
  }

  /// Enregistre un réglage, puis notifie l'interface.
  Future<void> set(String key, Object value) async {
    final d = await SharedPreferences.getInstance();
    switch (key) {
      case 'trashAfter':
        trashAfter = value as bool;
      case 'simplifyName':
        simplifyName = value as bool;
      case 'maxNameLength':
        maxNameLength = (value as int).clamp(10, 120);
      case 'flattenSingleRoot':
        flattenSingleRoot = value as bool;
      case 'revealAfter':
        revealAfter = value as bool;
      case 'defaultFormat':
        defaultFormat = value as ArchiveFormat;
      case 'compressionLevel':
        compressionLevel = (value as int).clamp(0, 9);
      case 'appLang':
        appLang = value as String;
      default:
        throw ArgumentError('unknown pref $key');
    }
    if (value is bool) {
      await d.setBool(key, value);
    } else if (value is int) {
      await d.setInt(key, value);
    } else if (value is ArchiveFormat) {
      await d.setString(key, value.ext);
    } else {
      await d.setString(key, value as String);
    }
    notifyListeners();
  }
}
