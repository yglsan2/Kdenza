import '../engine.dart';
import '../models.dart';
import '../emojis.dart';
import '../store.dart';
import '../i18n.dart';

/// ============================================================================
/// COUCHE ASSISTANT — niveau 1 : parseur LOCAL (100 % hors ligne, instantané).
///
/// Rôle strict : transformer du texte en PlannerEvent structuré.
/// Ne décide JAMAIS de créneau : c'est `engine.dart` (findFreeSlots, etc.).
/// ============================================================================

/// Normalise une chaîne : minuscules, sans accents.
String normText(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[àâä]'), 'a')
    .replaceAll(RegExp(r'[éèêë]'), 'e')
    .replaceAll(RegExp(r'[îï]'), 'i')
    .replaceAll(RegExp(r'[ôö]'), 'o')
    .replaceAll(RegExp(r'[ùûü]'), 'u')
    .replaceAll('ç', 'c');

/// Prochaine date (aujourd'hui incluse) correspondant au [weekday] (1=lundi..7=dimanche).
DateTime nextDateForWeekday(int weekday, DateTime from) {
  final today = DateTime(from.year, from.month, from.day);
  var diff = (weekday - today.weekday) % 7;
  if (diff < 0) diff += 7;
  return addDays(today, diff);
}

/// Parse LOCALEMENT une saisie en langage naturel → PlannerEvent (non encore
/// enregistré). Retourne null si rien d'exploitable.
/// Règles : jours (lun…dim, aujourd'hui, demain), heures (14h, 9h30, 14:30),
/// moments (matin=9h, midi, après-midi=15h, soir=19h, nuit=22h), durées
/// (« pendant 2 h », « 45 min »), plage (« 14h-16h30 »), priorité (urgent/!!),
/// catégorie (nom de catégorie ou mots-clés), intention « créneau pour X ».
PlannerEvent? parseLocal(String input) {
  try {
    var text = input.trim();
    if (text.isEmpty) return null;
    final now = appNow();

    var date = DateTime(now.year, now.month, now.day);
    final lower = normText(text);
    var pendingWeekdays = <int>[];

    // --- jour (FR + EN) ---
    final dayWords = <String, int>{
      'lun': 1, 'lundi': 1, 'mon': 1, 'monday': 1,
      'mar': 2, 'mardi': 2, 'tue': 2, 'tues': 2, 'tuesday': 2,
      'mer': 3, 'mercredi': 3, 'wed': 3, 'wednesday': 3,
      'jeu': 4, 'jeudi': 4, 'thu': 4, 'thur': 4, 'thurs': 4, 'thursday': 4,
      'ven': 5, 'vendredi': 5, 'fri': 5, 'friday': 5,
      'sam': 6, 'samedi': 6, 'sat': 6, 'saturday': 6,
      'dim': 7, 'dimanche': 7, 'sun': 7, 'sunday': 7,
    };
    // plage de jours « lundi au vendredi » / « monday to friday » (avant les jours seuls)
    final dayRangeRe = RegExp(r'(\w+)\s*(?:au|to|-)\s*(\w+)', caseSensitive: false);
    final rrm = dayRangeRe.firstMatch(text);
    int? wdOf(String w) {
      for (final e in dayWords.entries) {
        if (w.startsWith(e.key)) return e.value;
      }
      return null;
    }
    bool rangeHandled = false;
    if (rrm != null) {
      final a = wdOf(RegExp(r'\w+').firstMatch(rrm.group(1)!)?.group(0) ?? '');
      final b = wdOf(RegExp(r'\w+').firstMatch(rrm.group(2)!)?.group(0) ?? '');
      if (a != null && b != null) {
        date = nextDateForWeekday(a, now); // début de plage = prochain jour a
        pendingWeekdays = [for (var i = (a < b ? a : b); i <= (a < b ? b : a); i++) i];
        text = text.replaceFirst(rrm.group(0)!, '');
        rangeHandled = true;
      }
    }
    // « lundi+1 » / « friday+2 » → le jour de la semaine, +N semaines
    final plusRe = RegExp(r'(\w+)\+(\d{1,2})', caseSensitive: false);
    final prm = plusRe.firstMatch(text);
    var plusHandled = false;
    if (prm != null) {
      int? wd(String w) {
        for (final e in dayWords.entries) {
          if (w.startsWith(e.key)) return e.value;
        }
        return null;
      }
      final w = wd(RegExp(r'\w+').firstMatch(prm.group(1)!)?.group(0) ?? '');
      if (w != null) {
        date = addDays(nextDateForWeekday(w, now), 7 * int.parse(prm.group(2)!));
        text = text.replaceFirst(prm.group(0)!, '');
        plusHandled = true;
      }
    }
    if (!rangeHandled && !plusHandled)
    for (final e in dayWords.entries) {
      final re = RegExp('\\b${e.key}\\b');
      if (re.hasMatch(lower)) {
        date = nextDateForWeekday(e.value, now);
        text = text.replaceFirst(RegExp(e.key, caseSensitive: false), '');
        break;
      }
    }
    if (RegExp(r'\baujourd.?hui\b|\btoday\b').hasMatch(lower)) {
      text = text.replaceFirst(RegExp(r"aujourd.?hui|today", caseSensitive: false), '');
    } else if (RegExp(r'\bdemain\b|\btomorrow\b').hasMatch(lower)) {
      date = addDays(DateTime(now.year, now.month, now.day), 1);
      text = text.replaceFirst(RegExp(r'demain|tomorrow', caseSensitive: false), '');
    }
    // « dans X jours » / « in X days » (relatif)
    final dansJours = RegExp(r'\b(?:dans|in)\s*(\d{1,3})\s*(?:jour|day)', caseSensitive: false).firstMatch(lower);
    if (dansJours != null) {
      date = addDays(DateTime(now.year, now.month, now.day), int.parse(dansJours.group(1)!));
      text = text.replaceFirst(dansJours.group(0)!, '');
    }
    // « dans X semaines » / « in X weeks »
    final dansSem = RegExp(r'\b(?:dans|in)\s*(\d{1,2})\s*(?:semaine|week)', caseSensitive: false).firstMatch(lower);
    if (dansSem != null) {
      date = addDays(DateTime(now.year, now.month, now.day), 7 * int.parse(dansSem.group(1)!));
      text = text.replaceFirst(dansSem.group(0)!, '');
    }
    // « après-demain » / « day after tomorrow »
    if (RegExp(r'apres[- ]?demain|day after tomorrow').hasMatch(lower)) {
      date = addDays(DateTime(now.year, now.month, now.day), 2);
      text = text.replaceFirst(RegExp(r'apres[- ]?demain|day after tomorrow', caseSensitive: false), '');
    }
    // date ISO « 2026-12-25 » / « 25.12.2026 »
    final isoRe = RegExp(r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b|\b(\d{1,2})\.(\d{1,2})\.(\d{4})\b');
    final iso = isoRe.firstMatch(text);
    if (iso != null && date == DateTime(now.year, now.month, now.day)) {
      final y = iso.group(1) != null ? int.parse(iso.group(1)!) : int.parse(iso.group(6)!);
      final mo = iso.group(1) != null ? int.parse(iso.group(2)!) : int.parse(iso.group(4)!);
      final dd = iso.group(1) != null ? int.parse(iso.group(3)!) : int.parse(iso.group(5)!);
      if (mo >= 1 && mo <= 12 && dd >= 1 && dd <= 31) {
        date = DateTime(y, mo, dd);
        text = text.replaceFirst(iso.group(0)!, '');
      }
    }
    // « eow » / « fin de semaine » déjà géré ; « sow » (début de semaine = lundi), « eom » (fin de mois)
    if (RegExp(r'\bsow\b').hasMatch(lower) && date == DateTime(now.year, now.month, now.day)) {
      date = nextDateForWeekday(1, now);
      text = text.replaceFirst(RegExp(r'\bsow\b'), '');
    }
    if (RegExp(r'\beom\b').hasMatch(lower) && date == DateTime(now.year, now.month, now.day)) {
      date = DateTime(now.year, now.month + 1, 0); // dernier jour du mois
      text = text.replaceFirst(RegExp(r'\beom\b'), '');
    }
    // « le 15 » / « on the 15th » / « 15/12 » → jour du mois (ce mois-ci ou le suivant)
    if (date == DateTime(now.year, now.month, now.day)) {
      final md = RegExp(r'\b(?:le|on the)\s*(\d{1,2})(?:er|st|nd|rd|th)?\b|\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b', caseSensitive: false).firstMatch(lower);
      if (md != null) {
        int dayNum; int monthNum; int yearNum;
        if (md.group(1) != null) {
          dayNum = int.parse(md.group(1)!); monthNum = now.month; yearNum = now.year;
        } else {
          dayNum = int.parse(md.group(2)!); monthNum = int.parse(md.group(3)!);
          yearNum = md.group(4) != null ? int.parse(md.group(4)!) : now.year;
          if (yearNum < 100) yearNum += 2000;
        }
        if (dayNum >= 1 && dayNum <= 31 && monthNum >= 1 && monthNum <= 12) {
          var d = DateTime(yearNum, monthNum, dayNum);
          if (md.group(1) != null && d.isBefore(DateTime(now.year, now.month, now.day))) {
            d = DateTime(yearNum, monthNum + 1, dayNum); // « le 15 » passé → mois prochain
          }
          date = d;
          text = text.replaceFirst(md.group(0)!, '');
        }
      }
    }
    // « ce week-end » / « this weekend » → samedi de cette semaine (ou le prochain samedi)
    if (RegExp(r'week.?end').hasMatch(lower)) {
      date = nextDateForWeekday(6, now);
      text = text.replaceFirst(RegExp(r'ce\s*week.?end|this\s*week.?end|week.?end', caseSensitive: false), '');
    }
    // « semaine prochaine » / « next week » -> lundi de la semaine prochaine
    if (RegExp(r'semaine prochaine|next week').hasMatch(lower)) {
      date = nextDateForWeekday(1, now);
      if (date == DateTime(now.year, now.month, now.day)) date = addDays(date, 7); // si on est lundi
      text = text.replaceFirst(RegExp(r'semaine prochaine|next week', caseSensitive: false), '');
    }
    // « fin de semaine » / « end of week » -> vendredi
    if (RegExp(r'fin de semaine|end of week').hasMatch(lower)) {
      date = nextDateForWeekday(5, now);
      text = text.replaceFirst(RegExp(r'fin de semaine|end of week', caseSensitive: false), '');
    }
    // « lundi prochain » / « next monday » : strictement la semaine prochaine si on est ce jour-là
    if (RegExp(r'prochain|\bnext\b').hasMatch(lower) && date == DateTime(now.year, now.month, now.day)) {
      date = addDays(date, 7);
    }

    // --- heure ---
    int? start;
    int? end;
    // 1) d'abord la durée explicite « pendant 2h / 45 min » / « for 2 hours / 45 min » (pour ne pas la confondre avec une heure)
    int? durMin;
    // (la durée combinée « 2h30 » est cherchée APRÈS l'heure, pour ne pas la confondre avec une heure)
    final pendRe = RegExp(r'(?:pendant|durée de|pour|for|during|lasting)\s*(\d{1,3})\s*(h|hr|hrs|heure|heures|hour|hours|min|mins|minute|minutes)s?', caseSensitive: false);
    final pm = pendRe.firstMatch(text);
    if (pm != null) {
      final n = int.parse(pm.group(1)!);
      final unit = pm.group(2)!.toLowerCase();
      durMin = unit.startsWith('h') ? n * 60 : n;
      if (durMin > 0 && durMin <= 12 * 60) {
        text = text.replaceFirst(pm.group(0)!, '');
      } else {
        durMin = null;
      }
    }
    // 2) heure explicite « 14h », « 9h30 », « 14:30 » + AM/PM anglais « 3pm », « 9:30 am »
    // AM/PM en PREMIER (sinon « 6:30 pm » serait lu comme 6h30) ; puis la forme « 14h » / « 14:30 »
    final timeRe = RegExp(r'(\d{1,2})(?::([0-5]\d))?\s*(a\.?m\.?|p\.?m\.?)|(\d{1,2})\s*(?:h|:)\s*([0-5]?\d)?', caseSensitive: false);
    // 1b) plage explicite « 14h-16h30 » / « from 9am to 5pm » (AVANT les heures seules)
    final rangeFull = RegExp(r'(\d{1,2})(?::([0-5]\d))?\s*(a\.?m\.?|p\.?m\.?)?\s*(?:h|:)?\s*([0-5]?\d)?\s*(?:-|à|jusqu.?a|to)\s*(\d{1,2})(?::([0-5]\d))?\s*(a\.?m\.?|p\.?m\.?)?\s*(?:h|:)?\s*([0-5]?\d)?', caseSensitive: false);
    final rf = rangeFull.firstMatch(text);
    if (rf != null) {
      int toMin(String h, String? m, String? ap) {
        var hh = int.parse(h);
        if (ap != null) hh = hh % 12 + (RegExp(r'p', caseSensitive: false).hasMatch(ap) ? 12 : 0);
        return hh * 60 + int.parse(m ?? '0');
      }
      final s = toMin(rf.group(1)!, (rf.group(2) ?? '').isNotEmpty ? rf.group(2) : rf.group(4), rf.group(3));
      final e = toMin(rf.group(5)!, (rf.group(6) ?? '').isNotEmpty ? rf.group(6) : rf.group(8), rf.group(7));
      if (e > s && s < 24 * 60 && e <= 24 * 60) {
        start = s;
        end = e;
        text = text.replaceFirst(rf.group(0)!, '');
      }
    }
    final allM = start == null ? timeRe.allMatches(text).toList() : <RegExpMatch>[];
    // plusieurs heures trouvées : la DERNIÈRE est l'heure de début,
    // les « XhYY » précédentes sont des durées (ex. « rapport 2h30 demain 9h »)
    if (allM.length > 1) {
      for (final em in allM.take(allM.length - 1)) {
        final g = em.group(5);
        if (g != null && g.isNotEmpty && durMin == null) {
          final v = int.parse(em.group(4)!) * 60 + int.parse(g);
          if (v > 0 && v <= 12 * 60) {
            durMin = v; // retiré du titre plus bas (bloc 3b), PAS ici : positions encore valides
          }
        }
      }
    }
    final m = allM.isNotEmpty ? allM.last : null;
    if (m != null) {
      int h; int min;
      if (m.group(1) != null) {
        // forme AM/PM (branche prioritaire)
        h = int.parse(m.group(1)!);
        min = int.parse(m.group(2) ?? '0');
        final isPm = RegExp(r'p', caseSensitive: false).hasMatch(m.group(3)!);
        h = h % 12 + (isPm ? 12 : 0);
      } else {
        h = int.parse(m.group(4)!);
        min = int.parse((m.group(5) == null || m.group(5)!.isEmpty) ? '0' : m.group(5)!);
      }
      if (h >= 0 && h < 24 && min >= 0 && min < 60) {
        start = h * 60 + min;
        // durée implicite « 14h-16h » ou « 14h 16h » / « 2pm-4pm »
        final rest = text.substring(m.end);
        final durRe = RegExp(r'^\s*(?:-|à|a|jusqu.?a|to)\s*(\d{1,2})(?::([0-5]\d))?\s*(?:h|:)?\s*([0-5]?\d)?\s*(a\.?m\.?|p\.?m\.?)?', caseSensitive: false);
        final dm = durRe.firstMatch(rest);
        if (dm != null) {
          var h2 = int.parse(dm.group(1)!);
          var min2 = int.parse((dm.group(3) == null || dm.group(3)!.isEmpty) ? (dm.group(2) ?? '0') : dm.group(3)!);
          if (dm.group(4) != null) {
            final isPm = RegExp(r'p', caseSensitive: false).hasMatch(dm.group(4)!);
            h2 = h2 % 12 + (isPm ? 12 : 0);
          }
          if (h2 * 60 + min2 > start) end = h2 * 60 + min2;
        }
        text = text.replaceFirst(m.group(0)!, '');
        if (end != null) text = text.replaceFirst(dm!.group(0)!, '');
      }
    } else {
      // 3) moment de la journée : « demain matin », « ce soir », « vendredi après-midi » / « tomorrow morning », « tonight »…
      final momentWords = <String, int>{
        'matinee': 9 * 60, 'matin': 9 * 60, 'morning': 9 * 60,
        'midi': 12 * 60, 'noon': 12 * 60, 'midday': 12 * 60,
        'apres-midi': 15 * 60, 'aprem': 15 * 60, 'après-midi': 15 * 60, 'afternoon': 15 * 60,
        'soiree': 19 * 60, 'soir': 19 * 60, 'evening': 19 * 60, 'tonight': 19 * 60,
        'nuit': 22 * 60, 'night': 22 * 60,
      };
      for (final e in momentWords.entries) {
        if (RegExp('\\b${e.key}\\b').hasMatch(lower)) {
          if (start == null) start = e.value; // ne pas écraser une plage déjà trouvée
          text = text.replaceFirst(RegExp(e.key, caseSensitive: false), '');
          break;
        }
      }
    }
    // 3b) durée combinée « 2h30 » / « 1h45 » / « 2 hours 30 min » dans le texte restant (après l'heure)
    if (durMin == null) {
      final combRe = RegExp(r'(\d{1,2})\s*(?:h|hours?|hrs?)\s*(\d{1,2})\s*(?:min|minutes?|mins?)?', caseSensitive: false);
      final cm = combRe.firstMatch(text);
      if (cm != null && cm.group(2) != null && cm.group(2)!.isNotEmpty) {
        final v = int.parse(cm.group(1)!) * 60 + int.parse(cm.group(2)!);
        if (v > 0 && v <= 12 * 60) {
          durMin = v;
          text = text.replaceFirst(cm.group(0)!, '');
        }
      }
    }
    // 4) applique la durée « pendant X » si aucune fin trouvée
    if (start != null && end == null && durMin != null) {
      end = start + durMin;
    }
    // « dans 3h » / « in 3 hours » → aujourd'hui à maintenant + X (si aucune heure donnée)
    if (start == null) {
      final relH = RegExp(r'\b(?:dans|in)\s*(\d{1,3})\s*(?:h|heure|heures|hour|hours)', caseSensitive: false).firstMatch(lower);
      if (relH != null) {
        final add = int.parse(relH.group(1)!) * 60;
        final nowMin = now.hour * 60 + now.minute + add;
        if (nowMin < 24 * 60) {
          start = nowMin;
          if (durMin != null) end = nowMin + durMin;
          text = text.replaceFirst(relH.group(0)!, '');
        }
      }
    }

    // « prévu pour vendredi » / « due tomorrow » = tâche sans heure (isTask)
    var isTaskOnly = false;
    if (RegExp(r'\b(pr[ée]vu|due|à faire|todo|task)\b').hasMatch(lower)) {
      isTaskOnly = true;
      text = text.replaceAll(RegExp(r'\b(pr[ée]vu|due|à faire|todo|task)\b', caseSensitive: false), ' ');
    }
    // « programmé » / « scheduled » = avec heure (rien à faire, c'est le défaut)

    // --- priorité ---
    var priority = 0;
    // syntaxe p1/p2/p3 (façon gestionnaires de tâches)
    final pRe = RegExp(r'\bp([123])\b', caseSensitive: false).firstMatch(lower);
    if (pRe != null) {
      priority = 3 - int.parse(pRe.group(1)!); // p1 = priorité max (2)
      text = text.replaceFirst(pRe.group(0)!, '');
    }
    if (lower.contains('urgent') || text.contains('!!')) {
      priority = 2;
      text = text.replaceAll(RegExp(r'urgent', caseSensitive: false), '').replaceAll('!!', '');
    } else if (RegExp(r'\bimportant\b').hasMatch(lower)) {
      priority = 1;
      text = text.replaceAll(RegExp(r'important', caseSensitive: false), '');
    }

    // --- catégorie ---
    String? categoryId;
    for (final c in store.categories) {
      final cn = normText(c.name);
      if (cn.isNotEmpty && RegExp('\\b${RegExp.escape(cn)}\\b').hasMatch(normText(text))) {
        categoryId = c.id;
        text = text.replaceFirst(RegExp(RegExp.escape(c.name), caseSensitive: false), '');
        break;
      }
    }
    // tag #nom → catégorie existante correspondante (ex. « #pro »)
    final tagRe = RegExp(r'#(\w+)', caseSensitive: false);
    final tm = tagRe.firstMatch(text);
    if (tm != null) {
      final tagName = tm.group(1)!;
      for (final cat in store.categories) {
        if (normText(cat.name) == normText(tagName)) {
          categoryId = cat.id;
          break;
        }
      }
      text = text.replaceFirst(tm.group(0)!, ''); // le tag est toujours retiré du titre
    }
    // catégorisation auto par mots-clés (Travail profond / Admin / Perso…) :
    // on mappe sur les catégories existantes (Pro, Perso, Famille, Santé, Loisirs, Divers…)
    categoryId ??= guessCategoryId(text, store.categories);

    // --- intention « trouver un créneau » : « créneau pour sport 1h », « dispo pour un appel de 30 min » / « slot for sport 1h », « find time for a call » ---
    if (RegExp(r'cr[ée]neau|trouver|disponib|libre|slot|find time|available').hasMatch(lower)) {
      var slotDur = durMin ?? 60;
      final slotDurRe = RegExp(r'(\d{1,3})\s*(h|hr|hrs|heure|heures|hour|hours|min|mins|minute|minutes)s?', caseSensitive: false);
      final sm = slotDurRe.firstMatch(text);
      if (sm != null) {
        final n = int.parse(sm.group(1)!);
        slotDur = sm.group(2)!.toLowerCase().startsWith('h') ? n * 60 : n;
        text = text.replaceFirst(sm.group(0)!, '');
      }
      // nettoie les mots de l'intention (FR + EN)
      text = text.replaceAll(RegExp(r'cr[ée]neau|pour|trouver|disponib\w*|libre|de\s*|slot|for|find|time|available|book', caseSensitive: false), ' ');
      final slots = findFreeSlots(
        events: store.visibleEvents,
        from: appNow(),
        durationMinutes: slotDur.clamp(15, 8 * 60),
        daysAhead: 7,
        startHour: store.settings.gridStartHour,
        endHour: store.settings.gridEndHour > 0 ? store.settings.gridEndHour : 24,
        maxResults: 1,
      );
      if (slots.isNotEmpty) {
        final s0 = slots.first;
        final title = text.replaceAll(RegExp(r'\s+'), ' ').trim();
        final ev = PlannerEvent(
          id: 'e_${appNow().microsecondsSinceEpoch}_slot',
          title: title.isEmpty ? 'Nouveau bloc' : title,
          date: s0.day,
          startMinutes: s0.startMinutes,
          endMinutes: s0.endMinutes,
          categoryId: categoryId,
          owner: store.settings.profile,
        );
        return sanitizeEvent(ev, categories: store.categories);
      }
    }

    // --- récurrence : « tous les jours », « chaque semaine », « tous les lundis », « mensuel »… ---
    // --- récurrence : « tous les jours », « chaque semaine », « tous les lundis », « mensuel »… / « every day », « weekly », « every monday », « monthly »…
    var recurrence = const Recurrence();
    if (pendingWeekdays.isNotEmpty) recurrence = Recurrence(freq: RecurrenceFreq.weekly, weekdays: pendingWeekdays);
    final everyN = RegExp(r'(?:tous les|every)\s*(\d{1,2})\s*(?:jours|days)', caseSensitive: false).firstMatch(lower);
    if (everyN != null) {
      recurrence = Recurrence(freq: RecurrenceFreq.daily, interval: int.parse(everyN.group(1)!).clamp(1, 30));
      text = text.replaceFirst(everyN.group(0)!, '');
    } else if (RegExp(r'quotidien|tous les jours|chaque jour|every day|daily').hasMatch(lower)) {
      recurrence = const Recurrence(freq: RecurrenceFreq.daily);
      text = text.replaceAll(RegExp(r'quotidien|tous les jours|chaque jour|every day|daily', caseSensitive: false), ' ');
    } else if (RegExp(r'mensuel|tous les mois|chaque mois|monthly|every month').hasMatch(lower)) {
      recurrence = Recurrence(freq: RecurrenceFreq.monthly, monthDay: date.day);
      text = text.replaceAll(RegExp(r'mensuel|tous les mois|chaque mois|monthly|every month', caseSensitive: false), ' ');
    } else if (RegExp(r'hebdo|toutes? les semaines|chaque semaine|weekly|every week').hasMatch(lower)) {
      recurrence = const Recurrence(freq: RecurrenceFreq.weekly);
      text = text.replaceAll(RegExp(r'hebdo|toutes? les semaines|chaque semaine|weekly|every week', caseSensitive: false), ' ');
    } else if (RegExp(r'(lun|mon|mar|tue|mer|wed|jeu|thu|ven|fri|sam|sun|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|monday|tuesday|wednesday|thursday|friday|saturday|sunday)\s*(?:au|to|-)\s*(lun|mon|mar|tue|mer|wed|jeu|thu|ven|fri|sam|sun|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche|monday|tuesday|wednesday|thursday|friday|saturday|sunday)', caseSensitive: false).hasMatch(lower)) {
      // « lundi au vendredi » / « monday to friday » → tous les jours de la plage
      final rangeRe = RegExp(r'(\w+)\s*(?:au|to|-)\s*(\w+)', caseSensitive: false);
      final rm = rangeRe.firstMatch(text);
      if (rm != null) {
        int? wd(String w) {
          for (final e in dayWords.entries) {
            if (w.startsWith(e.key)) return e.value;
          }
          return null;
        }
        final a = wd(RegExp(r'\w+').firstMatch(rm.group(1)!)?.group(0) ?? '');
        final b = wd(RegExp(r'\w+').firstMatch(rm.group(2)!)?.group(0) ?? '');
        if (a != null && b != null) {
          final lo = a < b ? a : b, hi = a < b ? b : a;
          recurrence = Recurrence(freq: RecurrenceFreq.weekly, weekdays: [for (var i = lo; i <= hi; i++) i]);
          text = text.replaceFirst(rm.group(0)!, '');
        }
      }
    } else if (RegExp(r'jour[s]? ouvr|weekday').hasMatch(lower)) {
      recurrence = const Recurrence(freq: RecurrenceFreq.weekly, weekdays: [1, 2, 3, 4, 5]);
      text = text.replaceAll(RegExp(r'jour[s]? ouvr\w*|weekdays?', caseSensitive: false), ' ');
    } else {
      // « tous les lundis » / « chaque mardi » / « les vendredis » → hebdo ce jour-là
      for (final e in dayWords.entries) {
        if (RegExp('(tous les|chaque|les|every)\\s*${e.key}s?\\b').hasMatch(lower)) {
          recurrence = Recurrence(freq: RecurrenceFreq.weekly, weekdays: [e.value]);
          text = text.replaceFirst(RegExp('(tous les|chaque|les|every)\\s*${e.key}s?', caseSensitive: false), ' ');
          break;
        }
      }
    }

    // --- nettoyage du titre ---
    text = text
        .replaceAll(RegExp(r'#\w+'), '') // tags restants
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[-–—,:; ]+|[-–—,:; ]+$'), '')
        .trim();
    if (text.isEmpty) text = T('Nouvelle entrée');

    // @personne → note « avec X » (et retiré du titre)
    String note = '';
    final atRe = RegExp(r'@(\w+)', caseSensitive: false);
    final am = atRe.firstMatch(text);
    if (am != null) {
      note = '${T('avec ')}${am.group(1)}';
      text = text.replaceFirst(am.group(0)!, '');
    }
    // un emoji en début de saisie devient l'emoji de l'événement
    String? emoji;
    final (em, rest) = splitLeadingEmoji(text);
    if (em != null) {
      emoji = em;
      text = rest.isEmpty ? 'Nouvelle entrée' : rest;
    }

    final ev = PlannerEvent(
      id: 'e_${appNow().microsecondsSinceEpoch}_${text.hashCode.abs()}',
      title: text,
      emoji: emoji,
      date: date,
      startMinutes: isTaskOnly ? null : start, // « prévu » sans heure = tâche, pas un bloc
      endMinutes: isTaskOnly ? null : end,
      categoryId: categoryId,
      priority: priority,
      recurrence: recurrence,
      owner: store.settings.profile,
      note: note,
    );
    // le moteur Dart normalise toujours (aimantation, bornes, catégorie) — jamais le modèle
    return sanitizeEvent(ev, categories: store.categories);
  } catch (_) {
    return null;
  }
}

/// Découpe une saisie multi-tâches (« courses, médecin 15 h et projet 2 h »)
/// en plusieurs entrées parsables individuellement (séparateurs : et, puis, , ;).
List<String> splitMulti(String input) => input
    .split(RegExp(r'\s+(?:et|puis|and)\s+|[,;]\s*', caseSensitive: false))
    .map((p) => p.trim())
    .where((p) => p.isNotEmpty && p.length > 1)
    .toList();
