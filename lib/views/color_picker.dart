import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../palette.dart';
import '../pipette.dart';
import '../store.dart';

/// Panneau de sélection de couleur façon Wickely : grande roue/zone HSV,
/// code hex, sliders RVB, nuancier de presets, couleurs récentes, pipette.
Future<int?> showColorPickerDialog(
  BuildContext context, {
  required int initial,
  String title = 'Choisir une couleur',
}) {
  return showDialog<int>(
    context: context,
    builder: (_) => _ColorPickerDialog(initial: initial, title: title),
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

  static const presets = <int>[
    // pastels Wickely
    0xFFFFFDF7, 0xFFFBF6EC, 0xFFF9EFEA, 0xFFEFF5EC, 0xFFEDF3F9, 0xFFF3EEF9,
    0xFF6FA8DC, 0xFFF2A65A, 0xFF81C784, 0xFFEF9A9A, 0xFFBA68C8, 0xFF4DB6AC,
    // vives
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
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  static String _toHex(int argb) =>
      '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  int get _argb => (_hsv.toColor()).withAlpha(0xFF).value;

  void _setHsv(HSVColor c, {bool updateHex = true}) {
    setState(() {
      _hsv = c;
      if (updateHex) _hex.text = _toHex(_argb);
    });
  }

  void _applyHex(String v) {
    var h = v.trim().replaceFirst('#', '');
    if (h.length == 6) {
      final c = int.tryParse(h, radix: 16);
      if (c != null) _setHsv(HSVColor.fromColor(Color(0xFF000000 | c)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final recent = store.recentColors;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // zone SV (saturation x valeur)
              LayoutBuilder(
                builder: (context, box) {
                  final w = box.maxWidth;
                  final h = 160.0;
                  return GestureDetector(
                    onPanDown: (d) => _setSv(d.localPosition, w, h),
                    onPanUpdate: (d) => _setSv(d.localPosition, w, h),
                    child: CustomPaint(
                      size: Size(w, h),
                      painter: _SvPainter(_hsv.hue),
                      child: Stack(
                        children: [
                          Positioned(
                            left: _hsv.saturation * w - 7,
                            top: (1 - _hsv.value) * h - 7,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                                color: _hsv.toColor(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
              // slider teinte
              Row(
                children: [
                  const Icon(Icons.palette_outlined, size: 20),
                  Expanded(
                    child: Slider(
                      value: _hsv.hue,
                      min: 0,
                      max: 360,
                      onChanged: (v) => _setHsv(_hsv.withHue(v)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // code hex + pipette
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _hex,
                      decoration: const InputDecoration(
                        labelText: 'Code hex',
                        prefixText: '#',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F#]')),
                        LengthLimitingTextInputFormatter(7),
                      ],
                      onChanged: _applyHex,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Pipette (version web : prélève une couleur de l’écran)',
                    icon: const Icon(Icons.colorize),
                    onPressed: () async {
                      final c = await pickScreenColor();
                      if (c != null) {
                        store.addRecentColor(c);
                        _setHsv(HSVColor.fromColor(Color(c)));
                      } else if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('Pipette : disponible dans la version web sur navigateur récent'),
                        ));
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // sliders RVB
              _rgbSlider('R', ((_argb >> 16) & 0xFF).toDouble(), (v) => _setHsv(HSVColor.fromColor(Color(0xFF000000 | ((v.round() << 16) | ((_argb >> 8) & 0xFF) << 8 | (_argb & 0xFF)))))),
              _rgbSlider('V', ((_argb >> 8) & 0xFF).toDouble(), (v) => _setHsv(HSVColor.fromColor(Color(0xFF000000 | ((_argb & 0xFF0000) | (v.round() << 8) | (_argb & 0xFF)))))),
              _rgbSlider('B', (_argb & 0xFF).toDouble(), (v) => _setHsv(HSVColor.fromColor(Color(0xFF000000 | ((_argb & 0xFFFF00) | v.round()))))),
              const SizedBox(height: 10),
              // aperçu
              Container(
                height: 34,
                decoration: BoxDecoration(
                  color: _hsv.toColor(),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade400),
                ),
                child: Center(
                  child: Text(_toHex(_argb), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, shadows: [Shadow(color: Colors.black54, blurRadius: 4)])),
                ),
              ),
              const SizedBox(height: 12),
              Text('Nuancier', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final c in presets)
                    GestureDetector(
                      onTap: () => _setHsv(HSVColor.fromColor(Color(c))),
                      child: CircleAvatar(
                        radius: 13,
                        backgroundColor: Color(c),
                        child: _argb == (0xFF000000 | c) ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
                      ),
                    ),
                ],
              ),
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Récentes', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final c in recent)
                      GestureDetector(
                        onTap: () => _setHsv(HSVColor.fromColor(Color(c))),
                        child: CircleAvatar(radius: 13, backgroundColor: Color(c)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(
          onPressed: () {
            store.addRecentColor(_argb);
            Navigator.of(context).pop(_argb);
          },
          child: const Text('Choisir'),
        ),
      ],
    );
  }

  void _setSv(Offset pos, double w, double h) {
    final s = (pos.dx / w).clamp(0.0, 1.0);
    final v = (1 - pos.dy / h).clamp(0.0, 1.0);
    _setHsv(_hsv.withSaturation(s).withValue(v));
  }

  Widget _rgbSlider(String label, double value, ValueChanged<double> onChanged) {
    return Row(
      children: [
        SizedBox(width: 16, child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold))),
        Expanded(
          child: Slider(value: value, min: 0, max: 255, divisions: 255, label: value.round().toString(), onChanged: onChanged),
        ),
        SizedBox(width: 34, child: Text(value.round().toString(), textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
      ],
    );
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
    // dégradé blanc -> transparent (horizontal)
    canvas.drawRect(Offset.zero & size, Paint()..shader = const LinearGradient(colors: [Colors.white, Colors.transparent], stops: [0, 1]).createShader(Offset.zero & size));
    // dégradé transparent -> noir (vertical)
    canvas.drawRect(Offset.zero & size, Paint()..shader = LinearGradient(colors: const [Colors.transparent, Colors.black], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(Offset.zero & size));
  }

  @override
  bool shouldRepaint(covariant _SvPainter old) => old.hue != hue;
}
