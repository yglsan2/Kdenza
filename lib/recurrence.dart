import 'models.dart';

/// Liste des occurrences d'un événement dans [rangeStart]..[rangeEnd] inclus.
///
/// Implémentation simple et sûre : on balaie jour par jour depuis la date de
/// référence de l'événement jusqu'à la fin de la plage (bornée), en testant
/// chaque jour avec [matchesOn]. Évite toute boucle infinie.
List<DateTime> occurrencesInRange(PlannerEvent e, DateTime rangeStart, DateTime rangeEnd) {
  final out = <DateTime>[];
  final start = DateTime(e.date.year, e.date.month, e.date.day);
  final rangeBegin = DateTime(rangeStart.year, rangeStart.month, rangeStart.day);
  final rangeEndDay = DateTime(rangeEnd.year, rangeEnd.month, rangeEnd.day);
  if (rangeEndDay.isBefore(start)) return out;
  var count = 0;
  final endDate = e.recurrence.endDate;
  final maxCount = e.recurrence.count;
  for (var cursor = start; !cursor.isAfter(rangeEndDay); cursor = DateTime(cursor.year, cursor.month, cursor.day).add(const Duration(days: 1))) {
    if (endDate != null) {
      final end = DateTime(endDate.year, endDate.month, endDate.day);
      if (cursor.isAfter(end)) break;
    }
    if (maxCount != null && count >= maxCount) break;
    if (cursor.isBefore(rangeBegin)) continue;
    if (matchesOn(e.recurrence, start, cursor)) {
      out.add(cursor);
      count++;
    }
  }
  return out;
}

/// Vrai si [day] est une occurrence de la récurrence [r], la référence étant
/// [seriesStart] (date de l'événement).
bool matchesOn(Recurrence r, DateTime seriesStart, DateTime day) {
  final s = DateTime(seriesStart.year, seriesStart.month, seriesStart.day);
  final d = DateTime(day.year, day.month, day.day);
  if (d.isBefore(s)) return false;
  switch (r.freq) {
    case RecurrenceFreq.none:
      return d == s;
    case RecurrenceFreq.daily:
      return (d.difference(s).inDays) % r.interval == 0;
    case RecurrenceFreq.weekly:
      final weekStartS = _weekStart(s);
      final weekStartD = _weekStart(d);
      final weeks = weekStartD.difference(weekStartS).inDays ~/ 7;
      if (weeks % r.interval != 0) return false;
      return r.weekdays.isEmpty || r.weekdays.contains(d.weekday);
    case RecurrenceFreq.monthly:
      final months = (d.year - s.year) * 12 + (d.month - s.month);
      if (months % r.interval != 0) return false;
      if (r.monthlyMode == MonthlyMode.dayOfMonth) {
        return d.day == r.monthDay;
      }
      // n-ième jour de semaine du mois, ex. « 2e mardi » : même jour de
      // semaine que la série, et bon rang dans le mois
      if (d.weekday != s.weekday) return false;
      if (r.nth >= 0) return nthWeekdayOfMonth(d) == r.nth;
      final daysInMonth = DateTime(d.year, d.month + 1, 0).day;
      return d.day + 7 > daysInMonth; // dernier <jour de semaine> du mois
    case RecurrenceFreq.yearly:
      final years = d.year - s.year;
      return years % r.interval == 0 && d.month == s.month && d.day == s.day;
  }
  return false;
}

DateTime _weekStart(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - 1)); // lundi
}

/// 1er, 2e… occurrence du jour de semaine de [d] dans son mois.
int nthWeekdayOfMonth(DateTime d) {
  final first = DateTime(d.year, d.month, 1);
  final firstSameWeekday = first.add(Duration(days: (d.weekday - first.weekday) % 7));
  return (d.day - firstSameWeekday.day) ~/ 7 + 1;
}

/// Dernier n-ième (ex. « dernier vendredi » = -1).
int lastNthWeekdayOfMonth(DateTime d) {
  final nextMonth = DateTime(d.year, d.month + 1, 1);
  final lastSameWeekday = nextMonth.subtract(Duration(days: (nextMonth.weekday - d.weekday) % 7 + 1));
  // compte depuis la fin : dernier = 1 depuis la fin
  return -(((nextMonth.subtract(Duration(days: 1)).day - lastSameWeekday.day) ~/ 7) + 1);
}
