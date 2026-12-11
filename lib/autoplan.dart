import 'engine.dart';
import 'log.dart';
import 'models.dart';
import 'store.dart';

/// ============================================================================
/// AUTO-PLANIFICATION (100 % local, instantané).
/// Répartit chaque élément de la boîte de réception dans le premier trou libre
/// de la grille : durée lue dans le texte (« 1h », « 30 min », « for 1 hour »),
/// sinon 30 min par défaut. Les événements créés héritent de l'emoji/couleur/
/// magasin de l'élément d'inbox. Retourne le nombre d'éléments planifiés.
/// ============================================================================
Future<int> autoScheduleInbox({int daysAhead = 7, int defaultMinutes = 30}) async {
  var planned = 0;
  try {
    final items = List<InboxItem>.from(store.inbox);
    // tri intelligent : urgents d'abord (!! / « urgent »), puis le reste dans l'ordre
    int prioOf(InboxItem it) {
      final l = it.text.toLowerCase();
      if (l.contains('!!') || RegExp(r'\burgent\b').hasMatch(l)) return 2;
      if (RegExp(r'\bimportant\b').hasMatch(l)) return 1;
      return 0;
    }
    items.sort((a, b) => prioOf(b) - prioOf(a));
    for (final item in items) {
      try {
        final priority = prioOf(item);
        // durée depuis le texte, FR + EN
        final durRe = RegExp(r'(\d{1,3})\s*(h|hr|hrs|heure|heures|hour|hours|min|mins|minute|minutes)s?', caseSensitive: false);
        final dm = durRe.firstMatch(item.text);
        var dur = defaultMinutes;
        if (dm != null) {
          final v = int.parse(dm.group(1)!);
          final u = dm.group(2)!.toLowerCase();
          dur = (u.startsWith('h') ? v * 60 : v).clamp(15, 8 * 60);
        }
        final s = store.settings;
        final endHour = s.gridEndHour > 0 ? s.gridEndHour : 24;
        final slots = findFreeSlots(
          events: store.visibleEvents,
          from: appNow(),
          durationMinutes: dur,
          daysAhead: daysAhead,
          startHour: s.gridStartHour,
          endHour: endHour,
          maxResults: 1,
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
          owner: s.profile,
          shopId: item.shopId,
        );
        await store.addEvent(sanitizeEvent(ev, categories: store.categories));
        await store.removeInboxItem(item.id);
        planned++;
      } catch (e, st) {
        log.error('autoScheduleInbox item ${item.id}', e, st); // un item en échec ne bloque pas les autres
      }
    }
    log.info('autoScheduleInbox: $planned élément(s) planifié(s) sur ${items.length}');
  } catch (e, st) {
    log.error('autoScheduleInbox', e, st);
  }
  return planned;
}
