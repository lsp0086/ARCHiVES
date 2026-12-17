import 'dart:io';

import 'package:flutter/services.dart';

/// État d'association d'une extension : quel programme l'ouvre par défaut.
class DefaultHandler {
  const DefaultHandler({required this.ext, required this.app, required this.isSelf});

  final String ext;

  /// Nom du programme associé (« Archive Utility », « ARCHiVES »…).
  final String app;

  /// Vrai si l'association pointe déjà sur cette application.
  final bool isSelf;
}

/// Réglages système touchés par l'application (macOS uniquement) : application
/// par défaut des archives. Sur Windows / Linux, la même chose se règle par les
/// scripts d'installation (voir README) : [supported] est alors faux.
class SystemIntegration {
  SystemIntegration._();

  static const MethodChannel _channel = MethodChannel('fr.stephan.archives/system');

  /// Mêmes extensions que CFBundleDocumentTypes côté natif.
  static const List<String> extensions = [
    'zip', 'rar', '7z', 'tar', 'gz', 'tgz', 'bz2', 'tbz2',
    'xz', 'txz', 'zst', 'lz', 'lzma', 'cab', 'cpio', 'xar',
  ];

  static bool get supported => Platform.isMacOS;

  /// Associations actuelles, ou null si la plateforme ne les expose pas.
  static Future<List<DefaultHandler>?> handlers() async {
    if (!supported) return null;
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('handlers');
      if (raw == null) return null;
      return raw
          .whereType<Map<Object?, Object?>>()
          .map((m) => DefaultHandler(
                ext: (m['ext'] as String?) ?? '',
                app: (m['app'] as String?) ?? '',
                isSelf: (m['self'] as bool?) ?? false,
              ))
          .where((h) => h.ext.isNotEmpty)
          .toList();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Déclare ARCHiVES comme programme par défaut. Renvoie le nombre de formats
  /// effectivement modifiés, ou null si l'opération n'est pas disponible.
  static Future<int?> setDefault() async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<int>('setDefault');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
