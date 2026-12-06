import 'package:flutter/material.dart';

/// Palettes façon planner papier (Wickely-like) : pastels doux, page crème.
class Palette {
  /// Code couleur des 7 jours de la semaine (index = weekday-1, lundi=0).
  /// L'utilisateur peut modifier chaque jour dans les réglages.
  static const defaultWeekdayColors = <int>[
    0xFF7C3AED, // lundi - violet profond
    0xFF1E40AF, // mardi - bleu nuit profond
    0xFF0D9488, // mercredi - teal
    0xFF16A34A, // jeudi - vert vif
    0xFFCA8A04, // vendredi - ambre doré
    0xFFEA580C, // samedi - orange vif
    0xFF9F1239, // dimanche - cramoisi profond (alerte classe)
  ];

  static const paperWhite = Color(0xFFFFFDF7);
  static const cream = Color(0xFFFBF6EC);
  static const blush = Color(0xFFF9EFEA);
  static const sage = Color(0xFFEFF5EC);
  static const sky = Color(0xFFEDF3F9);

  /// Thèmes de page (clair). En mode sombre, une variante assourdie est
  /// calculée automatiquement à partir de la teinte choisie.
  static const pageThemes = <int, String>{
    0xFFFFFDF7: 'Papier',
    0xFFFBF6EC: 'Crème',
    0xFFF9EFEA: 'Blush',
    0xFFEFF5EC: 'Sauge',
    0xFFEDF3F9: 'Ciel',
    0xFFF3EEF9: 'Lavande',
    0xFFFDF3E3: 'Miel',
    0xFFEAF4F4: 'Lagon',
    0xFFFBEAEA: 'Poudre',
  };

  /// Variantes sombres des thèmes de page : fond noir profond façon Aviniti,
  /// avec une très légère teinte pour distinguer les thèmes entre eux.
  static const pageThemesDark = <int, String>{
    0xFF050507: 'Papier',
    0xFF0B0805: 'Crème',
    0xFF0C0706: 'Blush',
    0xFF070B07: 'Sauge',
    0xFF060A10: 'Ciel',
    0xFF0A0710: 'Lavande',
    0xFF0B0904: 'Miel',
    0xFF060A0A: 'Lagon',
    0xFF0C0708: 'Poudre',
  };

  /// Couleur de page effective selon le mode sombre.
  static int pageColorFor(int pageColor, bool dark) {
    if (!dark) return pageColor;
    final idx = pageThemes.keys.toList().indexOf(pageColor);
    if (idx >= 0 && idx < pageThemesDark.length) {
      return pageThemesDark.keys.toList()[idx];
    }
    return 0xFF050507;
  }

  static const accents = <int, String>{
    0xFFA855F7: 'Violet',
    0xFF5B8DEF: 'Bleu',
    0xFFE57373: 'Corail',
    0xFF81C784: 'Vert',
    0xFFFFB74D: 'Ambre',
    0xFFBA68C8: 'Violet',
    0xFF4DB6AC: 'Turquoise',
    0xFF90A4AE: 'Gris',
    0xFF212121: 'Encre',
  };

  /// Couleurs de catégories proposées (pastels Wickely).
  static const categoryColors = <int>[
    0xFF6FA8DC, 0xFFF2A65A, 0xFF81C784, 0xFFEF9A9A, 0xFFBA68C8,
    0xFF4DB6AC, 0xFFFFB74D, 0xFF90A4AE, 0xFFA1887F, 0xFF64B5F6,
  ];

  static Color withAlpha(Color c, double a) => c.withValues(alpha: a);
}

/// Définition d'un thème nommé de l'app (fond + accent + mode sombre + néon).
class AppThemeDef {
  const AppThemeDef({required this.name, required this.dark, required this.page, required this.accent, this.neon = false});

