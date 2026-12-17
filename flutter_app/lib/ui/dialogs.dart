import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/prefs.dart';
import 'theme.dart';
import 'widgets.dart';

/// Mot de passe d'une archive à extraire ; null = annulé.
Future<String?> askExtractPassword(BuildContext context, String name, bool retry) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) {
      final c = Socle.colors(context);
      return AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Socle.radiusLg)),
        title: Text(L('Mot de passe requis'), style: Socle.heading.copyWith(color: c.textStrong)),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                retry
                    ? L('Mot de passe incorrect pour « {name} ». Réessayez.', {'name': name})
                    : L('« {name} » est protégée par un mot de passe.', {'name': name}),
                style: Socle.body.copyWith(color: c.text),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: Socle.space3),
              TextField(
                controller: controller,
                obscureText: true,
                autofocus: true,
                style: Socle.body.copyWith(color: c.textStrong),
                decoration: InputDecoration(
                  hintText: L('Mot de passe'),
                  filled: true,
                  fillColor: c.bgSunken,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: Socle.space3, vertical: Socle.space2),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(Socle.radius), borderSide: BorderSide(color: c.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Socle.radius), borderSide: BorderSide(color: c.border)),
                ),
                onSubmitted: (_) {
                  final v = controller.text;
                  Navigator.of(context).pop(v.isEmpty ? null : v);
                },
              ),
            ],
          ),
        ),
        actions: [
          SocleButton(label: L('Annuler'), onPressed: () => Navigator.of(context).pop()),
          SocleButton(
            label: L('VALIDER'),
            variant: SocleButtonVariant.primary,
            onPressed: () {
              final v = controller.text;
              Navigator.of(context).pop(v.isEmpty ? null : v);
            },
          ),
        ],
      );
    },
  );
}

/// Format + mot de passe (confirmé) d'une archive à créer ; null = annulé.
Future<(ArchiveFormat, String)?> askCreateProtected(BuildContext context, ArchiveFormat defaultFormat) async {
  var message = L('Choisissez le format et le mot de passe. Le contenu sera chiffré (AES-256).');
  while (true) {
    if (!context.mounted) return null;
    final result = await _askCreateOnce(context, defaultFormat, message);
    if (result == null) return null;
    if (result.password.isEmpty) {
      message = L('Le mot de passe est vide.');
      continue;
    }
    if (result.password != result.confirmation) {
      message = L('Les deux mots de passe sont différents.');
      continue;
    }
    return (result.format, result.password);
  }
}

class _CreateAnswer {
  _CreateAnswer(this.format, this.password, this.confirmation);
  final ArchiveFormat format;
  final String password;
  final String confirmation;
}

Future<_CreateAnswer?> _askCreateOnce(BuildContext context, ArchiveFormat defaultFormat, String message) {
  final p1 = TextEditingController();
  final p2 = TextEditingController();
  var format = defaultFormat;
  return showDialog<_CreateAnswer>(
    context: context,
    builder: (context) {
      final c = Socle.colors(context);
      InputDecoration deco(String hint) => InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: c.bgSunken,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: Socle.space3, vertical: Socle.space2),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(Socle.radius), borderSide: BorderSide(color: c.border)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Socle.radius), borderSide: BorderSide(color: c.border)),
          );
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Socle.radiusLg)),
          title: Text(L('Créer une ARCHiVE protégée'), style: Socle.heading.copyWith(color: c.textStrong)),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message, style: Socle.body.copyWith(color: c.text), textAlign: TextAlign.center),
                const SizedBox(height: Socle.space3),
                Row(
                  children: [
                    Text(L('Format'), style: Socle.body.copyWith(color: c.text)),
                    const SizedBox(width: Socle.space2),
                    SocleSegmented<ArchiveFormat>(
                      options: ArchiveFormat.values,
                      selection: format,
                      label: (f) => f.ext.toUpperCase(),
                      onSelect: (f) => setState(() => format = f),
                    ),
                  ],
                ),
                const SizedBox(height: Socle.space2),
                TextField(controller: p1, obscureText: true, autofocus: true, style: Socle.body.copyWith(color: c.textStrong), decoration: deco(L('Mot de passe'))),
                const SizedBox(height: Socle.space2),
                TextField(controller: p2, obscureText: true, style: Socle.body.copyWith(color: c.textStrong), decoration: deco(L('Confirmer le mot de passe'))),
              ],
            ),
          ),
          actions: [
            SocleButton(label: L('Annuler'), onPressed: () => Navigator.of(context).pop()),
            SocleButton(
              label: L('VALIDER'),
              variant: SocleButtonVariant.primary,
              onPressed: () => Navigator.of(context).pop(_CreateAnswer(format, p1.text, p2.text)),
            ),
          ],
        ),
      );
    },
  );
}

/// Échecs d'un lot de travaux : premier titre, détails cumulés.
Future<void> showFailures(BuildContext context, List<(String, String)> failures) {
  final title = failures.first.$1;
  final detail = failures.map((f) => f.$1 == title ? f.$2 : '${f.$1}\n${f.$2}').join('\n\n');
  return _message(context, title, detail);
}

Future<void> _message(BuildContext context, String title, String text) {
  final c = Socle.colors(context);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Socle.radiusLg)),
      title: Text(title, style: Socle.heading.copyWith(color: c.textStrong)),
      content: SizedBox(width: 360, child: Text(text, style: Socle.body.copyWith(color: c.text))),
      actions: [SocleButton(label: L('Fermer'), variant: SocleButtonVariant.primary, onPressed: () => Navigator.of(context).pop())],
    ),
  );
}

Future<void> showMessage(BuildContext context, String title, String text) => _message(context, title, text);

/// Fenêtre « À propos ».
Future<void> showAbout(BuildContext context, {required String version, required String build}) {
  final c = Socle.colors(context);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Socle.radiusLg)),
      title: Text(L('À propos de ARCHiVES'), style: Socle.heading.copyWith(color: c.textStrong)),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            brandedText('ARCHiVES', Socle.display.copyWith(color: c.textStrong), c),
            const SizedBox(height: Socle.space1_5),
            Text(L('Version {v} ({b})', {'v': version, 'b': build}), style: Socle.meta.copyWith(color: c.textMuted)),
            const SizedBox(height: Socle.space4),
            Text(L('Extraction et compression d\'archives, légère et intégrée au Finder.'), style: Socle.body.copyWith(color: c.text), textAlign: TextAlign.center),
            const SizedBox(height: Socle.space3),
            Text(L('Starbudweiser & Claude Code (Anthropic)'), style: Socle.labelStrong.copyWith(color: c.textStrong), textAlign: TextAlign.center),
            Text(L('Licence MIT. © 2026 Starbudweiser.'), style: Socle.body.copyWith(color: c.text), textAlign: TextAlign.center),
            Text(L('Fait partie du DESKTOP MAC TOOLKIT.'), style: Socle.body.copyWith(color: c.text), textAlign: TextAlign.center),
            const SizedBox(height: Socle.space3),
            Text(L('Fourni en l\'état, sans garantie.'), style: Socle.meta.copyWith(color: c.textMuted), textAlign: TextAlign.center),
            Text(L('Inspiré de The Unarchiver, sans lien avec ses auteurs. Utilise libarchive et 7-Zip.'), style: Socle.meta.copyWith(color: c.textMuted), textAlign: TextAlign.center),
          ],
        ),
      ),
      actions: [SocleButton(label: L('Fermer'), variant: SocleButtonVariant.primary, onPressed: () => Navigator.of(context).pop())],
    ),
  );
}
