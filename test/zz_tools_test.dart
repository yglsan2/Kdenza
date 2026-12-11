import 'package:agenda_libre/assistant/tools.dart';
import 'package:agenda_libre/autoplan.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Couche outils assistant (readEvents / findFreeTime / createEvent) +
/// auto-planification en deux temps (propose sans mutation, puis apply après
/// confirmation) — structure inspirée des serveurs MCP (get_events /
/// find_free_time / create_event avec elicitation).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  test('readEvents déplie les récurrences en occurrences réelles', () async {
    await store.ready;
    final monday = DateTime(2026, 12, 14); // lundi
    await store.addEvent(PlannerEvent(
      id: 'rec1',
      title: 'Standup',
      date: monday,
      startMinutes: 9 * 60,
      endMinutes: 9 * 60 + 15,
      recurrence: const Recurrence(freq: RecurrenceFreq.weekly, weekdays: [1]),
    ));
    // sur 3 semaines : 3 occurrences (14, 21, 28 décembre)
    final evs = readEvents(from: monday, to: monday.add(const Duration(days: 20)));
    expect(evs.where((e) => e.id == 'rec1').length, 3);
    expect(evs.first.date, DateTime(2026, 12, 14));
    expect(evs.last.date, DateTime(2026, 12, 28));
  });

  test('findFreeTime évite un rendez-vous récurrent (pas planifié par-dessus)', () async {
    await store.ready;
    final monday = DateTime(2026, 12, 14);
    await store.addEvent(PlannerEvent(
      id: 'rec2',
      title: 'Réunion hebdo',
      date: monday,
      startMinutes: 9 * 60,
      endMinutes: 10 * 60,
      recurrence: const Recurrence(freq: RecurrenceFreq.weekly, weekdays: [1]),
    ));
    // lundi 14/12 à 8h, durée 60 min : le premier trou est 8h-9h (avant la réunion), PAS 9h-10h
    final slots = findFreeTime(durationMinutes: 60, daysAhead: 1, from: DateTime(2026, 12, 14, 8, 0));
    expect(slots, isNotEmpty);
    expect(slots.first.day, monday);
    expect(slots.first.startMinutes, 8 * 60);
    expect(slots.first.endMinutes, 9 * 60);
  });

  test('createEvent sanitize + persiste, sans exception', () async {
    await store.ready;
    final ev = await createEvent(PlannerEvent(
      id: 't1',
      title: 'Test',
      date: DateTime(2026, 12, 15),
      startMinutes: 9 * 60 + 7, // sera aimanté à la grille
      endMinutes: 9 * 60 + 37,
    ));
    expect(ev, isNotNull);
    expect(store.events.any((e) => e.id == 't1'), isTrue);
    expect(ev!.startMinutes! % store.settings.snapMinutes, 0);
  });

  test('proposeInboxPlacements ne modifie RIEN (inbox et événements inchangés)', () async {
    await store.ready;
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    // occupe 9h-10h aujourd'hui
    await store.addEvent(PlannerEvent(id: 'busy', title: 'Occupé', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60));
    await store.addInboxItem('rapport 1h');
    await store.addInboxItem('sport 30 min');
    final proposals = proposeInboxPlacements();
    expect(proposals.length, 2);
    // aucune mutation pendant la proposition
    expect(store.inbox.length, 2);
    expect(store.events.where((e) => e.id != 'busy'), isEmpty);
    // les 2 propositions ne se chevauchent pas et évitent 9h-10h
    final a = proposals[0].event, b = proposals[1].event;
    expect(a.startMinutes! < 9 * 60 || a.startMinutes! >= 10 * 60, isTrue);
    final overlap = a.startMinutes! < b.endMinutes! && b.startMinutes! < a.endMinutes!;
    expect(overlap, isFalse);
  });

  test('applyInboxPlacements applique seulement les propositions validées', () async {
    await store.ready;
    await store.addInboxItem('rapport 1h');
    await store.addInboxItem('sport 30 min');
    final proposals = proposeInboxPlacements();
    expect(proposals.length, 2);
    // on ne valide que le premier
    final n = await applyInboxPlacements([proposals.first]);
    expect(n, 1);
    expect(store.inbox.length, 1); // l'autre reste dans l'inbox
    expect(store.events.length, 1);
    // annulation (liste vide) = aucune action
    expect(await applyInboxPlacements(const []), 0);
    expect(store.events.length, 1);
  });

  test('autoScheduleInbox (compat) propose + applique d’un coup', () async {
    await store.ready;
    await store.addInboxItem('rapport 1h');
    final n = await autoScheduleInbox();
    expect(n, 1);
    expect(store.inbox, isEmpty);
    expect(store.events.length, 1);
  });
}
