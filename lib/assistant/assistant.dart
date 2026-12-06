import '../models.dart';
import '../store.dart';
import 'ai_client.dart';
import 'parser.dart';

/// ============================================================================
/// COUCHE ASSISTANT — niveau 2 : ORCHESTRATEUR.
///
/// Stratégie (hybride, "jamais payant, jamais bloquant") :
///   1. `parser.dart` (100 % local) essaie d'abord, toujours, instantanément ;
///   2. si une partie n'est pas comprise localement ET que l'IA est disponible
///      (activée + quota restant + pas de 429), `ai_client.dart` parse en JSON ;
///   3. tout est re-nettoyé par le sanitizer Dart et enregistré.
///
/// L'IA ne décide jamais du planning : les créneaux, la planification auto et
/// la réorganisation restent dans `engine.dart` / `store.dart` (100 % local).
/// ============================================================================

/// Parse une saisie (éventuellement multi-tâches) et enregistre les événements.
/// Retourne la liste créée. Fonctionne intégralement hors ligne.
Future<List<PlannerEvent>> parseAndAdd(String input) async {
  final out = <PlannerEvent>[];
  try {
    final parts = splitMulti(input);
    if (parts.length <= 1) {
      final ev = parseLocal(input);
      if (ev != null) {
        out.add(ev);
        await store.addEvent(ev);
      } else if (aiAvailableNow()) {
        // secours IA (tier gratuit, quota limité) pour une phrase floue
        final aiEvents = await aiParse(input);
        for (final e in aiEvents) {
          out.add(e);
          await store.addEvent(e);
        }
      }
      return out;
    }
    // multi-tâches : chaque partie en local d'abord
    for (final p in parts) {
      final ev = parseLocal(p);
      if (ev != null) {
        out.add(ev);
        await store.addEvent(ev);
      } else if (aiAvailableNow()) {
        final aiEvents = await aiParse(p);
        for (final e in aiEvents) {
          out.add(e);
          await store.addEvent(e);
        }
      }
    }
    return out;
  } catch (_) {
    return out; // jamais de crash
  }
}
