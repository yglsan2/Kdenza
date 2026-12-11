import 'models.dart';
import 'recurrence.dart';
import 'i18n.dart';

/// Moteur de « lecture de la journée », inspiré de une heuristique maison :
/// prochain créneau, temps libre restant, charge de la journée, top tâches.
/// 100 % local et déterministe (aucun cloud).

/// Les [count] prochains événements horaires strictement après [now]
/// (tous jours confondus, triés par date/heure de début) — utilisé par le
/// widget d'écran d'accueil (« 3 prochains blocs »). Pur et testable.
List<PlannerEvent> nextTimedEventsAfter(DateTime now, List<PlannerEvent> events, int count) {
  final upcoming = events
      .where((e) => !e.isTask && e.startMinutes != null)
      .where((e) {
    final start = DateTime(e.date.year, e.date.month, e.date.day).add(Duration(minutes: e.startMinutes!));
    return start.isAfter(now);
  })
      .toList()
    ..sort((a, b) {
      final da = DateTime(a.date.year, a.date.month, a.date.day).add(Duration(minutes: a.startMinutes!));
      final db = DateTime(b.date.year, b.date.month, b.date.day).add(Duration(minutes: b.startMinutes!));
      return da.compareTo(db);
    });
  return upcoming.take(count).toList();
}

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
    final endDay = addDays(startDay, 1);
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

    // score de charge cognitive (heuristique maison adaptée)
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

/// Créneau libre proposé (chercheur de disponibilités des planners modernes).
class FreeSlot {
  const FreeSlot(this.day, this.startMinutes, this.endMinutes);
  final DateTime day;
  final int startMinutes;
  final int endMinutes;
}

/// Cherche les prochains créneaux libres d'au moins [durationMinutes],
/// entre [startHour] h et [endHour] h, sur [daysAhead] jours à partir de [from].
/// 100 % local, O(n) sur les événements — instantané.
List<FreeSlot> findFreeSlots({
  required List<PlannerEvent> events,
  required DateTime from,
  required int durationMinutes,
  int daysAhead = 7,
  int startHour = 8,
  int endHour = 20,
  int maxResults = 5,
  int snapMinutes = 15, // alignement des créneaux sur la grille (défaut 15 min)
  int Function(PlannerEvent)? bufferAfter, // tampon d'occupation APRÈS le bloc (réunions, trajet…)
  int Function(PlannerEvent)? bufferBefore, // tampon d'occupation AVANT le bloc (prépa réunion)
  int weekdaysMask = 0x7F, // jours autorisés (bitmask : bit0 = lundi … bit6 = dimanche)
}) {
  try {
    final out = <FreeSlot>[];
    final first = DateTime(from.year, from.month, from.day);
    for (var d = 0; d < daysAhead && out.length < maxResults; d++) {
      final day = addDays(first, d);
      if (weekdaysMask & (1 << (day.weekday - 1)) == 0) continue; // jour non proposé (dispo)

      // bornes du jour : aujourd'hui → à partir de maintenant
      var dayStart = startHour * 60;
      if (d == 0) {
        final nowMin = from.hour * 60 + from.minute;
        final snap = snapMinutes > 0 ? snapMinutes : 15;
        dayStart = nowMin > dayStart ? ((nowMin / snap).ceil() * snap) : dayStart;
      }
      final dayEnd = endHour * 60;
      // segments occupés triés
      final busy = events
          .where((e) => !e.isTask && e.startMinutes != null && e.endMinutes != null)
          .where((e) => occurrencesInRange(e, day, day).isNotEmpty)
          .map((e) => [
                (e.startMinutes! - (bufferBefore?.call(e) ?? 0)).clamp(0, 24 * 60),
                (e.endMinutes! + (bufferAfter?.call(e) ?? 0)).clamp(0, 24 * 60),
              ])
          .where((s) => s[1] > s[0])
          .toList()
        ..sort((a, b) => a[0].compareTo(b[0]));
      // parcours des trous entre segments occupés (plusieurs créneaux par trou)
      var cursor = dayStart;
      void emit(int gapEnd) {
        while (gapEnd - cursor >= durationMinutes && out.length < maxResults) {
          out.add(FreeSlot(day, cursor, cursor + durationMinutes));
          cursor += durationMinutes;
        }
      }
      final snap = snapMinutes > 0 ? snapMinutes : 15;
      for (final b in busy) {
        emit(b[0]);
        if (out.length >= maxResults) return out;
        if (b[1] > cursor) cursor = ((b[1] / snap).ceil() * snap); // trou suivant aligné sur la grille
      }
      emit(dayEnd);
    }
    return out;
  } catch (_) {
    return const [];
  }
}

