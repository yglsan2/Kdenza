import '../engine.dart';
import '../log.dart';
import '../models.dart';
import '../store.dart';

/// ============================================================================
/// COUCHE OUTILS ASSISTANT — séparation LECTURE / RECHERCHE / ACTION,
/// inspirée de la structure des serveurs MCP d'agenda (get_events,
/// find_free_time, create_event) :
///   - [readEvents]   : ce qui est déjà planifié (occurrences réelles) ;
///   - [findFreeTime] : les trous libres de la grille ;
///   - [createEvent]  : la SEULE action d'écriture (sanitize + persistance).
/// Utilisée par le parseur NL, l'auto-planification et (si activée) l'IA.
/// L'IA ne décide jamais du placement : elle ne produit que du texte -> JSON,
/// et on analyse d'abord les trous libres avant toute proposition de placement.
/// ============================================================================

/// LECTURE : occurrences entre [from] et [to] (jours inclus), triées par date/heure.
/// Les événements récurrents sont DÉPLIÉS en dates réelles (jamais envoyés tels
/// quels, pour ne pas planifier par-dessus un rendez-vous hebdomadaire) et les
/// calendriers externes synchronisés (ICS live) sont inclus via visibleEvents.
List<PlannerEvent> readEvents({DateTime? from, DateTime? to}) {
  try {
    final f = from ?? DateTime(appNow().year, appNow().month, appNow().day);
    final t = to ?? f.add(const Duration(days: 7));
    return store.eventsBetween(f, t); // déplie les récurrences via occurrencesInRange
  } catch (e, st) {
    log.error('tools.readEvents', e, st);
    return const [];
  }
}

/// RECHERCHE : trous libres de la grille (récurrences dépliées + externes ICS inclus).
List<FreeSlot> findFreeTime({required int durationMinutes, int daysAhead = 7, int maxResults = 5, DateTime? from, int weekdaysMask = 0x7F}) {
  try {
    final s = store.settings;
    return findFreeSlots(
      events: store.visibleEvents,
      bufferAfter: store.bufferAfterFor,
      bufferBefore: store.bufferBeforeFor,
      weekdaysMask: weekdaysMask,
      from: from ?? appNow(),
      durationMinutes: durationMinutes.clamp(15, 8 * 60),
      daysAhead: daysAhead,
      startHour: s.gridStartHour,
      endHour: s.gridEndHour > 0 ? s.gridEndHour : 24,
      maxResults: maxResults,
      snapMinutes: s.snapMinutes,
    );
  } catch (e, st) {
    log.error('tools.findFreeTime', e, st);
    return const [];
  }
}

/// ACTION : crée l'événement (sanitize + persistance). Retourne l'événement
/// nettoyé, ou null en cas d'échec — jamais d'exception.
Future<PlannerEvent?> createEvent(PlannerEvent ev) async {
  try {
    final s = store.settings;
    final clean = sanitizeEvent(
      ev,
      categories: store.categories,
      snapMinutes: s.snapMinutes,
      gridStartHour: s.gridStartHour,
      gridEndHour: s.gridEndHour,
    );
    await store.addEvent(clean);
    return clean;
  } catch (e, st) {
    log.error('tools.createEvent', e, st);
    return null;
  }
}
