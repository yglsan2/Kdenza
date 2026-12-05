/// Palettes de couleurs copiées de projets libres :
/// - « Lights » et « Default » : palettes officielles de **GIMP**
///   (GNOME/gimp, data/palettes/*.gpl — licence GPL).
/// - « Pastels » : palette de **MyPaint** (mypaint/mypaint, palettes/Pastels.gpl,
///   « From the GIMP distribution »).
/// Format .gpl : lignes « R G B\tNom » converties ici en ARGB.
class GplPalettes {
  /// GIMP « Lights » — tons clairs façon papier (Snow, Ivory, Lavender…).
  static const lights = <int>[
    0xFFFFFAFA, 0xFFF8F8FF, 0xFFF5F5F5, 0xFFDCDCDC, 0xFFFFF0F5, 0xFFFAF0E6,
    0xFFFAEBD7, 0xFFFFF8DC, 0xFFFFE4C4, 0xFFFFDAB9, 0xFFFFE4B5, 0xFFFFDEAD,
    0xFFFFE4E1, 0xFFFFF8DC, 0xFFFFFACD, 0xFFF0FFF0, 0xFFF0FFF0, 0xFFF0FFFF,
    0xFFF0F8FF, 0xFFE6E6FA, 0xFFFFE4E1, 0xFFFFFFFF,
  ];

  /// MyPaint « Pastels » — 17 pastels saturés doux.
  static const pastels = <int>[
    0xFFE29191, 0xFF99DD92, 0xFF93D8B9, 0xFF94C4D3, 0xFF949ACE, 0xFFB394CC,
    0xFFCC96B1, 0xFFCCA499, 0xFFDFE592, 0xFFFFA560, 0xFF6BFF63, 0xFF65FFCC,
    0xFF65C4FF, 0xFF656BFF, 0xFFAD65FF, 0xFFFF65F4, 0xFFFF6584, 0xFFFF6565,
  ];

  /// GIMP « Default » — couleurs de base + échelle de gris.
  static const base = <int>[
    0xFFFF0000, 0xFFFF00FF, 0xFF0000FF, 0xFF00FFFF, 0xFF00FF00, 0xFFFFFF00,
    0xFF7F0000, 0xFF7F007F, 0xFF00007F, 0xFF007F7F, 0xFF007F00, 0xFF827F00,
    0xFF000000, 0xFF191919, 0xFF333333, 0xFF4C4C4C, 0xFF666666, 0xFF7F7F7F,
    0xFF999999, 0xFFB2B2B2, 0xFFCCCCCC, 0xFFE5E5E5, 0xFFFFFFFF,
  ];

  static const all = <String, List<int>>{
    'Presets': [], // rempli par le picker avec ses propres presets
    'Pastels (MyPaint/GPL)': pastels,
    'Claires (GIMP/GPL)': lights,
    'Base (GIMP/GPL)': base,
  };
}
