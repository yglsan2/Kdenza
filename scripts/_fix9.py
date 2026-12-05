import io

def edit(path, subs):
    raw = io.open(path, encoding='utf-8', newline='').read()
    nl = '\r\n' if '\r\n' in raw else '\n'
    s = raw.replace('\r\n', '\n')
    for old, new in subs:
        assert old in s, f"NOT FOUND in {path}: {old[:70]!r}"
        s = s.replace(old, new, 1)
    io.open(path, 'w', encoding='utf-8', newline='').write(s.replace('\n', nl))

# bug réel : nthWeekday doit aussi matcher le jour de semaine de la série
edit('lib/recurrence.dart', [(
    """      if (r.monthlyMode == MonthlyMode.dayOfMonth) {
        return d.day == r.monthDay;
      }
      // n-ième jour de semaine du mois, ex. 2e mardi
      final nth = nthWeekdayOfMonth(d);
      if (r.nth >= 0) return nth == r.nth;
      return nth == lastNthWeekdayOfMonth(d);""",
    """      if (r.monthlyMode == MonthlyMode.dayOfMonth) {
        return d.day == r.monthDay;
      }
      // n-ième jour de semaine du mois, ex. « 2e mardi » : même jour de
      // semaine que la série, et bon rang dans le mois
      if (d.weekday != s.weekday) return false;
      if (r.nth >= 0) return nthWeekdayOfMonth(d) == r.nth;
      final daysInMonth = DateTime(d.year, d.month + 1, 0).day;
      return d.day + 7 > daysInMonth; // dernier <jour de semaine> du mois""",
)])

# tests : attentes corrigées
edit('test/app_test.dart', [(
    """      final occ = occurrencesInRange(e, start, start.add(const Duration(days: 7)));
      expect(occ, containsAll([start, start.add(const Duration(days: 2)), start.add(const Duration(days: 7)), start.add(const Duration(days: 9))]));
      expect(occ.length, 4);""",
    """      final occ = occurrencesInRange(e, start, start.add(const Duration(days: 9)));
      expect(occ, [start, start.add(const Duration(days: 2)), start.add(const Duration(days: 7)), start.add(const Duration(days: 9))]);""",
), (
    """      await s.toggleDone('b');
      expect(s.eventsOn(DateTime(2026, 3, 2)).first.id, 'b'); // cochée en dernier""",
    """      await s.toggleDone('b');
      // la tâche cochée passe en dernier : 'a' (non cochée) d'abord
      expect(s.eventsOn(DateTime(2026, 3, 2)).first.id, 'a');
      expect(s.eventsOn(DateTime(2026, 3, 2)).last.id, 'b');""",
)])
print('ok')
