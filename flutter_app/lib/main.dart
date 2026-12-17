import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'core/i18n.dart';
import 'core/name_simplifier.dart';
import 'core/prefs.dart';
import 'services/job_center.dart';
import 'services/native_open.dart';
import 'ui/dialogs.dart';
import 'ui/settings.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

const String kAppVersion = '1.0.0';
const String kAppBuild = '1';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await Prefs.load();
  I18n.instance.setup(prefs.appLang);
  // Écoute les fichiers ouverts depuis le Finder (double-clic, « Ouvrir avec »,
  // Services du clic droit) avant d'afficher l'interface, sinon un Service qui
  // lance l'application perdrait sa demande.
  await NativeOpen.instance.init();
  final files = args
      .where((a) => !a.startsWith('-') && FileSystemEntity.typeSync(a) != FileSystemEntityType.notFound)
      .toList();
  var action = OpenAction.auto;
  if (args.contains('--extract') || args.contains('-x')) action = OpenAction.extract;
  if (args.contains('--create') || args.contains('-c')) action = OpenAction.create;
  if (args.contains('--create-protected')) action = OpenAction.createProtected;
  runApp(ArchivesApp(prefs: prefs, launchFiles: files, launchAction: action));
}

class ArchivesApp extends StatelessWidget {
  const ArchivesApp({super.key, required this.prefs, required this.launchFiles, this.launchAction = OpenAction.auto});

