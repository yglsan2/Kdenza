// ============================================================================
// AUTO-SCHEDULING CONTINU (100 % local, pur et testé) :
//   • [learnPreferredHours] apprend les heures préférées par catégorie
//     (médiane des débuts de blocs passés) ;
//   • [scoreSlot] score un créneau pour une tâche (proximité préférence,
//     priorité haute = tôt, jour proche préféré) ;
//   • [planUnscheduledTasks] propose UN placement par tâche non planifiée,
//     sans jamais deux tâches sur le même créneau, en respectant la limite
//     de placements par jour et la protection des blocs focus (🎯).
// ============================================================================

import 'engine.dart';
import 'models.dart';

/// Heures préférées apprises : categoryId ('none' si sans catégorie) → heure médiane (minutes).
Map<String, int> learnPreferredHours(Iterable<PlannerEvent> past) {
  final byCat = <String, List<int>>{};
  for (final e in past) {
    if (e.isTask || e.startMinutes == null) continue;
    byCat.putIfAbsent(e.categoryId ?? 'none', () => []).add(e.startMinutes!);
  }
  final out = <String, int>{};
  byCat.forEach((k, v) {
    v.sort();
    out[k] = v[v.length ~/ 2]; // médiane
  });
  return out;
}

/// Score d'un créneau pour une tâche : plus le score est haut, mieux c'est.
int scoreSlot(
  FreeSlot s, {
  String? categoryId,
  int priority = 0,
  Map<String, int>? prefs,
  int dayOffset = 0,
}) {
  var score = 1000;
  final pref = prefs?[categoryId ?? 'none'];
  if (pref != null) score -= (s.startMinutes - pref).abs(); // proximité avec l'heure préférée
  if (priority >= 2) score += (24 * 60 - s.startMinutes) * 2; // urgent → tôt dans la journée
  score -= dayOffset * 30; // préférer les jours proches
  return score;
}

/// Un placement proposé : tâche + créneau choisi.
class AutoPlacement {
  const AutoPlacement({required this.task, required this.day, required this.startMinutes, required this.endMinutes});
  final PlannerEvent task;
  final DateTime day;
  final int startMinutes;
  final int endMinutes;
}

/// Vrai si le bloc est un bloc « focus » (catégorie focus/concentration ou emoji 🎯).
bool isFocusBlock(PlannerEvent e, List<Category> categories) {
  if (e.emoji == '🎯') return true;
  final c = categories.where((c) => c.id == e.categoryId).firstOrNull;
  if (c == null) return false;
  final n = c.name.toLowerCase();
  return n.contains('focus') || n.contains('concentration') || n.contains('deep work');
}

/// Propose un placement pour chaque tâche non planifiée.
/// - un seul placement par tâche ; jamais deux tâches sur le même créneau ;
/// - [maxPerDay] placements auto maximum par jour ;
/// - [protectFocus] : aucun placement ne chevauche un bloc focus.
List<AutoPlacement> planUnscheduledTasks({
  required List<PlannerEvent> tasks,
  required List<PlannerEvent> events,
  required List<Category> categories,
  required DateTime from,
  int horizonDays = 7,
  int slotMinutes = 30,
  int maxPerDay = 4,
  bool protectFocus = true,
  Map<String, int>? prefs,
  int startHour = 8,
  int endHour = 20,
  int snapMinutes = 30,
}) {
  final out = <AutoPlacement>[];
  final todo = tasks.where((t) => t.isTask && !t.done).toList();
  if (todo.isEmpty) return out;
  final focusBlocks = protectFocus
      ? events.where((e) => !e.isTask && isFocusBlock(e, categories)).toList()
      : const <PlannerEvent>[];
  // tous les créneaux libres de l'horizon
  final slots = findFreeSlots(
    events: events,
    from: from,
    durationMinutes: slotMinutes,
    daysAhead: horizonDays,
    startHour: startHour,
    endHour: endHour,
    maxResults: horizonDays * 48,
    snapMinutes: snapMinutes,
  );
  if (slots.isEmpty) return out;
  final used = <String>{};
  final perDay = <String, int>{};
  final firstDay = DateTime(from.year, from.month, from.day);
  // priorité haute d'abord, puis alphabétique
  final sorted = [...todo]
    ..sort((a, b) {
      final p = b.priority.compareTo(a.priority);
      return p != 0 ? p : a.title.compareTo(b.title);
    });
  for (final t in sorted) {
    FreeSlot? best;
    var bestScore = -1 << 30;
    for (final s in slots) {
      final dayKey = s.day.toIso8601String();
      if (used.contains('$dayKey|${s.startMinutes}')) continue;
      if ((perDay[dayKey] ?? 0) >= maxPerDay) continue;
      if (focusBlocks.isNotEmpty) {
        final clash = focusBlocks.any((f) =>
            f.date == s.day && f.startMinutes != null && f.startMinutes! < s.endMinutes && (f.endMinutes ?? f.startMinutes! + 30) > s.startMinutes);
        if (clash) continue;
      }
      final dayOffset = s.day.difference(firstDay).inDays;
      final sc = scoreSlot(s, categoryId: t.categoryId, priority: t.priority, prefs: prefs, dayOffset: dayOffset);
      if (sc > bestScore) {
        bestScore = sc;
        best = s;
      }
    }
    if (best != null) {
      out.add(AutoPlacement(task: t, day: best.day, startMinutes: best.startMinutes, endMinutes: best.endMinutes));
      final dayKey = best.day.toIso8601String();
      used.add('$dayKey|${best.startMinutes}');
      perDay[dayKey] = (perDay[dayKey] ?? 0) + 1;
    }
  }
  return out;
}
