/// ============================================================================
/// Couche de traduction — AUCUN texte traduit en dur dans le code :
///   • t('clé')        → clés nommées (onglets, menus) dans [strings] ;
///   • T('texte fr')   → littéraux : dictionnaire [enLiterals] (i18n_en*.dart),
///                       repli sur le français si la clé manque (jamais de crash).
/// Pour ajouter une langue : ajouter le code dans [supportedLocales], les clés
/// dans [strings], et un dictionnaire <lang>Literals — c'est tout.
/// ============================================================================
library;

import 'i18n_en.dart';
import 'i18n_en2.dart';
import 'i18n_en3.dart';
import 'i18n_en4.dart';

/// Langues supportées : code ISO → drapeau affiché sur le bouton langue.
const supportedLocales = <String, String>{
  'fr': '🇫🇷',
  'en': '🇬🇧',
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
};

/// Traduit [key] pour la langue [locale] (repli français, puis clé brute).
String t(String key, [String locale = 'fr']) {
  return strings[locale]?[key] ?? strings['fr']?[key] ?? key;
}

/// Dictionnaire anglais complet des littéraux (i18n_en*.dart).
final Map<String, String> enLiterals = {...enLiteralsA, ...enLiteralsB, ...enLiteralsC, ...enLiteralsD};

/// Traduit un texte littéral français selon [gLocale] :
/// anglais si connu, sinon le texte français d'origine (aucun crash).
String T(String fr) => gLocale == 'en' ? (enLiterals[fr] ?? fr) : fr;