  final Prefs prefs;
  final List<String> launchFiles;
  final OpenAction launchAction;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: I18n.instance,
      builder: (context, _) => MaterialApp(
        title: 'ARCHiVES',
        debugShowCheckedModeBanner: false,
        theme: Socle.theme(Socle.dark),
        darkTheme: Socle.theme(Socle.dark),
        themeMode: ThemeMode.dark,
        home: HomePage(prefs: prefs, launchFiles: launchFiles, launchAction: launchAction),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.prefs, required this.launchFiles, this.launchAction = OpenAction.auto});

  final Prefs prefs;
  final List<String> launchFiles;
  final OpenAction launchAction;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final JobCenter jobs = JobCenter(widget.prefs);
  StreamSubscription<OpenRequest>? _openSub;
  bool _dragging = false;

  /// Lancement déclenché de l'extérieur (Finder, Service, clic droit) :
  /// une fois la file vide, l'application se referme d'elle-même.
  bool _externalLaunch = false;
  Timer? _quitTimer;

  @override
  void initState() {
    super.initState();
    jobs.askExtractPassword = (name, retry) => mounted ? askExtractPassword(context, name, retry) : Future.value(null);
    jobs.askCreate = (format) => mounted ? askCreateProtected(context, format) : Future.value(null);
    jobs.onFailures = (failures) async {
      if (mounted) await showFailures(context, failures);
    };
    // Finder : double-clic, « Ouvrir avec », Services du clic droit.
    _openSub = NativeOpen.instance.requests.listen(_handleOpen);
    _externalLaunch = widget.launchFiles.isNotEmpty;
    jobs.onIdle = _scheduleAutoQuit;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.launchFiles.isNotEmpty) {
        _handleOpen(OpenRequest(widget.launchFiles, widget.launchAction));
      }
    });
  }

  @override
  void dispose() {
    _quitTimer?.cancel();
    _openSub?.cancel();
    jobs.dispose();
    super.dispose();
  }

  /// Une demande venue du système : le service impose l'action, sinon on tranche
  /// comme pour un dépôt (tout est archive → extraction, sinon compression).
  Future<void> _handleOpen(OpenRequest request) async {
    if (request.action != OpenAction.show) _externalLaunch = true;
    final files = request.paths.where((p) => FileSystemEntity.typeSync(p) != FileSystemEntityType.notFound).toList();
    if (files.isEmpty) {
      _scheduleAutoQuit();
      return;
    }
    switch (request.action) {
      case OpenAction.auto:
      case OpenAction.show:
        _handleDrop(files);
      case OpenAction.extract:
        jobs.add(files.map(Job.extract).toList());
      case OpenAction.create:
        jobs.add([Job.create(files, widget.prefs.defaultFormat, null)]);
      case OpenAction.createProtected:
        await _createProtectedFrom(files);
    }
  }

  /// Travaux terminés : si l'application a été lancée pour ce travail
  /// (clic droit / Service / « Ouvrir avec »), on la referme. Un lancement
  /// normal, ou un travail encore en file, la laisse ouverte.
  void _scheduleAutoQuit() {
    if (!_externalLaunch) return;
    _quitTimer?.cancel();
    _quitTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted || jobs.isBusy) return;
      NativeOpen.instance.quit();
    });
  }

  /// Service « Créer une ARCHiVE protégée… » : format puis mot de passe.
  Future<void> _createProtectedFrom(List<String> sources) async {
    if (!mounted) return;
    final answer = await askCreateProtected(context, widget.prefs.defaultFormat);
    if (answer == null) return;
    jobs.add([Job.create(sources, answer.$1, answer.$2)]);
  }

  // MARK: Travaux

  static final RegExp _volume = RegExp(r'\.(?:\d{3}|[rz]\d{2})$', caseSensitive: false);

  bool _isArchive(String path) {
    final lower = path.toLowerCase();
    if (NameSimplifier.multiExt.any((e) => lower.endsWith('.$e'))) return true;
    if (_volume.hasMatch(lower)) return true;
    if (RegExp(r'\.part0*\d+\.rar$').hasMatch(lower)) return true;
    return NameSimplifier.archiveExt.contains(NameSimplifier.pathExtension(lower));
  }

  void _handleDrop(List<String> paths) {
    final files = paths.where((p) => FileSystemEntity.typeSync(p) != FileSystemEntityType.notFound).toList();
    if (files.isEmpty) return;
    if (files.every(_isArchive)) {
      jobs.add(files.map(Job.extract).toList());
    } else {
      jobs.add([Job.create(files, widget.prefs.defaultFormat, null)]);
    }
  }

  Future<void> _pickArchives() async {
    final group = XTypeGroup(label: 'Archives', extensions: NameSimplifier.archiveExt.toList()..sort());
    final picked = await openFiles(acceptedTypeGroups: [group]);
    if (picked.isEmpty) return;
    jobs.add(picked.map((f) => Job.extract(f.path)).toList());
  }

  /// Sources à compresser : fichiers ou dossier.
  Future<List<String>?> _pickSources() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) {
        final c = Socle.colors(context);
        return AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Socle.radiusLg)),
          title: Text(L('Archive'), style: Socle.heading.copyWith(color: c.textStrong)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SocleButton(label: L('Fichiers…'), expand: true, onPressed: () => Navigator.of(context).pop('files')),
              const SizedBox(height: Socle.space2),
              SocleButton(label: L('Dossier…'), expand: true, onPressed: () => Navigator.of(context).pop('dir')),
            ],
          ),
          actions: [SocleButton(label: L('Annuler'), onPressed: () => Navigator.of(context).pop())],
        );
      },
    );
    if (choice == 'files') {
      final picked = await openFiles();
      return picked.isEmpty ? null : picked.map((f) => f.path).toList();
    }
    if (choice == 'dir') {
      final dir = await getDirectoryPath();
      return dir == null ? null : [dir];
    }
    return null;
  }

  Future<void> _create({required bool protected}) async {
    final sources = await _pickSources();
    if (sources == null || !mounted) return;
    if (!protected) {
      jobs.add([Job.create(sources, widget.prefs.defaultFormat, null)]);
      return;
    }
    final answer = await askCreateProtected(context, widget.prefs.defaultFormat);
    if (answer == null) return;
    jobs.add([Job.create(sources, answer.$1, answer.$2)]);
  }

  // MARK: Interface

  @override
  Widget build(BuildContext context) {
    final c = Socle.colors(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: DropTarget(
        onDragEntered: (_) => setState(() => _dragging = true),
        onDragExited: (_) => setState(() => _dragging = false),
        onDragDone: (detail) {
          setState(() => _dragging = false);
          _handleDrop(detail.files.map((f) => f.path).toList());
        },
        child: SafeArea(
          child: Column(
            children: [
              _header(c),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(Socle.space6, 0, Socle.space6, Socle.space6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _actions(c),
                      const SizedBox(height: Socle.space4),
                      SettingsPanel(prefs: widget.prefs),
                    ],
                  ),
                ),
              ),
              _progressPanel(c),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(SocleColors c) {
    return Padding(
      padding: const EdgeInsets.all(Socle.space6),
      child: Row(
        children: [
          brandedText('ARCHiVES', Socle.display.copyWith(color: c.textStrong), c),
          const Spacer(),
          SocleButton(
            label: L('À propos de ARCHiVES'),
            variant: SocleButtonVariant.tertiary,
            onPressed: () => showAbout(context, version: kAppVersion, build: kAppBuild),
          ),
        ],
      ),
    );
  }

  Widget _actions(SocleColors c) {
    return Container(
      padding: const EdgeInsets.all(Socle.space4),
      decoration: BoxDecoration(
        color: _dragging ? c.surfaceHover : c.bgSunken,
        borderRadius: BorderRadius.circular(Socle.radiusLg),
        border: Border.all(color: _dragging ? c.accent : c.borderStrong, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            L('Glissez des archives ou des fichiers ici'),
            style: Socle.body.copyWith(color: c.textMuted),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Socle.space3),
          Wrap(
            spacing: Socle.space2,
            runSpacing: Socle.space2,
            alignment: WrapAlignment.center,
            children: [
              SocleButton(label: L('Extraire…'), variant: SocleButtonVariant.primary, onPressed: _pickArchives),
              SocleButton(label: L('Créer une ARCHiVE…'), onPressed: () => _create(protected: false)),
              SocleButton(label: L('Créer une ARCHiVE protégée…'), onPressed: () => _create(protected: true)),
            ],
          ),
        ],
      ),
    );
  }

  /// Petit panneau de progression, seulement si le travail est long.
  Widget _progressPanel(SocleColors c) {
    return ListenableBuilder(
      listenable: Listenable.merge([jobs, jobs.model]),
      builder: (context, _) {
        if (!jobs.panelVisible) return const SizedBox.shrink();
        final model = jobs.model;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(Socle.space4),
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            border: Border(top: BorderSide(color: c.border)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(model.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Socle.title.copyWith(color: c.textStrong)),
                  ),
                  if (model.step.isNotEmpty) Text(model.step, style: Socle.meta.copyWith(color: c.textMuted)),
                ],
              ),
              const SizedBox(height: Socle.space2),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: model.fraction,
                  minHeight: 4,
                  backgroundColor: c.control,
                  valueColor: AlwaysStoppedAnimation<Color>(c.accent),
                ),
              ),
              const SizedBox(height: Socle.space2),
              Row(
                children: [
                  Text('${(model.fraction * 100).round()} %', style: Socle.monoSm.copyWith(color: c.accentText)),
                  const Spacer(),
                  SocleButton(label: L('ANNULER'), height: 24, onPressed: jobs.cancel),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
