import '../integrations/links.dart';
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
/// Attache un lien détecté dans la saisie à l'événement créé : titre auto
/// (GitHub/Linear/Jira…), emoji du service, URL en note, lien visio reconnu.
PlannerEvent _attachLink(PlannerEvent ev, String input) {
  final link = detectLink(input);
  if (link == null) return ev;
  var e = ev;
  if (link.isVideo) {
    e = e.copyWith(videoLink: link.url);
  }
  if (e.emoji == null) e = e.copyWith(emoji: link.emoji);
  if (!e.note.contains(link.url)) {
    e = e.copyWith(note: e.note.isEmpty ? link.url : '${e.note}\n${link.url}');
  }
  if (e.title.trim().isEmpty || e.title == input.trim()) {
    final t = titleFromUrl(link.url);
    if (t != null) e = e.copyWith(title: t);
  }
  return e;
}

Future<List<PlannerEvent>> parseAndAdd(String input) async {
  final out = <PlannerEvent>[];
  try {
    final parts = splitMulti(input);
    if (parts.length <= 1) {
      var ev = parseLocal(input);
      if (ev != null) {
        ev = _attachLink(ev, input);
        out.add(ev);
        await store.addEvent(ev);
      } else if (detectLink(input) != null) {
        // URL seule (ticket GitHub/Linear/Jira, lien visio…) → tâche avec le
        // titre extrait de l'URL, sans attendre l'IA (100 % local, instantané)
        final link = detectLink(input)!;
        final today = DateTime(appNow().year, appNow().month, appNow().day);
        final ev = PlannerEvent(
          id: 'link-${link.url.hashCode.abs()}',
          title: titleFromUrl(link.url) ?? '${link.emoji} ${link.label}',
          date: today,
          note: link.url,
          emoji: link.emoji,
          videoLink: link.isVideo ? link.url : null,
        );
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
