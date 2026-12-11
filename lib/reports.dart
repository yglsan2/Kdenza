import 'engine.dart';
import 'models.dart';
import 'store.dart';

/// ============================================================================
/// RAPPORT HEBDOMADAIRE (100 % local) : planifié vs réellement chronométré,
/// réunions vs focus, accomplissement des tâches, par catégorie.
/// Données : événements de la semaine (récurrences dépliées) + timeLogs (chrono).
/// ============================================================================

class WeekReport {
  const WeekReport({
    required this.weekStart,
    required this.plannedMinutes,
    required this.trackedMinutes,
    required this.meetingMinutes,
    required this.focusMinutes,
    required this.meetingsCount,
    required this.tasksDone,
    required this.tasksTotal,
    required this.plannedByCategory,
    required this.trackedByCategory,
  });

  final DateTime weekStart;
  final int plannedMinutes; // minutes de blocs horaires planifiés
  final int trackedMinutes; // minutes réellement chronométrées (timeLogs)
  final int meetingMinutes; // minutes de réunions (visio / invité / catégorie réunion)
  final int focusMinutes; // minutes de blocs hors réunions
  final int meetingsCount;
  final int tasksDone;
  final int tasksTotal;
  final Map<String, int> plannedByCategory; // categoryId -> minutes planifiées
  final Map<String, int> trackedByCategory; // categoryId -> minutes chronométrées

  /// Taux de suivi : réel / planifié (1.0 = pile poil respecté).
  double get trackingRatio => plannedMinutes == 0 ? 0 : trackedMinutes / plannedMinutes;
}

/// Calcule le rapport de la semaine commençant à [weekStart] (lundi…).
WeekReport computeWeekReport(DateTime weekStart) {
  final s = store.settings;
  final start = startOfWeekFor(weekStart, s.startOfWeek);
  final end = start.add(const Duration(days: 6));
  final evs = store.eventsBetween(start, end);
  final timed = evs.where((e) => !e.isTask && e.startMinutes != null).toList();

  var planned = 0;
  var meetingMin = 0;
  var meetings = 0;
  final plannedByCat = <String, int>{};
  for (final e in timed) {
    final dur = (e.endMinutes ?? e.startMinutes! + 30) - e.startMinutes!;
    planned += dur;
    plannedByCat[e.categoryId ?? 'none'] = (plannedByCat[e.categoryId ?? 'none'] ?? 0) + dur;
    if (store.isMeetingLike(e)) {
      meetingMin += dur;
      meetings++;
    }
  }
  final focus = planned - meetingMin;

  final tasks = evs.where((e) => e.isTask).toList();
  final done = tasks.where((e) => e.done).length;

  // temps réel chronométré, rattaché à la catégorie de son événement
  final trackedByCat = <String, int>{};
  var tracked = 0;
  store.timeLogs.forEach((eventId, mins) {
    if (mins <= 0) return;
    tracked += mins;
    final ev = store.events.where((e) => e.id == eventId).firstOrNull;
    final cat = ev?.categoryId ?? 'none';
    trackedByCat[cat] = (trackedByCat[cat] ?? 0) + mins;
  });

  return WeekReport(
    weekStart: start,
    plannedMinutes: planned,
    trackedMinutes: tracked,
    meetingMinutes: meetingMin,
    focusMinutes: focus,
    meetingsCount: meetings,
    tasksDone: done,
    tasksTotal: tasks.length,
    plannedByCategory: plannedByCat,
    trackedByCategory: trackedByCat,
  );
}