  final String name;
  final bool dark; // mode sombre ou clair
  final int page; // couleur de fond de page
  final int accent; // couleur d'accent (contours, boutons, sélection)
  final bool neon; // boutons/contours en « néon » (bordure transparente sur fond sombre)
}

/// Thèmes prêts à l'emploi. « perso » = couleurs réglées à la main (page/accent).
const appThemes = <String, AppThemeDef>{
  'purple_neon': AppThemeDef(name: 'PurpleNeon — noir profond + néon violet', dark: true, page: 0xFF050507, accent: 0xFFA855F7, neon: true),
  'jour': AppThemeDef(name: 'Jour — clair chaud, violet profond', dark: false, page: 0xFFFAF6EF, accent: 0xFF6D28D9),
  'papier': AppThemeDef(name: 'Papier — crème encre bleue', dark: false, page: 0xFFFBF6EC, accent: 0xFF2563EB),
  'sunset': AppThemeDef(name: 'Coucher de soleil — pêche clair', dark: false, page: 0xFFFBEFE6, accent: 0xFFE11D48),
  'ocean': AppThemeDef(name: 'Océan — sombre bleu nuit', dark: true, page: 0xFF060A12, accent: 0xFF38BDF8),
  'foret': AppThemeDef(name: 'Forêt — sombre vert sapin', dark: true, page: 0xFF070B08, accent: 0xFF4ADE80),
  // Déclinaisons « néon sombre »
  'dark_blue_neon': AppThemeDef(name: 'DarkBlueNeon — noir + néon bleu', dark: true, page: 0xFF04070F, accent: 0xFF38BDF8, neon: true),
  'fresh_green_neon': AppThemeDef(name: 'FreshGreenNeon — noir + néon vert menthe', dark: true, page: 0xFF050A07, accent: 0xFF34D399, neon: true),
  'hot_pink_neon': AppThemeDef(name: 'HotPinkNeon — noir + néon rose', dark: true, page: 0xFF0F0509, accent: 0xFFF472B6, neon: true),
  'amber_neon': AppThemeDef(name: 'AmberNeon — noir + néon ambre', dark: true, page: 0xFF0C0803, accent: 0xFFFBBF24, neon: true),
  // Équivalents « néon clair »
  'jour_neon': AppThemeDef(name: 'JourNéon — clair lavande + contour violet', dark: false, page: 0xFFF6F2FF, accent: 0xFF8B5CF6, neon: true),
  'jour_mint': AppThemeDef(name: 'JourMenthe — clair menthe + néon vert', dark: false, page: 0xFFF0FDF8, accent: 0xFF10B981, neon: true),
  'jour_peche': AppThemeDef(name: 'JourPêche — clair pêche + néon orange', dark: false, page: 0xFFFFF4EC, accent: 0xFFFB923C, neon: true),
  // Variantes thématiques
  'minuit': AppThemeDef(name: 'Minuit — bleu ardoise profond', dark: true, page: 0xFF020617, accent: 0xFF818CF8),
  'aurore': AppThemeDef(name: 'Aurore — clair rose poudré', dark: false, page: 0xFFFFF1F2, accent: 0xFFF43F5E),
  'lavande': AppThemeDef(name: 'Lavande — clair lilas', dark: false, page: 0xFFFAF5FF, accent: 0xFFA855F7),
  'ardoise': AppThemeDef(name: 'Ardoise — gris bleuté sombre', dark: true, page: 0xFF0B0F14, accent: 0xFF94A3B8),
};

/// Thème effectif : nommé, ou « perso » (couleurs manuelles des réglages).
AppThemeDef resolveTheme(String appTheme, {required bool darkMode, required int pageColor, required int accentColor}) {
  if (appTheme != 'perso' && appThemes.containsKey(appTheme)) return appThemes[appTheme]!;
  return AppThemeDef(
    name: 'Personnalisé',
    dark: darkMode,
    page: Palette.pageColorFor(pageColor, darkMode),
    accent: accentColor,
    neon: darkMode,
  );
}
