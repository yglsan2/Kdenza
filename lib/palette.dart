import 'package:flutter/material.dart';

/// Palettes façon planner papier (Wickely-like) : pastels doux, page crème.
class Palette {
  /// Code couleur des 7 jours de la semaine (index = weekday-1, lundi=0).
  /// L'utilisateur peut modifier chaque jour dans les réglages.
  static const defaultWeekdayColors = <int>[
    0xFFE53935, // lundi - rouge
    0xFFFB8C00, // mardi - orange
    0xFFFDD835, // mercredi - jaune
    0xFF43A047, // jeudi - vert
    0xFF558B2F, // vendredi - vert kaki sombre
    0xFF1E88E5, // samedi - bleu
    0xFF8E24AA, // dimanche - violet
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
