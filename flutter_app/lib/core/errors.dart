import 'i18n.dart';

/// Drapeau d'annulation partagé entre l'interface et le travail.
class CancelFlag {
  bool _value = false;
  bool get isSet => _value;
  void set() => _value = true;
}

enum ArchiveErrorKind { needsPassword, wrongPassword, cancelled, failed }

/// Erreur du moteur d'archives. [description] est déjà traduite.
class ArchiveError implements Exception {
  ArchiveError(this.kind, [this.detail = '']);

  ArchiveError.needsPassword() : this(ArchiveErrorKind.needsPassword);
  ArchiveError.wrongPassword() : this(ArchiveErrorKind.wrongPassword);
  ArchiveError.cancelled() : this(ArchiveErrorKind.cancelled);

  final ArchiveErrorKind kind;
  final String detail;

  String get description {
    switch (kind) {
      case ArchiveErrorKind.needsPassword:
        return L('mot de passe requis');
      case ArchiveErrorKind.wrongPassword:
        return L('mot de passe incorrect');
      case ArchiveErrorKind.cancelled:
        return L('annulé');
      case ArchiveErrorKind.failed:
        return detail.isEmpty ? L('erreur inconnue') : detail;
    }
  }

  @override
  String toString() => description;
}

/// Progression 0…1, déjà filtrée (pas de valeurs en arrière ni au-delà de 1).
class ProgressSink {
  ProgressSink(this._onProgress);

  final void Function(double) _onProgress;
  double _last = -1;

  void call(double value) {
    final v = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    final pct = (v * 100).roundToDouble();
    if (pct == _last) return;
    _last = pct;
    _onProgress(pct / 100);
  }
}
