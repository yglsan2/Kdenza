import 'models.dart';
import 'recurrence.dart';

/// Moteur de « lecture de la journée », inspiré de l'ancien projet Ezenda :
/// prochain créneau, temps libre restant, charge de la journée, top tâches.
/// 100 % local et déterministe (aucun cloud).

/// Prochain événement horaire strictement après [now] (tous jours confondus).
PlannerEvent? nextTimedEventAfter(DateTime now, List<PlannerEvent> events) {
  final upcoming = events
      .where((e) => !e.isTask && e.startMinutes != null && e.endMinutes != null)
      .where((e) {
        final start = DateTime(e.date.year, e.date.month, e.date.day).add(Duration(minutes: e.startMinutes!));
        return start.isAfter(now);
      })
      .toList()
    ..sort((a, b) => a.startMinutes!.compareTo(b.startMinutes!) == 0
        ? a.date.compareTo(b.date)
        : a.startMinutes!.compareTo(b.startMinutes!));
  if (upcoming.isEmpty) return null;
  // tri par date complète
  upcoming.sort((a, b) {
    final da = DateTime(a.date.year, a.date.month, a.date.day).add(Duration(minutes: a.startMinutes!));
    final db = DateTime(b.date.year, b.date.month, b.date.day).add(Duration(minutes: b.startMinutes!));
    return da.compareTo(db);
  });
  return upcoming.first;
}

/// Minutes libres consécutives restantes aujourd'hui avant le prochain créneau
/// (0 si un créneau est en cours ou s'il n'y en a plus).
int freeMinutesUntilNext(DateTime now, List<PlannerEvent> todayEvents) {
  final today = DateTime(now.year, now.month, now.day);
  final nowMin = now.difference(today).inMinutes;
  final timed = todayEvents
      .where((e) => !e.isTask && e.startMinutes != null)
      .toList()
    ..sort((a, b) => a.startMinutes!.compareTo(b.startMinutes!));
  for (final e in timed) {
    if (e.startMinutes! > nowMin) return e.startMinutes! - nowMin;
  }
  // plus de créneau aujourd'hui : temps libre jusqu'à la fin de plage (minuit)
  return (24 * 60) - nowMin;
}

/// Bandeau de charge de la journée (heuristique locale).
enum DayLoadBand { low, medium, high }

class DayLoad {
  const DayLoad({
    required this.fixedMinutes,
    required this.eventCount,
    required this.largestGapMinutes,
    required this.isFragmented,
    required this.openTaskCount,
    required this.highPriorityCount,
    required this.band,
  });

  final int fixedMinutes; // temps occupé par les créneaux horaires
  final int eventCount;
  final int largestGapMinutes; // plus grand creux entre blocs (fenêtre « utile »)
  final bool isFragmented; // journée en dents de scie
  final int openTaskCount; // tâches non cochées
  final int highPriorityCount; // tâches ★
  final DayLoadBand band;

  int get transitionCount => eventCount > 1 ? eventCount - 1 : 0;
}

/// Charge d'une journée donnée, d'après les événements (créneaux) et tâches.
DayLoad computeDayLoad(DateTime day, List<PlannerEvent> events) {
  try {
    final startDay = DateTime(day.year, day.month, day.day);
    final endDay = startDay.add(const Duration(days: 1));
    final dayEvents = events.where((e) => occurrencesInRange(e, startDay, endDay).isNotEmpty).toList();

    // segments horaires fusionnés
    final segs = <List<int>>[];
    for (final e in dayEvents) {
      if (e.isTask || e.startMinutes == null || e.endMinutes == null) continue;
      final s = e.startMinutes!.clamp(0, 24 * 60);
      final en = e.endMinutes!.clamp(0, 24 * 60);
      if (en > s) segs.add([s, en]);
    }
    segs.sort((a, b) => a[0].compareTo(b[0]));
    final merged = <List<int>>[];
    for (final s in segs) {
      if (merged.isNotEmpty && s[0] <= merged.last[1]) {
        merged.last[1] = s[1] > merged.last[1] ? s[1] : merged.last[1];
      } else {
        merged.add([s[0], s[1]]);
      }
    }

    var fixed = 0;
    for (final m in merged) {
      fixed += m[1] - m[0];
    }
    final gaps = <int>[
      for (var i = 0; i < merged.length - 1; i++) merged[i + 1][0] - merged[i][1],
    ].where((g) => g > 0).toList();
    final largest = gaps.isEmpty ? 0 : gaps.reduce((a, b) => a > b ? a : b);
    final smallGaps = gaps.where((g) => g >= 5 && g < 30).length;
    final fragmented = (smallGaps >= 4 && largest < 45) ||
        (gaps.length >= 5 && largest < 40 && gaps.fold<int>(0, (a, g) => a + g) >= 90);

    final tasks = dayEvents.where((e) => e.isTask).toList();
    final open = tasks.where((t) => !t.done).length;
    final high = tasks.where((t) => !t.done && t.priority >= 2).length;

    // score de charge cognitive (heuristique Ezenda adaptée)
    var score = 0;
    score += (fixed / 30).floor().clamp(0, 10);
    score += (merged.length > 1 ? merged.length - 1 : 0) * 2;
    score += (open * 30 / 40).floor().clamp(0, 8);
    score += high * 2;
    if (fragmented) score += 4;
    final band = score <= 10 ? DayLoadBand.low : (score <= 20 ? DayLoadBand.medium : DayLoadBand.high);

    return DayLoad(
      fixedMinutes: fixed,
      eventCount: merged.length,
      largestGapMinutes: largest,
      isFragmented: fragmented,
      openTaskCount: open,
      highPriorityCount: high,
      band: band,
    );
  } catch (_) {
    return const DayLoad(
      fixedMinutes: 0, eventCount: 0, largestGapMinutes: 0,
      isFragmented: false, openTaskCount: 0, highPriorityCount: 0,
      band: DayLoadBand.low,
    );
  }
}

/// Top des tâches « maintenant » : non cochées d'abord, ★ d'abord,
/// puis tâches du jour, puis par date.
List<PlannerEvent> topTasksNow(List<PlannerEvent> allEvents, DateTime now, {int max = 5}) {
  final today = DateTime(now.year, now.month, now.day);
  final open = allEvents.where((e) => e.isTask && !e.done).toList();
  open.sort((a, b) {
    if (b.priority != a.priority) return b.priority.compareTo(a.priority);
    final aToday = a.date == today ? 0 : 1;
    final bToday = b.date == today ? 0 : 1;
    if (aToday != bToday) return aToday.compareTo(bToday);
    return a.date.compareTo(b.date);
  });
  return open.take(max).toList();
}
