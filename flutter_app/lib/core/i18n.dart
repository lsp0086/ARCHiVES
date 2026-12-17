import 'dart:io';

import 'package:flutter/foundation.dart';

import 'strings.dart';
import 'strings_extra.dart';

/// Table effective : traductions du projet Swift + textes propres à la version Flutter.
const Map<String, List<String>> kTranslations = {...translations, ...extraTranslations};

/// Langues disponibles. Le français est la langue source (clé de `translations`),
/// les autres sont des index dans les tableaux de traductions.
const List<String> kLangs = ['fr', 'en', 'it', 'es', 'zh-Hans', 'zh-Hant', 'ja', 'ko'];

const Map<String, int> _index = {'en': 0, 'it': 1, 'es': 2, 'zh-Hans': 3, 'zh-Hant': 4, 'ja': 5, 'ko': 6};

/// Nom de chaque langue dans sa propre langue (menu de choix).
const Map<String, String> kLangNames = {
  'fr': 'Français',
  'en': 'English',
  'it': 'Italiano',
  'es': 'Español',
  'zh-Hans': '简体中文',
  'zh-Hant': '繁體中文',
  'ja': '日本語',
  'ko': '한국어',
};

/// Internationalisation : le texte français sert de clé ; langues fr, en, it, es, zh-Hans, zh-Hant, ja, ko.
/// Sans réglage, langue du système (anglais si non prise en charge) ; le réglage « appLang » la remplace
/// (« auto » ou un code de [kLangs]).
class I18n extends ChangeNotifier {
  I18n._();

  static final I18n instance = I18n._();

  /// Clé de préférence : « auto » (langue du système) ou un code de [kLangs].
  static const String prefKey = 'appLang';

  String _lang = 'en';
  String _pref = 'auto';

  String get lang => _lang;
  String get pref => _pref;
  bool get followsSystem => _pref == 'auto';

  /// Code de [kLangs] pour une langue système (« zh-Hans-CN », « zh_TW », « fr-CA »…), null si non prise en charge.
  static String? match(String code) {
    final lower = code.replaceAll('_', '-').toLowerCase();
    if (lower.startsWith('zh')) {
      if (lower.contains('hant') ||
          lower.startsWith('zh-tw') ||
          lower.startsWith('zh-hk') ||
          lower.startsWith('zh-mo')) {
        return 'zh-Hant';
      }
      return 'zh-Hans';
    }
    if (lower.length < 2) return null;
    final two = lower.substring(0, 2);
    return const ['fr', 'en', 'it', 'es', 'ja', 'ko'].contains(two) ? two : null;
  }

  /// Langues préférées du système, du plus au moins prioritaire.
  static List<String> get systemPreferred {
    try {
      final locales = PlatformDispatcher.instance.locales;
      final tags = locales.map((l) => l.toLanguageTag()).where((t) => t.isNotEmpty).toList();
      if (tags.isNotEmpty) return tags;
    } catch (_) {
      // environnement de test sans PlatformDispatcher
    }
    return [Platform.localeName];
  }

  static String systemLang([List<String>? preferred]) {
    for (final code in preferred ?? systemPreferred) {
      final l = match(code);
      if (l != null) return l;
    }
    return 'en';
  }

  /// Langue effective : le réglage de l'app s'il est valide, sinon la langue du système.
  static String resolve(String? pref) {
    if (pref == null || pref == 'auto' || !kLangs.contains(pref)) return systemLang();
    return pref;
  }

  /// Langue d'interface pour la valeur du réglage (sans l'enregistrer).
  static String langFor(String pref) => resolve(pref);

  /// Au démarrage : lit le réglage sans notifier.
  void setup(String? pref) {
    _pref = (pref != null && (pref == 'auto' || kLangs.contains(pref))) ? pref : 'auto';
    _lang = resolve(_pref);
  }

  /// Enregistre le réglage (« auto » = langue du système) et change la langue de l'interface.
  void set(String pref) {
    final normalized = (pref == 'auto' || kLangs.contains(pref)) ? pref : 'auto';
    _pref = normalized;
    final next = resolve(normalized);
    if (next == _lang) return;
    _lang = next;
    notifyListeners();
  }

  String tr(String text, [Map<String, Object> kw = const {}]) {
    var out = text;
    final i = _index[_lang];
    final list = kTranslations[text];
    if (_lang != 'fr' && i != null && list != null && i < list.length && list[i].isNotEmpty) {
      out = list[i];
    }
    for (final e in kw.entries) {
      out = out.replaceAll('{${e.key}}', '${e.value}');
    }
    return out;
  }
}

/// Texte traduit dans la langue courante (le français est la clé).
String L(String text, [Map<String, Object> kw = const {}]) => I18n.instance.tr(text, kw);
