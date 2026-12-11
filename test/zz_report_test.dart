import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/reports.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  test('computeWeekReport : planifié, réunions vs focus, tâches, réel chronométré', () async {
    await store.ready;
    final monday = DateTime(2026, 12, 14);
    final catPro = store.categories.firstWhere((c) => c.name == 'Pro', orElse: () => store.categories.first);
    // 2h de réunion (visio) + 1h de focus, 2 tâches dont 1 faite
    await store.addEvent(PlannerEvent(id: 'm', title: 'Visio', date: monday, startMinutes: 9 * 60, endMinutes: 10 * 60, videoLink: 'https://meet/x', categoryId: catPro.id));
    await store.addEvent(PlannerEvent(id: 'f', title: 'Deep work', date: monday, startMinutes: 10 * 60, endMinutes: 11 * 60, categoryId: catPro.id));
    await store.addEvent(PlannerEvent(id: 't1', title: 'tâche 1', date: monday, done: true));
    await store.addEvent(PlannerEvent(id: 't2', title: 'tâche 2', date: monday));
    // chrono de 45 min sur le bloc focus
    store.timeLogs['f'] = 45;

    final r = computeWeekReport(monday);
    expect(r.plannedMinutes, 120); // 2h
    expect(r.meetingMinutes, 60);
    expect(r.meetingsCount, 1);
    expect(r.focusMinutes, 60);
    expect(r.tasksDone, 1);
    expect(r.tasksTotal, 2);
    expect(r.trackedMinutes, 45);
    expect(r.trackedByCategory[catPro.id], 45);
    expect(r.plannedByCategory[catPro.id], 120);
  });
}