/// Devine la catégorie d'un texte d'après des mots-clés, en s'appuyant sur
/// les catégories existantes (Pro, Perso, Famille, Santé, Loisirs, Divers…).
/// Retourne null si rien ne colle. 100 % local.
String? guessCategoryId(String text, List<Category> categories) {
  String norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[àâä]'), 'a')
      .replaceAll(RegExp(r'[éèêë]'), 'e')
      .replaceAll(RegExp(r'[îï]'), 'i')
      .replaceAll(RegExp(r'[ôö]'), 'o')
      .replaceAll(RegExp(r'[ùûü]'), 'u')
      .replaceAll('ç', 'c');
  final lower = norm(text);
  final kw = <String, List<String>>{
    'pro': ['travail', 'client', 'dossier', 'revis', 'rapport', 'projet', 'code', 'reunion', 'appel', 'mail', 'admin', 'papiers', 'banque', 'compta', 'deep work', 'focus', 'bureau', 'presentation', 'livrable', 'developpement', 'dev ', 'work', 'meeting', 'call', 'email', 'report', 'deadline', 'standup', 'review', 'deploy', 'coding'],
    'perso': ['perso', 'course', 'menage', 'lessive', 'maison', 'jardinage', 'bricolage', 'shopping', 'acheter', 'groceries', 'clean', 'laundry', 'home', 'chore', 'errand'],
    'famille': ['famille', 'enfant', 'ecole', 'parent', 'anniversaire', 'family', 'kid', 'child', 'school', 'parent', 'birthday', 'mom', 'dad', 'mother', 'father'],
    'sante': ['sante', 'medecin', 'dentiste', 'pharmacie', 'sport', 'gym', 'yoga', 'kine', 'psy', 'therapie', 'vaccin', 'doctor', 'dentist', 'pharmacy', 'workout', 'run', 'running', 'therapy', 'vaccine', 'health'],
    'loisirs': ['loisir', 'film', 'serie', 'lecture', 'jeu', 'guitare', 'musique', 'cinema', 'restaurant', 'voyage', 'vacances', 'ami', 'soiree', 'fete', 'movie', 'series', 'reading', 'game', 'guitar', 'music', 'cinema', 'dinner', 'travel', 'vacation', 'party', 'concert', 'hobby'],
  };
  String? bestId;
  var bestScore = 0;
  for (final c in categories) {
    final cn = norm(c.name);
    final keys = kw[cn] ?? (cn.isNotEmpty ? [cn] : <String>[]);
    var score = 0;
    for (final k in keys) {
      if (k.isNotEmpty && lower.contains(k)) score += k.length;
    }
    if (score > bestScore) {
      bestScore = score;
      bestId = c.id;
    }
  }
  return bestId;
}

/// Sanitizer : normalise un événement (venant du parseur local OU de l'IA)
/// pour qu'il soit toujours cohérent avec la grille : heure aimantée, dans les
/// bornes de la journée, fin > début, catégorie devinée si manquante.
/// C'est le moteur Dart qui décide — jamais le modèle.
PlannerEvent sanitizeEvent(PlannerEvent e, {required List<Category> categories, int snapMinutes = 15, int gridStartHour = 8, int gridEndHour = 24}) {
  try {
    var title = e.title.trim();
    if (title.isEmpty) title = T('Nouvelle entrée');
    var start = e.startMinutes;
    var end = e.endMinutes;
    if (start != null) {
      // aimantation sur la grille
      start = snapMinutesOf(start, snapMinutes);
      final maxStart = (gridEndHour * 60) - snapMinutes;
      if (start > maxStart) start = maxStart;
      if (start < gridStartHour * 60) start = gridStartHour * 60;
      if (end == null || end <= start) end = start + snapMinutes; // durée min = un cran
      end = end.clamp(start + snapMinutes, gridEndHour * 60);
    }
    return e.copyWith(
      title: title,
      startMinutes: start,
      endMinutes: start != null ? end : null,
      categoryId: e.categoryId ?? guessCategoryId(title, categories),
    );
  } catch (_) {
    return e;
  }
}
