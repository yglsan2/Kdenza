import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../palettes_gpl.dart';
import '../pipette.dart';
import '../store.dart';
import '../i18n.dart';

/// Sélecteur de couleur façon logiciel de graphisme (GIMP/Photoshop/Picasa) :
/// grand carré SV + slider de teinte, champs numériques H/S/L, hex et R/V/B,
/// aperçu, nuancier, couleurs récentes, pipette écran (web).
Future<int?> showColorPickerDialog(
  BuildContext context, {
  required int initial,
  String? title,
}) {
  final effectiveTitle = title ?? T('Choisir une couleur');
  return showDialog<int>(
    context: context,
    builder: (_) => _ColorPickerDialog(initial: initial, title: effectiveTitle),
  );
}

class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog({required this.initial, required this.title});

  final int initial;
  final String title;

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late HSVColor _hsv;
  late TextEditingController _hex;
  late TextEditingController _h;
  late TextEditingController _s;
  late TextEditingController _l;
  late TextEditingController _r;
  late TextEditingController _g;
  late TextEditingController _b;
  int _paletteTab = 0; // 0 = presets internes, 1.. = palettes GPL copiées
  // noms FR canoniques : JAMAIS de T() dans un static final (évalué une seule fois, locale figée)
  static const _paletteNames = ['Presets', 'Pastels (MyPaint)', 'Claires (GIMP)', 'Base (GIMP)'];

  static const presets = <int>[
    0xFFFFFDF7, 0xFFFBF6EC, 0xFFF9EFEA, 0xFFEFF5EC, 0xFFEDF3F9, 0xFFF3EEF9,
    0xFF6FA8DC, 0xFFF2A65A, 0xFF81C784, 0xFFEF9A9A, 0xFFBA68C8, 0xFF4DB6AC,
    0xFFF44336, 0xFFE91E63, 0xFF9C27B0, 0xFF673AB7, 0xFF3F51B5, 0xFF2196F3,
    0xFF03A9F4, 0xFF00BCD4, 0xFF009688, 0xFF4CAF50, 0xFF8BC34A, 0xFFCDDC39,
    0xFFFFEB3B, 0xFFFFC107, 0xFFFF9800, 0xFFFF5722, 0xFF795548, 0xFF607D8B,
    0xFF000000, 0xFF9E9E9E, 0xFFFFFFFF,
  ];

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(Color(widget.initial));
    _hex = TextEditingController(text: _toHex(widget.initial));
    _h = TextEditingController(text: _hsv.hue.round().toString());
    _s = TextEditingController(text: (_hsv.saturation * 100).round().toString());
    _l = TextEditingController(text: (_hsv.value * 100).round().toString());
    final rgb = _hsv.toColor();
    _r = TextEditingController(text: ((rgb.r * 255).round()).toString());
    _g = TextEditingController(text: ((rgb.g * 255).round()).toString());
    _b = TextEditingController(text: ((rgb.b * 255).round()).toString());
  }

  @override
  void dispose() {
    for (final c in [_hex, _h, _s, _l, _r, _g, _b]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _toHex(int argb) =>
      '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  int get _argb => _hsv.toColor().withAlpha(0xFF).value;

  void _setHsv(HSVColor c) {
    setState(() {
      _hsv = c;
      _hex.text = _toHex(_argb);
      _h.text = c.hue.round().toString();
      _s.text = (c.saturation * 100).round().toString();
      _l.text = (c.value * 100).round().toString();
      final rgb = c.toColor();
      _r.text = (rgb.r * 255).round().toString();
      _g.text = (rgb.g * 255).round().toString();
      _b.text = (rgb.b * 255).round().toString();
    });
  }

  void _applyHex(String v) {
    var h = v.trim().replaceFirst('#', '');
    if (h.length == 6) {
      final c = int.tryParse(h, radix: 16);
      if (c != null) _setHsv(HSVColor.fromColor(Color(0xFF000000 | c)));
    }
  }

  void _applyHsl() {
    final h = double.tryParse(_h.text) ?? _hsv.hue;
    final s = (double.tryParse(_s.text) ?? 0) / 100;
    final l = (double.tryParse(_l.text) ?? 0) / 100;
    _setHsv(HSVColor.fromAHSV(1, h.clamp(0, 360), s.clamp(0, 1), l.clamp(0, 1)));
  }

  void _applyRgb() {
    final r = (int.tryParse(_r.text) ?? 0).clamp(0, 255);
    final g = (int.tryParse(_g.text) ?? 0).clamp(0, 255);
    final b = (int.tryParse(_b.text) ?? 0).clamp(0, 255);
    _setHsv(HSVColor.fromColor(Color.fromARGB(0xFF, r, g, b)));
  }

  @override
  Widget build(BuildContext context) {
    final recent = store.recentColors;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // aperçu + pipette
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 40,
                      decoration: BoxDecoration(
                        color: _hsv.toColor(),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade400),
                      ),
                      child: Center(
                        child: Text(
                          _toHex(_argb),
                          style: TextStyle(
                            color: _hsv.value > 0.6 && _hsv.saturation < 0.3 ? Colors.black : Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: T('Pipette : prélève une couleur directement sur l’écran'),
                    icon: const Icon(Icons.colorize),
                    onPressed: () async {
                      final c = await pickScreenColor();
                      if (c != null) {
                        store.addRecentColor(c);
                        _setHsv(HSVColor.fromColor(Color(c)));
                      } else if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar( SnackBar(
                          content: Text(T('Pipette écran : disponible dans la version web (navigateur récent)')),
                        ));
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // pastilles rapides : les couleurs vives en un tap
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in const [0xFFE53935, 0xFFFB8C00, 0xFFFDD835, 0xFF43A047, 0xFF00ACC1, 0xFF1E88E5, 0xFF8E24AA, 0xFFA855F7, 0xFFEC407A, 0xFF795548, 0xFF607D8B, 0xFF212121])
                    GestureDetector(
                      onTap: () {
                        store.addRecentColor(0xFF000000 | c);
                        _setHsv(HSVColor.fromColor(Color(0xFF000000 | c)));
                      },
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color(0xFF000000 | c),
                          shape: BoxShape.circle,
                          border: Border.all(color: _argb == (0xFF000000 | c) ? Colors.black : Colors.grey.shade400, width: _argb == (0xFF000000 | c) ? 3 : 1.5),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 3, offset: const Offset(0, 1))],
                        ),
                        child: _argb == (0xFF000000 | c) ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              // zone SV
              LayoutBuilder(
                builder: (context, box) {
                  final w = box.maxWidth - 0;
                  const h = 190.0;
                  return GestureDetector(
                    onPanDown: (d) => _setSv(d.localPosition, w, h),
                    onPanUpdate: (d) => _setSv(d.localPosition, w, h),
                    child: CustomPaint(
                      size: Size(w, h),
                      painter: _SvPainter(_hsv.hue),
                      child: SizedBox(
                        width: w,
                        height: h,
                        child: Stack(
                        children: [
                          Positioned(
                            left: _hsv.saturation * w - 8,
                            top: (1 - _hsv.value) * h - 8,
                            child: Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2.5),
                                color: _hsv.toColor(),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 4)],
                              ),
                            ),
                          ),
                        ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              // slider teinte avec piste arc-en-ciel
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 14,
                  trackShape: const RoundedRectSliderTrackShape(),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
                ),
                child: ShaderMask(
                  shaderCallback: (bounds) => LinearGradient(
                    colors: List.generate(7, (i) => HSVColor.fromAHSV(1, i * 60.0, 1, 1).toColor()),
                  ).createShader(bounds),
                  child: Slider(
                    value: _hsv.hue,
                    min: 0,
                    max: 360,
                    onChanged: (v) => _setHsv(_hsv.withHue(v)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // champs numériques façon GIMP : H S L puis R V B puis hex
              _numRow([
                _field('H', _h, 360, _applyHsl),
                _field('S', _s, 100, _applyHsl),
                _field('L', _l, 100, _applyHsl),
              ]),
              const SizedBox(height: 6),
              _numRow([
                _field('R', _r, 255, _applyRgb),
                _field('V', _g, 255, _applyRgb),
                _field('B', _b, 255, _applyRgb),
              ]),
              const SizedBox(height: 6),
              TextField(
                controller: _hex,
                decoration:  InputDecoration(
                  labelText: T('Hexadécimal'),
                  prefixText: '#',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F#]')),
                  LengthLimitingTextInputFormatter(7),
                ],
                onSubmitted: _applyHex,
                onChanged: _applyHex,
              ),
              const SizedBox(height: 12),
              Text(T('Palettes'), style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < _paletteNames.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(T(_paletteNames[i]), style: const TextStyle(fontSize: 11)),
                          selected: _paletteTab == i,
                          onSelected: (_) => setState(() => _paletteTab = i),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in _currentPalette())
                    GestureDetector(
                      onTap: () => _setHsv(HSVColor.fromColor(Color(c))),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Color(c),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _argb == (0xFF000000 | c) ? Colors.black : Colors.grey.shade400,
                            width: _argb == (0xFF000000 | c) ? 2.5 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(T('Récentes'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final c in recent)
                      GestureDetector(
                        onTap: () => _setHsv(HSVColor.fromColor(Color(c))),
                        child: CircleAvatar(radius: 14, backgroundColor: Color(c)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child:  Text(T('Annuler'))),
        FilledButton(
          onPressed: () {
            store.addRecentColor(_argb);
            Navigator.of(context).pop(_argb);
          },
          child:  Text(T('Choisir')),
        ),
      ],
    );
  }

  List<int> _currentPalette() {
    switch (_paletteTab) {
      case 1: return GplPalettes.pastels;
      case 2: return GplPalettes.lights;
      case 3: return GplPalettes.base;
      default: return presets;
    }
  }

  Widget _field(String label, TextEditingController c, int max, VoidCallback onApply) {
    return Expanded(
      child: TextField(
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10)),
        onSubmitted: (_) => onApply(),
        onEditingComplete: onApply,
      ),
    );
  }

  Widget _numRow(List<Widget> children) => Row(children: [for (var i = 0; i < children.length; i++) ...[children[i], if (i < children.length - 1) const SizedBox(width: 6)]]);

  void _setSv(Offset pos, double w, double h) {
    final s = (pos.dx / w).clamp(0.0, 1.0);
    final v = (1 - pos.dy / h).clamp(0.0, 1.0);
    _setHsv(_hsv.withSaturation(s).withValue(v));
  }
}

class _SvPainter extends CustomPainter {
  _SvPainter(this.hue);
  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    // base : teinte pure -> blanc (horizontal)
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          colors: [HSVColor.fromAHSV(1, hue, 1, 1).toColor(), Colors.white],
        ).createShader(Offset.zero & size),
    );
    // dégradé transparent -> noir (vertical)
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.transparent, Colors.black],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant _SvPainter old) => old.hue != hue;
}
