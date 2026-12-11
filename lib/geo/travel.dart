// ============================================================================
// TRAJET & heure de départ (100 % local quand les coordonnées sont connues,
// géocodage Nominatim en secours sinon) — pur et testé pour les maths :
//   • vitesses par mode de locomotion (km/h, milieu urbain) ;
//   • [travelMinutes] = durée du trajet + 2 min de marge ;
//   • [departureMinutes] = heure de départ = début du RDV − trajet ;
//   • [haversineKm] = distance à vol d'oiseau entre deux coordonnées ;
//   • [parsePlaceFromNote] = extrait le lieu d'une note « 📍 … » ;
//   • [geocode] = coordonnées d'une adresse (Nominatim, best-effort, jamais d'exception).
// ============================================================================

import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../log.dart';

/// Vitesse moyenne (km/h) par mode de locomotion, en ville.
const Map<String, double> travelSpeedsKmh = {
  'walk': 5, // à pied
  'rollers': 12, // rollers / trottinette manuelle
  'bike': 15, // vélo
  'edpm': 20, // trottinette électrique / EDPM
  'car': 35, // voiture (ville)
  'other': 8, // autre (métro/bus estimé)
};

/// Libellés FR des modes (clé = code stocké).
const Map<String, String> travelModeLabels = {
  'walk': '🚶 À pied',
  'rollers': '🛼 Rollers',
  'bike': '🚲 Vélo',
  'edpm': '🛴 EDPM (trottinette élec.)',
  'car': '🚗 Voiture',
  'other': '🚇 Autre (transport)',
};

/// Durée du trajet en minutes pour [km] à [mode], + 2 min de marge (feux, stationnement…).
int travelMinutes(double km, String mode) {
  final speed = travelSpeedsKmh[mode] ?? travelSpeedsKmh['other']!;
  if (km <= 0) return 0;
  return (km / speed * 60).ceil() + 2;
}

/// Heure de départ (minutes depuis minuit) pour arriver à [startMinutes] avec [km] à [mode].
int departureMinutes(int startMinutes, double km, String mode) =>
    (startMinutes - travelMinutes(km, mode)).clamp(0, 24 * 60 - 1);

/// Distance à vol d'oiseau (km) entre deux coordonnées (formule de Haversine). Pure.
double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * pi / 180;
  final dLng = (lng2 - lng1) * pi / 180;
  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(lat1 * pi / 180) * cos(lat2 * pi / 180) * sin(dLng / 2) * sin(dLng / 2);
  return r * 2 * atan2(sqrt(a), sqrt(1 - a));
}

/// Extrait le lieu d'une note « 📍 12 rue de la Paix, Paris » → « 12 rue de la Paix, Paris ». Pure.
String? parsePlaceFromNote(String note) {
  const pin = '📍';
  final t = note.trimLeft();
  if (!t.startsWith(pin)) return null;
  final line = t.substring(pin.length).split('\n').first.trim();
  return line.isEmpty ? null : line;
}

/// Géocode une adresse (Nominatim, 1 req/s max). Retourne (lat, lng) ou null.
/// Best-effort : jamais d'exception (offline → null).
Future<({double lat, double lng})?> geocode(String query) async {
  try {
    final q = query.trim();
    if (q.isEmpty) return null;
    final r = await http
        .get(
          Uri.parse('https://nominatim.openstreetmap.org/search?format=json&limit=1&q=${Uri.encodeComponent(q)}'),
          headers: {'User-Agent': 'Kdenza/2.7 (local-first planner)'},
        )
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) return null;
    final l = jsonDecode(r.body);
    if (l is! List || l.isEmpty) return null;
    final m = l.first;
    if (m is! Map) return null;
    final lat = double.tryParse(m['lat']?.toString() ?? '');
    final lng = double.tryParse(m['lon']?.toString() ?? '');
    if (lat == null || lng == null) return null;
    return (lat: lat, lng: lng);
  } catch (e) {
    log.warn('geo.geocode', e);
    return null;
  }
}
