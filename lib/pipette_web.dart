import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Pipette écran via l'API EyeDropper du navigateur (web uniquement).
/// Renvoie une couleur ARGB ou null si l'API est indisponible.
Future<int?> pickScreenColor() async {
  try {
    final win = web.window as dynamic;
    if (win.EyeDropper == null) return null;
    final dropper = win.EyeDropper();
    final promise = dropper.open() as JSPromise<JSObject>;
    final res = await promise.toDart;
    final hex = (res as dynamic).sRGBHex as String; // "#rrggbb"
    return hexToArgb(hex);
  } catch (_) {
    return null;
  }
}

int hexToArgb(String hex) {
  var h = hex.replaceFirst('#', '');
  if (h.length == 6) h = 'FF$h';
  return int.parse(h, radix: 16);
}
