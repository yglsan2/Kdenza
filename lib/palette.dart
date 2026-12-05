import 'package:flutter/material.dart';

/// Palettes façon planner papier (Wickely-like) : pastels doux, page crème.
class Palette {
  static const paperWhite = Color(0xFFFFFDF7);
  static const cream = Color(0xFFFBF6EC);
  static const blush = Color(0xFFF9EFEA);
  static const sage = Color(0xFFEFF5EC);
  static const sky = Color(0xFFEDF3F9);

  static const pageThemes = <int, String>{
    0xFFFFFDF7: 'Papier',
    0xFFFBF6EC: 'Crème',
    0xFFF9EFEA: 'Blush',
    0xFFEFF5EC: 'Sauge',
    0xFFEDF3F9: 'Ciel',
  };

  static const accents = <int, String>{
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
