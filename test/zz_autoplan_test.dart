import 'package:agenda_libre/autoplan.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Auto-planification : les éléments de l'inbox partent dans les trous libres.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  test('autoScheduleInbox : 2 éléments -> 2 événements dans des trous libres, inbox vidée', () async {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    // occupe 9h-10h aujourd'hui
    await store.addEvent(PlannerEvent(
      id: 'busy1', title: 'Réunion', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60,
    ));
    await store.addInboxItem('rapport 1h');
    await store.addInboxItem('sport 30 min');
    expect(store.inbox.length, 2);
    final n = await autoScheduleInbox();
    expect(n, 2);
    expect(store.inbox, isEmpty);
    final evs = store.events.where((e) => e.title == 'rapport 1h' || e.title == 'sport 30 min').toList();
    expect(evs.length, 2);
    final rapport = evs.firstWhere((e) => e.title == 'rapport 1h');
    final sport = evs.firstWhere((e) => e.title == 'sport 30 min');
    expect(rapport.endMinutes! - rapport.startMinutes!, 60); // durée lue dans le texte
    expect(sport.endMinutes! - sport.startMinutes!, 30);
    // pas de chevauchement avec la réunion 9h-10h
    for (final e in evs) {
      final overlap = e.date == day && e.startMinutes! < 10 * 60 && e.endMinutes! > 9 * 60; // même jour uniquement
      expect(overlap, isFalse, reason: '${e.title} ne doit pas chevaucher 9h-10h');
    }
  });

  test('autoScheduleInbox : inbox vide -> 0, aucune erreur', () async {
    expect(await autoScheduleInbox(), 0);
  });

  test('autoScheduleInbox : grille pleine -> l\'élément reste dans l\'inbox', () async {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    // bloque toute la journée 8h-24h (grille complète)
    await store.addEvent(PlannerEvent(
      id: 'full', title: 'Journée pleine', date: day, startMinutes: 8 * 60, endMinutes: 24 * 60,
    ));
    await store.addInboxItem('quelque chose');
    final n = await autoScheduleInbox(daysAhead: 1);
    expect(n, 0);
    expect(store.inbox.length, 1, reason: 'pas de trou -> l\'élément reste dans l\'inbox');
  });
}
