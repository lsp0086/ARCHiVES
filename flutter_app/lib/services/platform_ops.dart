import 'dart:io';

import 'package:url_launcher/url_launcher.dart';

/// Opérations propres au système : afficher un dossier, mettre à la corbeille, ouvrir une URL.
class PlatformOps {
  /// Affiche les fichiers/dossiers dans le gestionnaire de fichiers du système.
  static Future<void> reveal(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      if (Platform.isMacOS) {
        await Process.run('/usr/bin/open', ['-R', paths.first]);
      } else if (Platform.isWindows) {
        await Process.run('explorer', ['/select,${paths.first}']);
      } else {
        final dir = File(paths.first).parent.path;
        await Process.run('xdg-open', [dir]);
      }
    } catch (_) {
      // le système n'a pas de gestionnaire de fichiers : sans conséquence
    }
  }

  /// Met les chemins à la corbeille ; renvoie false si le système refuse.
  static Future<bool> trash(List<String> paths) async {
    var ok = true;
    for (final p in paths) {
      try {
        if (Platform.isMacOS) {
          final script = 'tell application "Finder" to delete POSIX file "${_appleScriptQuote(p)}"';
          final r = await Process.run('/usr/bin/osascript', ['-e', script]);
          ok = ok && r.exitCode == 0;
        } else if (Platform.isWindows) {
          final script = "(New-Object -ComObject Shell.Application).Namespace(0xA).MoveHere('${_psQuote(p)}')";
          final r = await Process.run('powershell', ['-NoProfile', '-NonInteractive', '-Command', script]);
          ok = ok && r.exitCode == 0;
        } else {
          final r = await Process.run('gio', ['trash', p]);
          ok = ok && r.exitCode == 0;
        }
      } catch (_) {
        ok = false;
      }
    }
    return ok;
  }

  static Future<bool> openUrl(String url) async {
    try {
      return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static String _appleScriptQuote(String s) => s.replaceAll('\\', '\\\\').replaceAll('"', '\\"');

  static String _psQuote(String s) => s.replaceAll("'", "''");
}
