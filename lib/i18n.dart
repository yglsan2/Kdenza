/// ============================================================================
/// Couche de traduction — AUCUN texte traduit en dur dans le code :
///   • t('clé')        → clés nommées (onglets, menus) dans [strings] ;
///   • T('texte fr')     → littéraux FR (source de vérité) traduits via [literalTables]
///                       (un fichier lib/i18n_<lang>.dart par langue, ex. i18n_en*.dart).
/// Chaîne de repli : langue active → anglais → français d'origine (jamais de crash) :
/// une traduction partielle d'une nouvelle langue fonctionne immédiatement.
///
/// AJOUT D'UNE LANGUE X (voir tooling/i18n/README.md) :
///   py tooling/i18n/scaffold_locale.py <code> "<drapeau>"   (ex. py tooling/i18n/scaffold_locale.py de "🇩🇪")
///   → génère lib/i18n_<code>.dart (template à remplir) et enregistre la langue
///   py tooling/i18n/cov.py <code>   → liste les clés FR manquantes
///   3) traduire, puis flutter test (le test de couverture i18n contrôle tout).
/// ============================================================================
library;

import 'i18n_en.dart';
import 'i18n_en2.dart';
import 'i18n_en3.dart';
import 'i18n_en4.dart';
// @@I18N_IMPORT@@

/// Langues supportées : code ISO → drapeau affiché sur le bouton langue.
/// Le bouton langue CYCLE dans l'ordre de cette map (fr → en → … → fr).
const supportedLocales = <String, String>{
  'fr': '🇫🇷',
  'en': '🇬🇧',
    // @@I18N_LOCALE@@
};

/// Langue active globale (mirror de PlannerSettings.locale, pour T() sans contexte).
String gLocale = 'fr';

/// Chaînes nommées de l'interface. Clé → traduction par langue.
const Map<String, Map<String, String>> strings = {
  'fr': {
    'appTitle': 'Kdenza',
    'tabWeek': 'Semaine',
    'tabDay': 'Jour',
    'tabMonth': 'Mois',
    'tabNotes': 'Notes',
    'tabSearch': 'Recherche',
    'tabYear': 'Année',
    'menuExportPng': 'Exporter la semaine en image (PNG)…',
    'menuExportPdf': 'Exporter la semaine en PDF (imprimable)…',
    'menuSearch': 'Rechercher un événement…',
    'menuMonthView': 'Vue mensuelle',
    'menuFocusWeek': 'Focus semaine',
    'menuFocusMonth': 'Focus mois',
    'menuStats': 'Statistiques avancées…',
    'menuLock': 'Verrouiller l’app maintenant',
    'menuResetWeek': 'Réinitialiser la semaine…',
    'menuResetAll': 'Tout réinitialiser…',
    'menuSettings': 'Réglages',
    'remindersTitle': 'Rappels',
    'focusWeekTitle': 'Focus — cette semaine',
    'focusMonthTitle': 'Focus — ce mois',
    'statsTitle': 'Statistiques avancées',
    'soundLangNote': 'Français',
  },
  'en': {
    'appTitle': 'Kdenza',
    'tabWeek': 'Week',
    'tabDay': 'Day',
    'tabMonth': 'Month',
    'tabNotes': 'Notes',
    'tabSearch': 'Search',
    'tabYear': 'Year',
    'menuExportPng': 'Export the week as image (PNG)…',
    'menuExportPdf': 'Export the week as PDF (printable)…',
    'menuSearch': 'Search an event…',
    'menuMonthView': 'Month view',
    'menuFocusWeek': 'Focus week',
    'menuFocusMonth': 'Focus month',
    'menuStats': 'Advanced stats…',
    'menuLock': 'Lock the app now',
    'menuResetWeek': 'Reset the week…',
    'menuResetAll': 'Reset everything…',
    'menuSettings': 'Settings',
    'remindersTitle': 'Reminders',
    'focusWeekTitle': 'Focus — this week',
    'focusMonthTitle': 'Focus — this month',
    'statsTitle': 'Advanced stats',
    'soundLangNote': 'English',
  },
  // @@STRINGS_LOCALE@@ (scaffold_locale.py colle ici '<code>': {...strings['en'], ...}
};

/// Traduit [key] pour la langue [locale] (repli langue → anglais → français → clé brute).
String t(String key, [String locale = 'fr']) {
  return strings[locale]?[key] ?? strings['en']?[key] ?? strings['fr']?[key] ?? key;
}

/// Dictionnaire anglais complet des littéraux (i18n_en*.dart).
final Map<String, String> enLiterals = {...enLiteralsA, ...enLiteralsB, ...enLiteralsC, ...enLiteralsD};

/// Registre des dictionnaires de littéraux par langue ('en' = référence complète).
/// Une nouvelle langue s'enregistre ici (une seule ligne, voir @@I18N_TABLE@@).
final Map<String, Map<String, String>> literalTables = <String, Map<String, String>>{
  'en': enLiterals,
    // @@I18N_TABLE@@
};

/// Traduit un littéral français selon [gLocale] avec repli langue → anglais → français
/// (aucune traduction manquante ne fait jamais planter l'app).
/// Si la chaîne commence par un emoji suivi d'un espace (ex. titre stocké « 👥 Réunion »),
/// on traduit la partie texte et on réattache l'emoji (la clé exacte est essayée d'abord).
String T(String fr) {
  if (gLocale == 'fr') return fr;
  final direct = literalTables[gLocale]?[fr] ?? enLiterals[fr];
  if (direct != null) return direct;
  final m = RegExp(r'^(\p{So}\uFE0F?\s+)(.+)$', unicode: true).firstMatch(fr);
  if (m != null) {
    final rest = m.group(2)!;
    return '${m.group(1)}${literalTables[gLocale]?[rest] ?? enLiterals[rest] ?? rest}';
  }
  return fr;
}

/// Suffixe ordinal anglais : 1st, 2nd, 3rd, 4th… 11th/12th/13th (règle spéciale), 21st…
String ordinalSuffixEn(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return 'th';
  return switch (n % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' };
}

/// Map inverse EN→FR (construite paresseusement) pour re-canonicaliser une saisie.
Map<String, String>? _revEn;

/// Re-canonicalise un texte saisi dans la langue active vers sa clé FR :
/// « Meeting » (saisi en EN) → « Réunion », « 👥 Meeting » → « 👥 Réunion ».
/// Si aucune correspondance, renvoie la chaîne telle quelle (texte libre de l'utilisateur).
String canonicalFr(String s) {
  if (gLocale == 'fr') return s;
  _revEn ??= {for (final e in enLiterals.entries) e.value: e.key};
  final direct = _revEn![s];
  if (direct != null) return direct;
  final m = RegExp(r'^(\p{So}\uFE0F?\s+)(.+)$', unicode: true).firstMatch(s);
  if (m != null) {
    final r = _revEn![m.group(2)];
    if (r != null) return '${m.group(1)}$r';
  }
  return s;
}

/// Libellé localisé d'une semaine numérotée : « Semaine 50 » (FR) / « 50th week » (EN).
String weekOfLabel(int weekNumber) {
  if (gLocale == 'en') return '$weekNumber${ordinalSuffixEn(weekNumber)} week';
  return '${T('Semaine ')}$weekNumber';
}


