import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/prefs.dart';
import '../core/seven_zip.dart';
import '../services/platform_ops.dart';
import '../services/system_integration.dart';
import 'theme.dart';
import 'widgets.dart';

/// Cartes de réglages (équivalent de SettingsView.swift) : langue, extraction, compression, intégration.
class SettingsPanel extends StatefulWidget {
  const SettingsPanel({super.key, required this.prefs});

  final Prefs prefs;

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  List<DefaultHandler>? _handlers;
  String _message = '';
  bool _busy = false;

  Prefs get prefs => widget.prefs;

  @override
  void initState() {
    super.initState();
    _loadHandlers();
  }

  Future<void> _loadHandlers() async {
    if (!SystemIntegration.supported) return;
    final list = await SystemIntegration.handlers();
    if (!mounted) return;
    setState(() => _handlers = list);
  }

  Future<void> _setDefault() async {
    setState(() {
      _busy = true;
      _message = '';
    });
    final count = await SystemIntegration.setDefault();
    final total = _handlers?.length ?? SystemIntegration.extensions.length;
    await _loadHandlers();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = count == null
          ? L('Le système n\'a pas accepté le changement.')
          : L('ARCHiVES ouvre désormais {n} formats sur {total}.', {'n': '$count', 'total': '$total'});
    });
  }

  void _setLang(String value) {
    I18n.instance.set(value);
    prefs.set('appLang', value);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([prefs, I18n.instance]),
      builder: (context, _) {
        final c = Socle.colors(context);
        final left = Column(
          children: [
            _extractionCard(c),
            const SizedBox(height: Socle.space4),
            _integrationCard(c),
          ],
        );
        final right = Column(
          children: [
            _languageCard(c),
            const SizedBox(height: Socle.space4),
            _compressionCard(c),
          ],
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 860) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: left),
                  const SizedBox(width: Socle.space4),
                  Expanded(child: right),
                ],
              );
            }
            return Column(
              children: [
                _extractionCard(c),
                const SizedBox(height: Socle.space4),
                _languageCard(c),
                const SizedBox(height: Socle.space4),
                _compressionCard(c),
                const SizedBox(height: Socle.space4),
                _integrationCard(c),
              ],
            );
          },
        );
      },
    );
  }

  Widget _languageCard(SocleColors c) {
    final i18n = I18n.instance;
    return SocleCard(
      title: L('Langue'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(L('Suivre la langue du système'), style: Socle.body.copyWith(color: c.text))),
              Switch(
                value: i18n.followsSystem,
                activeThumbColor: c.onAccentFill,
                activeTrackColor: c.accentFill,
                onChanged: (on) => _setLang(on ? 'auto' : i18n.lang),
              ),
            ],
          ),
          if (i18n.followsSystem)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(L('L\'interface suit la langue du Mac.'), style: Socle.meta.copyWith(color: c.textMuted)),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: Socle.space2),
              child: Row(
                children: [
                  Expanded(child: Text(L('Choisir la langue de l\'interface'), style: Socle.body.copyWith(color: c.text))),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: i18n.pref,
                      isDense: true,
                      dropdownColor: c.surfaceRaised,
                      style: Socle.body.copyWith(color: c.textStrong),
                      items: [for (final code in kLangs) DropdownMenuItem(value: code, child: Text(kLangNames[code] ?? code))],
                      onChanged: (v) {
                        if (v != null) _setLang(v);
                      },
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _extractionCard(SocleColors c) {
    return SocleCard(
      title: L('Extraction'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SocleCheck(
            value: prefs.trashAfter,
            onChanged: (v) => prefs.set('trashAfter', v),
            label: L('Mettre l\'archive à la corbeille après l\'extraction'),
          ),
          SocleCheck(
            value: prefs.simplifyName,
            onChanged: (v) => prefs.set('simplifyName', v),
            label: L('Simplifier le nom du dossier'),
            hint: L('Retire les étiquettes [..], les identifiants numériques de fin et les _ . superflus.'),
          ),
          if (prefs.simplifyName)
            Padding(
              padding: const EdgeInsets.only(left: 24, bottom: Socle.space2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      L('Longueur maximale du nom : {n} caractères', {'n': prefs.maxNameLength}),
                      style: Socle.body.copyWith(color: c.text),
                    ),
                  ),
                  SizedBox(
                    width: 130,
                    child: SliderTheme(
                      data: SliderThemeData(
                        activeTrackColor: c.accentFill,
                        inactiveTrackColor: c.control,
                        thumbColor: c.accentText,
                        overlayShape: SliderComponentShape.noOverlay,
                        trackHeight: 3,
                      ),
                      child: Slider(
                        value: prefs.maxNameLength.toDouble().clamp(15, 80),
                        min: 15,
                        max: 80,
                        divisions: 13,
                        onChanged: (v) => prefs.set('maxNameLength', v.round()),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          SocleCheck(
            value: prefs.flattenSingleRoot,
            onChanged: (v) => prefs.set('flattenSingleRoot', v),
            label: L('Ne pas doubler le dossier si l\'archive n\'en contient qu\'un'),
          ),
          SocleCheck(
            value: prefs.revealAfter,
            onChanged: (v) => prefs.set('revealAfter', v),
            label: L('Afficher le dossier dans le Finder après l\'extraction'),
          ),
        ],
      ),
    );
  }

  Widget _compressionCard(SocleColors c) {
    final levels = const [0, 1, 5, 9];
    final labels = {0: L('Aucune'), 1: L('Rapide'), 5: L('Normale'), 9: L('Maximale')};
    return SocleCard(
      title: L('Compression'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Socle.space3,
            runSpacing: Socle.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(L('Format par défaut'), style: Socle.body.copyWith(color: c.text)),
              SocleSegmented<ArchiveFormat>(
                options: ArchiveFormat.values,
                selection: prefs.defaultFormat,
                label: (f) => f.ext.toUpperCase(),
                onSelect: (f) => prefs.set('defaultFormat', f),
              ),
            ],
          ),
          const SizedBox(height: Socle.space3),
          Text(L('Niveau de compression'), style: Socle.body.copyWith(color: c.text)),
          const SizedBox(height: Socle.space2),
          SocleSegmented<int>(
            options: levels,
            selection: levels.contains(prefs.compressionLevel) ? prefs.compressionLevel : 5,
            label: (l) => labels[l] ?? '',
            onSelect: (l) => prefs.set('compressionLevel', l),
          ),
          const SizedBox(height: Socle.space2),
          Text(L('Plus la compression est forte, plus l\'archive est petite et lente à créer.'), style: Socle.meta.copyWith(color: c.textMuted)),
        ],
      ),
    );
  }

  Widget _integrationCard(SocleColors c) {
    final seven = SevenZip.available;
    final handlers = _handlers;
    final asDefault = handlers?.where((h) => h.isSelf).length ?? 0;
    return SocleCard(
      title: L('Intégration au Finder'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(L('Clic droit sur un fichier dans le Finder : « Extraire avec ARCHiVES », « Créer une ARCHiVE » et « Ouvrir dans ARCHiVES ». « Ouvrir avec » propose aussi ARCHiVES.'), style: Socle.body.copyWith(color: c.text)),
          const SizedBox(height: Socle.space3),
          // Menu du clic droit : extension Finder Sync embarquée dans le paquet.
          Text(L('Clic droit dans le Finder'), style: Socle.body.copyWith(color: c.text)),
          const SizedBox(height: Socle.space2),
          Text(
            L('Le menu du clic droit est fourni par une extension Finder (comme RClick ou WPS). macOS peut la désactiver : elle se rallume dans Réglages Système.'),
            style: Socle.meta.copyWith(color: c.textMuted),
          ),
          const SizedBox(height: Socle.space2),
          SocleButton(
            label: L('OUVRIR LES EXTENSIONS'),
            variant: SocleButtonVariant.tertiary,
            height: Socle.sizeControl,
            onPressed: () => PlatformOps.openUrl(
              'x-apple.systempreferences:com.apple.LoginItems-Settings.extension',
            ),
          ),
          const SizedBox(height: Socle.space3),
          if (handlers != null && handlers.isNotEmpty) ...[
            Row(
              children: [
                Text(L('Double-clic et « Ouvrir avec »'), style: Socle.body.copyWith(color: c.text)),
                const Spacer(),
                Text(
                  L('{n} formats sur {total}', {'n': '$asDefault', 'total': '${handlers.length}'}),
                  style: Socle.meta.copyWith(color: asDefault == handlers.length ? c.success : c.textMuted),
                ),
              ],
            ),
            const SizedBox(height: Socle.space2),
            Wrap(
              spacing: Socle.space2,
              runSpacing: Socle.space2,
              children: [
                for (final h in handlers)
                  _Badge(
                    label: h.ext,
                    detail: h.isSelf ? null : h.app,
                    on: h.isSelf,
                    c: c,
                  ),
              ],
            ),
            const SizedBox(height: Socle.space3),
            Row(
              children: [
                SocleButton(
                  label: _busy ? L('Application…') : L('DÉFINIR PAR DÉFAUT'),
                  variant: SocleButtonVariant.primary,
                  onPressed: _busy ? null : _setDefault,
                ),
                const SizedBox(width: Socle.space3),
                if (_message.isNotEmpty)
                  Expanded(child: Text(_message, style: Socle.meta.copyWith(color: c.success))),
              ],
            ),
            const SizedBox(height: Socle.space2),
          ] else if (SystemIntegration.supported)
            Text(L('Lecture des associations en cours…'), style: Socle.meta.copyWith(color: c.textMuted)),
          Row(
            children: [
              Flexible(
                child: Text(
                  L('Les services du Finder se règlent dans Réglages Système › Clavier › Raccourcis clavier › Services.'),
                  style: Socle.meta.copyWith(color: c.textMuted),
                ),
              ),
              const SizedBox(width: Socle.space2),
              if (SystemIntegration.supported)
                SocleButton(
                  label: L('OUVRIR LES RÉGLAGES'),
                  variant: SocleButtonVariant.tertiary,
                  height: Socle.sizeControl,
                  onPressed: () => PlatformOps.openUrl(
                    'x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Services',
                  ),
                ),
            ],
          ),
          const SizedBox(height: Socle.space2),
          Text(
            seven
                ? L('7zz est disponible : tous les formats et les mots de passe sont pris en charge.')
                : L('7zz est introuvable : seul le moteur Dart est utilisé (zip, tar, gz, bz2, xz, zst, sans mot de passe).'),
            style: Socle.meta.copyWith(color: seven ? c.success : c.textMuted),
          ),
          const SizedBox(height: 2),
          Text(
            L('Les permissions et les dates des fichiers sont conservées à l\'extraction comme à la création.'),
            style: Socle.meta.copyWith(color: c.textSubtle),
          ),
        ],
      ),
    );
  }
}

/// Pastille d'une extension : « zip » en vert si c'est nous, sinon avec le
/// programme qui l'ouvre.
class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.detail, required this.on, required this.c});

  final String label;
  final String? detail;
  final bool on;
  final SocleColors c;

  @override
  Widget build(BuildContext context) {
    final fg = on ? c.success : c.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Socle.space2, vertical: 3),
      decoration: BoxDecoration(
        color: on ? c.success.withValues(alpha: 0.12) : c.control,
        borderRadius: BorderRadius.circular(Socle.radiusMd),
        border: Border.all(color: on ? c.success.withValues(alpha: 0.4) : c.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: Socle.meta.copyWith(color: fg, fontWeight: FontWeight.w600)),
          if (detail != null && detail!.isNotEmpty) ...[
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                detail!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Socle.meta.copyWith(color: c.textSubtle),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
