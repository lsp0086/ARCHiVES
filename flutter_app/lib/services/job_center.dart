import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/compressor.dart';
import '../core/dart_engine.dart';
import '../core/errors.dart';
import '../core/extractor.dart';
import '../core/i18n.dart';
import '../core/prefs.dart';
import '../core/volumes.dart';
import 'platform_ops.dart';

enum JobKind { extract, create }

class Job {
  Job.extract(String path)
      : kind = JobKind.extract,
        paths = [path],
        format = null,
        password = null;

  Job.create(List<String> sources, this.format, this.password)
      : kind = JobKind.create,
        paths = sources;

  final JobKind kind;
  final List<String> paths;

  /// Création seulement.
  final ArchiveFormat? format;
  final String? password;

  String get first => paths.first;
}

/// État de la fenêtre de progression.
class ProgressModel extends ChangeNotifier {
  String title = '';
  String step = '';
  double _fraction = 0;
  CancelFlag cancel = CancelFlag();
  late ProgressSink _sink = ProgressSink(setFraction);

  double get fraction => _fraction;

  void setFraction(double v) {
    _fraction = v;
    notifyListeners();
  }

  ProgressSink get sink => _sink;

  void reset() {
    _sink = ProgressSink(setFraction);
    _fraction = 0;
    notifyListeners();
  }
}

/// File de travaux : un seul à la fois (peu de CPU et de mémoire).
class JobCenter extends ChangeNotifier {
  JobCenter(this.prefs);

  final Prefs prefs;
  final ProgressModel model = ProgressModel();

  final List<Job> _queue = [];
  final List<(String, String)> _failures = [];
  final List<String> _revealed = [];
  int _total = 0;
  int _done = 0;
  bool _running = false;
  bool _panelVisible = false;
  Timer? _panelTimer;

  /// Mot de passe d'une archive à extraire ; null = annulé.
  Future<String?> Function(String name, bool retry)? askExtractPassword;

  /// Format + mot de passe d'une archive à créer ; null = annulé.
  Future<(ArchiveFormat, String)?> Function(ArchiveFormat defaultFormat)? askCreate;

  /// Échecs du lot de travaux (titre, détail).
  Future<void> Function(List<(String, String)> failures)? onFailures;

  /// Fin de tous les travaux.
  VoidCallback? onIdle;

  bool get isBusy => _running || _queue.isNotEmpty;
  bool get panelVisible => _panelVisible;

  void cancel() => model.cancel.set();

  void add(List<Job> jobs) {
    final seen = <String>{};
    final unique = <Job>[];
    for (final j in jobs) {
      if (j.kind == JobKind.extract) {
        // plusieurs volumes d'une même archive : un seul travail, sur le premier volume
        final f = Volumes.first(j.first);
        if (!seen.add(f)) continue;
        unique.add(Job.extract(f));
      } else {
        unique.add(j);
      }
    }
    if (unique.isEmpty) return;
    _queue.addAll(unique);
    _total += unique.length;
    if (!_running) unawaited(_next());
  }

  Future<void> _next() async {
    if (_queue.isEmpty) {
      await _finish();
      return;
    }
    _running = true;
    final job = _queue.removeAt(0);
    _done += 1;
    final cancel = CancelFlag();
    model.cancel = cancel;
    model.reset();

    final String name;
    switch (job.kind) {
      case JobKind.extract:
        name = NameHelpers.nameOf(job.first);
        model.title = L('Extraction de {name}', {'name': name});
      case JobKind.create:
        final out = Compressor.outputPath(job.paths, job.format!, multiName: L('Archive'));
        name = NameHelpers.nameOf(out);
        model.title = L('Compression de {name}', {'name': name});
    }
    model.step = _total > 1 ? L('{i} sur {n}', {'i': _done, 'n': _total}) : '';
    notifyListeners();

    // fenêtre de progression seulement si le travail est long
    _panelTimer?.cancel();
    _panelTimer = Timer(const Duration(milliseconds: 800), () {
      if (_running) {
        _panelVisible = true;
        notifyListeners();
      }
    });

    void progress(double v) => model.sink(v);
    String? created;
    (String, String)? failure;
    try {
      switch (job.kind) {
        case JobKind.extract:
          created = await _runExtract(job.first, cancel, progress);
        case JobKind.create:
          final out = Compressor.outputPath(job.paths, job.format!, multiName: L('Archive'));
          await Compressor.create(
            job.paths,
            out,
            format: job.format!,
            password: job.password,
            level: prefs.compressionLevel,
            cancel: cancel,
            progress: progress,
          );
          created = out;
      }
    } on ArchiveError catch (e) {
      if (e.kind != ArchiveErrorKind.cancelled) failure = _failure(job, name, e.description);
    } catch (e) {
      failure = _failure(job, name, '$e');
    }

    if (failure != null) _failures.add(failure);
    if (created != null && job.kind == JobKind.extract) {
      if (prefs.trashAfter) await PlatformOps.trash(Volumes.all(job.first));
      if (prefs.revealAfter) _revealed.add(created);
    }
    _running = false;
    notifyListeners();
    unawaited(_next());
  }

  (String, String) _failure(Job job, String name, String message) {
    final title = job.kind == JobKind.extract
        ? L('Impossible d\'extraire « {name} »', {'name': name})
        : L('Impossible de créer l\'archive');
    final detail = '$message\n${L('Vérifiez que l\'archive n\'est pas corrompue et que le dossier est modifiable.')}';
    return (title, detail);
  }

  /// Boucle mot de passe : demande tant que l'archive refuse, jusqu'à annulation.
  Future<String> _runExtract(String archive, CancelFlag cancel, void Function(double) progress) async {
    String? password;
    var retry = false;
    while (true) {
      try {
        return await Extractor.extract(
          archive,
          parent: File(archive).parent.path,
          prefs: prefs,
          password: password,
          cancel: cancel,
          progress: progress,
        );
      } on ArchiveError catch (e) {
        if (e.kind != ArchiveErrorKind.needsPassword && e.kind != ArchiveErrorKind.wrongPassword) rethrow;
        retry = e.kind == ArchiveErrorKind.wrongPassword;
        final answer = await askExtractPassword?.call(NameHelpers.nameOf(archive), retry);
        if (answer == null) throw ArchiveError.cancelled();
        password = answer;
      }
    }
  }

  Future<void> _finish() async {
    _panelTimer?.cancel();
    _panelVisible = false;
    _total = 0;
    _done = 0;
    if (_revealed.isNotEmpty) {
      final paths = List<String>.of(_revealed);
      _revealed.clear();
      await PlatformOps.reveal(paths);
    }
    if (_failures.isNotEmpty) {
      final f = List<(String, String)>.of(_failures);
      _failures.clear();
      await onFailures?.call(f);
    }
    notifyListeners();
    onIdle?.call();
  }
}
