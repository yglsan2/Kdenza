/// Échafaudage multilingue : pour l'instant seul le **français** est proposé
/// (drapeau 🇫🇷). Pour ajouter une langue, il suffit d'ajouter une entrée
/// dans [strings] (ex. 'en', 'lv'…) avec les mêmes clés — toute clé manquante
/// retombe sur le français, puis sur la clé elle-même : aucun crash possible.
library;

/// Langues supportées : code ISO → drapeau affiché.
const supportedLocales = <String, String>{
  'fr': '🇫🇷',
};

/// Chaînes de l'interface. Clé → traduction par langue.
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
    // NOTE : pour ajouter une langue, ajouter une entrée dans `strings` ci-dessous
    // + dans `supportedLocales` — c'est tout.
    'soundLangNote': 'Français',
  },
};

/// Traduit [key] pour la langue [locale] (repli français, puis clé brute).
String t(String key, [String locale = 'fr']) {
  return strings[locale]?[key] ?? strings['fr']?[key] ?? key;
}
