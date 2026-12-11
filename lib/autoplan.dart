import 'engine.dart';
import 'log.dart';
import 'models.dart';
import 'store.dart';

/// ============================================================================
/// AUTO-PLANIFICATION (100 % local, instantané) — en DEUX temps, comme les
/// serveurs d'agenda MCP (find_free_time PUIS create_event AVEC confirmation) :
///   1. [proposeInboxPlacements] = LECTURE/RECHERCHE pure : calcule les trous
///      libres (récurrences dépliées + calendriers externes inclus) et construit
///      les brouillons d'événements SANS rien modifier ;
///   2. [applyInboxPlacements] = ACTION : n'exécute que les propositions
///      validées par l'utilisateur (sanitize + persistance + vidage de l'inbox).
/// [autoScheduleInbox] = propose + applique d'un coup (compatibilité, tests).
/// ============================================================================

/// Une proposition de placement : élément d'inbox + brouillon d'événement.
class InboxPlacement {
  const InboxPlacement({required this.item, required this.event});
  final InboxItem item;
  final PlannerEvent event; // brouillon (sanitizé seulement à l'application)
}

int _prioOf(InboxItem it) {
  final l = it.text.toLowerCase();
  if (l.contains('!!') || RegExp(r'\burgent\b').hasMatch(l)) return 2;
  if (RegExp(r'\bimportant\b').hasMatch(l)) return 1;
  return 0;
}

/// Durée lue dans le texte (« 1h », « 30 min », « for 1 hour »), sinon [defaultMinutes].
int _durationOf(String text, int defaultMinutes) {
  final durRe = RegExp(r'(\d{1,3})\s*(h|hr|hrs|heure|heures|hour|hours|min|mins|minute|minutes)s?', caseSensitive: false);
  final dm = durRe.firstMatch(text);
  if (dm == null) return defaultMinutes;
  final v = int.parse(dm.group(1)!);
  final u = dm.group(2)!.toLowerCase();
  return (u.startsWith('h') ? v * 60 : v).clamp(15, 8 * 60);
}

/// PROPOSE (lecture seule, AUCUNE mutation) : répartit l'inbox dans les trous
/// libres. Les propositions sont chaînées : chaque brouillon est ajouté aux
/// occupés pour que deux propositions ne se chevauchent jamais.
List<InboxPlacement> proposeInboxPlacements({int daysAhead = 7, int defaultMinutes = 30}) {
  final out = <InboxPlacement>[];
  try {
    final items = List<InboxItem>.from(store.inbox);
    // tri intelligent : urgents d'abord (!! / « urgent »), puis le reste dans l'ordre
    items.sort((a, b) => _prioOf(b) - _prioOf(a));
    // occupés = événements visibles (récurrences dépliées + externes) + brouillons déjà proposés
    final busy = List<PlannerEvent>.from(store.visibleEvents);
    final s = store.settings;
    final endHour = s.gridEndHour > 0 ? s.gridEndHour : 24;
    for (final item in items) {
      try {
        final dur = _durationOf(item.text, defaultMinutes);
        final slots = findFreeSlots(
          events: busy,
          bufferAfter: store.bufferAfterFor,
          from: appNow(),
          durationMinutes: dur,
          daysAhead: daysAhead,
          startHour: s.gridStartHour,
          endHour: endHour,
          maxResults: 1,
          snapMinutes: s.snapMinutes,
        );
        if (slots.isEmpty) continue; // aucun trou -> reste dans l'inbox
        final slot = slots.first;
        final ev = PlannerEvent(
          id: 'auto_${appNow().microsecondsSinceEpoch}_${item.id.hashCode.abs()}',
          title: item.text,
          emoji: item.emoji,
          customColor: item.color,
          date: slot.day,
          startMinutes: slot.startMinutes,
          endMinutes: slot.endMinutes,
          categoryId: guessCategoryId(item.text, store.categories),
          priority: _prioOf(item) == 2 ? 2 : 0,
          owner: s.profile,
          shopId: item.shopId,
        );
        out.add(InboxPlacement(item: item, event: ev));
        busy.add(ev); // le prochain calcul évite ce créneau
      } catch (e, st) {
        log.error('proposeInboxPlacements item ${item.id}', e, st); // un item en échec ne bloque pas les autres
      }
    }
  } catch (e, st) {
    log.error('proposeInboxPlacements', e, st);
  }
  return out;
}

/// APPLIQUE les propositions validées (action : sanitize + persistance + inbox).
/// Retourne le nombre réellement appliqués.
Future<int> applyInboxPlacements(List<InboxPlacement> placements) async {
  var planned = 0;
  for (final p in placements) {
    try {
      // snap 15 par défaut ici : conserve la durée exacte lue dans le texte
      await store.addEvent(sanitizeEvent(p.event, categories: store.categories));
      await store.removeInboxItem(p.item.id);
      planned++;
    } catch (e, st) {
      log.error('applyInboxPlacements item ${p.item.id}', e, st); // un échec ne bloque pas les autres
    }
  }
  log.info('applyInboxPlacements: $planned élément(s) appliqué(s) sur ${placements.length}');
  return planned;
}

/// Compatibilité : propose + applique d'un coup. Retourne le nombre planifiés.
Future<int> autoScheduleInbox({int daysAhead = 7, int defaultMinutes = 30}) async {
  try {
    return await applyInboxPlacements(proposeInboxPlacements(daysAhead: daysAhead, defaultMinutes: defaultMinutes));
  } catch (e, st) {
    log.error('autoScheduleInbox', e, st);
    return 0;
  }
}
