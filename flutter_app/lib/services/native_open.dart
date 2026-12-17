import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Ce que l'extérieur demande de faire des fichiers reçus.
enum OpenAction {
  /// L'interface tranche : tout est une archive → extraction, sinon compression.
  auto,

  /// « Ouvrir dans ARCHiVES » : même choix qu'auto, mais l'utilisateur veut
  /// travailler dans l'application — on ne la referme pas après le travail.
  show,

  /// Service « Extraire ARCHiVE » ou dépôt d'archives.
  extract,

  /// Service « Créer une ARCHiVE ».
  create,

  /// Service « Créer une ARCHiVE protégée… » (mot de passe demandé ensuite).
  createProtected;

  static OpenAction parse(Object? value) {
    switch (value) {
      case 'show':
        return OpenAction.show;
      case 'extract':
        return OpenAction.extract;
      case 'create':
        return OpenAction.create;
      case 'createProtected':
        return OpenAction.createProtected;
      default:
        return OpenAction.auto;
    }
  }
}

/// Une demande d'ouverture venue du système (Finder, ligne de commande, Services).
class OpenRequest {
  const OpenRequest(this.paths, this.action);

  final List<String> paths;
  final OpenAction action;
}

/// Pont vers le code natif (macOS : AppDelegate). Les autres plateformes
/// passent par les arguments de ligne de commande et n'ont pas de canal.
class NativeOpen {
  NativeOpen._();

  static final NativeOpen instance = NativeOpen._();

  static const MethodChannel _channel = MethodChannel('fr.stephan.archives/open');

  /// Les demandes peuvent arriver avant que l'interface n'écoute (un Service du
  /// Finder lance l'application, le natif vide sa file dès l'appel « ready »,
  /// soit pendant `main()`). On les garde ici jusqu'au premier abonné.
  final List<OpenRequest> _pending = <OpenRequest>[];

  /// Doublons déjà vus (action + chemins) → horodatage.
  final Map<String, DateTime> _recent = <String, DateTime>{};

  late final StreamController<OpenRequest> _requests =
      StreamController<OpenRequest>.broadcast(onListen: _flush);

  Stream<OpenRequest> get requests => _requests.stream;

  void _push(OpenRequest request) {
    // Le système peut rejouer le même événement (un appel par URL, relance du
    // bundle) : on ignore un doublon strict très rapproché.
    final key = '${request.action.name}|${request.paths.join('\u0000')}';
    final now = DateTime.now();
    _recent.removeWhere((_, seen) => now.difference(seen) > const Duration(seconds: 3));
    if (_recent.containsKey(key)) return;
    _recent[key] = now;

    if (_requests.hasListener) {
      _requests.add(request);
    } else {
      _pending.add(request);
    }
  }

  void _flush() {
    if (_pending.isEmpty) return;
    final items = List<OpenRequest>.of(_pending);
    _pending.clear();
    for (final item in items) {
      _requests.add(item);
    }
  }

  /// À appeler une fois au démarrage, avant d'afficher l'interface.
  /// Signale au natif que le canal écoute : il vide alors les demandes en attente
  /// (un Service du Finder peut lancer l'application avant Dart).
  Future<void> init() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') {
        final args = (call.arguments as Map?) ?? const <Object?, Object?>{};
        final raw = (args['paths'] as List?) ?? const <Object?>[];
        final paths = raw.whereType<String>().toList();
        if (paths.isNotEmpty) {
          _push(OpenRequest(paths, OpenAction.parse(args['action'])));
        }
      }
      return null;
    });
    try {
      await _channel.invokeMethod<void>('ready');
    } on MissingPluginException {
      // Windows / Linux : pas de canal, les chemins arrivent en argv.
    }
  }

  /// Lancement venu du Finder : une fois le travail fini, on referme
  /// l'application au lieu de laisser une fenêtre traîner derrière soi.
  Future<void> quit() async {
    try {
      await _channel.invokeMethod<void>('quit');
    } catch (_) {
      exit(0);
    }
  }
}
