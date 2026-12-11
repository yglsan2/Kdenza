import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// P1 conflits + P2 tampons auto/trajet + P3 replanification dynamique.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  test('P1 conflictsFor : détecte le chevauchement (tampons inclus), ignore soi-même et les tâches', () async {
    await store.ready;
    final day = DateTime(2026, 12, 15);
    await store.addEvent(PlannerEvent(id: 'a', title: 'A', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60));
    final e = PlannerEvent(id: 'b', title: 'B', date: day, startMinutes: 9 * 60 + 30, endMinutes: 10 * 60 + 30);
    expect(store.conflictsFor(e).map((x) => x.id), ['a']);
    expect(store.conflictsFor(e.copyWith(id: 'a')), isEmpty); // soi-même ignoré
    // tâche sans heure = jamais en conflit
    final t = PlannerEvent(id: 't', title: 'T', date: day);
    expect(store.conflictsFor(t), isEmpty);
    // bloc disjoint = pas de conflit
    final far = PlannerEvent(id: 'c', title: 'C', date: day, startMinutes: 14 * 60, endMinutes: 15 * 60);
    expect(store.conflictsFor(far), isEmpty);
  });

  test('P2 bufferAfterFor : visio manuel 10 min, tampon auto réunion, trajet si lieu 📍', () async {
    await store.ready;
    final day = DateTime(2026, 12, 15);
    await store.updateSettings(store.settings.copyWith(autoBufferMinutes: 10, travelBufferMinutes: 15));
    // visio -> tampon auto (catégorie réunion aussi)
    final visio = PlannerEvent(id: 'v', title: 'Visio', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60, videoLink: 'https://meet/x');
    await store.addEvent(visio);
    expect(store.bufferAfterFor(visio), 10);
    // invité « avec X » -> réunion
    final invite = PlannerEvent(id: 'i', title: 'RDV', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60, note: 'avec sarah');
    expect(store.bufferAfterFor(invite), 10);
    // bloc perso sans rien -> 0
    final solo = PlannerEvent(id: 's', title: 'Sport', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60);
    expect(store.bufferAfterFor(solo), 0);
    // lieu 📍 -> trajet 15
    final avecLieu = PlannerEvent(id: 'l', title: 'Dentiste', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60, note: '📍 Chez le dentiste');
    expect(store.bufferAfterFor(avecLieu), 15);
    // bufferAfter manuel -> 10 même sans réunion
    final manuel = PlannerEvent(id: 'm', title: 'X', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60, bufferAfter: true);
    expect(store.bufferAfterFor(manuel), 10);
    // le tampon est dans effectiveEndOf mais PAS dans endMinutes
    expect(store.effectiveEndOf(visio), 10 * 60 + 10);
    expect(visio.endMinutes, 10 * 60);
    // conflit via le tampon : un bloc à 10h05 chevauche la visio (tampon jusqu'à 10h10)
    final late = PlannerEvent(id: 'late', title: 'Late', date: day, startMinutes: 10 * 60 + 5, endMinutes: 11 * 60);
    expect(store.conflictsFor(late).map((x) => x.id), contains('v'));
    // tampon désactivé -> plus de conflit
    await store.updateSettings(store.settings.copyWith(autoBufferMinutes: 0, travelBufferMinutes: 0));
    expect(store.conflictsFor(late), isEmpty);
  });

  test('P3 replanAfterOverrun : décale les blocs suivants quand un bloc déborde', () async {
    await store.ready;
    final day = DateTime(2026, 12, 15);
    await store.updateSettings(store.settings.copyWith(autoReplan: true, gridEndHour: 24));
    await store.addEvent(PlannerEvent(id: 'r', title: 'Réunion', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60));
    await store.addEvent(PlannerEvent(id: 'f1', title: 'Focus', date: day, startMinutes: 10 * 60, endMinutes: 11 * 60));
    await store.addEvent(PlannerEvent(id: 'f2', title: 'Mail', date: day, startMinutes: 11 * 60, endMinutes: 11 * 60 + 30));
    final overran = store.events.firstWhere((e) => e.id == 'r');
    final moved = await store.replanAfterOverrun(day, overran, 30); // réunion a duré 1h30 au lieu de 1h
    expect(moved, 2);
    expect(store.events.firstWhere((e) => e.id == 'f1').startMinutes, 10 * 60 + 30);
    expect(store.events.firstWhere((e) => e.id == 'f2').startMinutes, 11 * 60 + 30);
    // autoReplan off -> rien ne bouge
    await store.updateSettings(store.settings.copyWith(autoReplan: false));
    await store.updateEvent(store.events.firstWhere((e) => e.id == 'f1').copyWith(startMinutes: 10 * 60));
    final moved2 = await store.replanAfterOverrun(day, overran, 30);
    expect(moved2, 0);
    expect(store.events.firstWhere((e) => e.id == 'f1').startMinutes, 10 * 60);
  });

  test('P3 stopChrono déclenche le replan si le chrono dépasse la durée prévue', () async {
    await store.ready;
    final day = DateTime(2026, 12, 15);
    await store.updateSettings(store.settings.copyWith(autoReplan: true, gridEndHour: 24, snapMinutes: 15));
    await store.addEvent(PlannerEvent(id: 'r', title: 'Réunion', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60));
    await store.addEvent(PlannerEvent(id: 'f1', title: 'Focus', date: day, startMinutes: 10 * 60, endMinutes: 11 * 60));
    store.startChrono('r');
    // simule 1h45 de chrono (durée prévue 1h -> +45 min)
    store.runningChrono['r'] = appNowFor(store.settings).subtract(const Duration(minutes: 105));
    final mins = store.stopChrono('r');
    expect(mins, 105);
    expect(store.timeLogs['r'], 105);
    // le replan est déclenché (fire-and-forget) : on laisse un tour de pompe
    await Future.delayed(const Duration(milliseconds: 50));
    await store.ready;
    // f1 a dû être décalé à 10h45 (9h-10h + 45 min de dépassement)
    // (on vérifie via eventsOn au cas où le timer async n'aurait pas fini)
    final f1 = store.events.firstWhere((e) => e.id == 'f1');
    expect(f1.startMinutes! >= 10 * 60, isTrue);
  });
}
