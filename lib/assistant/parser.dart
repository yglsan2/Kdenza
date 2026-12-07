import '../engine.dart';
import '../models.dart';
import '../emojis.dart';
import '../store.dart';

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
  return today.add(Duration(days: diff));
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
    final now = DateTime.now();

    var date = DateTime(now.year, now.month, now.day);
    final lower = normText(text);

    // --- jour ---
    final dayWords = <String, int>{
      'lun': 1, 'lundi': 1,
      'mar': 2, 'mardi': 2,
      'mer': 3, 'mercredi': 3,
      'jeu': 4, 'jeudi': 4,
      'ven': 5, 'vendredi': 5,
      'sam': 6, 'samedi': 6,
      'dim': 7, 'dimanche': 7,
    };
    for (final e in dayWords.entries) {
      final re = RegExp('\\b${e.key}\\b');
      if (re.hasMatch(lower)) {
        date = nextDateForWeekday(e.value, now);
        text = text.replaceFirst(RegExp(e.key, caseSensitive: false), '');
        break;
      }
    }
    if (RegExp(r'\baujourd.?hui\b').hasMatch(lower)) {
      text = text.replaceFirst(RegExp(r"aujourd.?hui", caseSensitive: false), '');
    } else if (RegExp(r'\bdemain\b').hasMatch(lower)) {
      date = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
      text = text.replaceFirst(RegExp(r'demain', caseSensitive: false), '');
    }
    // « dans X jours » (relatif)
    final dansJours = RegExp(r'\bdans\s*(\d{1,3})\s*jour', caseSensitive: false).firstMatch(lower);
    if (dansJours != null) {
      date = DateTime(now.year, now.month, now.day).add(Duration(days: int.parse(dansJours.group(1)!)));
      text = text.replaceFirst(dansJours.group(0)!, '');
    }
    // « ce week-end » → samedi de cette semaine (ou le prochain samedi)
    if (RegExp(r'week.?end').hasMatch(lower)) {
      date = nextDateForWeekday(6, now);
      text = text.replaceFirst(RegExp(r'ce\s*week.?end|week.?end', caseSensitive: false), '');
    }
    // « lundi prochain » : strictement la semaine prochaine si on est ce jour-là
    if (RegExp(r'prochain').hasMatch(lower) && date == DateTime(now.year, now.month, now.day)) {
      date = date.add(const Duration(days: 7));
    }

    // --- heure ---
    int? start;
    int? end;
    // 1) d'abord la durée explicite « pendant 2h / 45 min » (pour ne pas la confondre avec une heure)
    int? durMin;
    final pendRe = RegExp(r'(?:pendant|durée de|pour)\s*(\d{1,3})\s*(h|heure|heures|min|minute|minutes)s?', caseSensitive: false);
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
    // 2) heure explicite « 14h », « 9h30 », « 14:30 »
    final timeRe = RegExp(r'(\d{1,2})\s*(?:h|:)\s*([0-5]?\d)?');
    final m = timeRe.firstMatch(text);
    if (m != null) {
      final h = int.parse(m.group(1)!);
      final min = int.parse((m.group(2) == null || m.group(2)!.isEmpty) ? '0' : m.group(2)!);
      if (h >= 0 && h < 24 && min >= 0 && min < 60) {
        start = h * 60 + min;
        // durée implicite « 14h-16h » ou « 14h 16h »
        final rest = text.substring(m.end);
        final durRe = RegExp(r'^\s*(?:-|à|a|jusqu.?a)\s*(\d{1,2})\s*(?:h|:)\s*([0-5]?\d)?');
        final dm = durRe.firstMatch(rest);
        if (dm != null) {
          final h2 = int.parse(dm.group(1)!);
          final min2 = int.parse((dm.group(2) == null || dm.group(2)!.isEmpty) ? '0' : dm.group(2)!);
          if (h2 * 60 + min2 > start) end = h2 * 60 + min2;
        }
        text = text.replaceFirst(m.group(0)!, '');
        if (end != null) text = text.replaceFirst(dm!.group(0)!, '');
      }
    } else {
      // 3) moment de la journée : « demain matin », « ce soir », « vendredi après-midi »
      final momentWords = <String, int>{
        'matinee': 9 * 60, 'matin': 9 * 60,
        'midi': 12 * 60,
        'apres-midi': 15 * 60, 'aprem': 15 * 60, 'après-midi': 15 * 60,
        'soiree': 19 * 60, 'soir': 19 * 60,
        'nuit': 22 * 60,
      };
      for (final e in momentWords.entries) {
        if (RegExp('\\b${e.key}\\b').hasMatch(lower)) {
          start = e.value;
          text = text.replaceFirst(RegExp(e.key, caseSensitive: false), '');
          break;
        }
      }
    }
    // 4) applique la durée « pendant X » si aucune fin trouvée
    if (start != null && end == null && durMin != null) {
      end = start + durMin;
    }

    // --- priorité ---
    var priority = 0;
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
    // catégorisation auto par mots-clés (Travail profond / Admin / Perso…) :
    // on mappe sur les catégories existantes (Pro, Perso, Famille, Santé, Loisirs, Divers…)
    categoryId ??= guessCategoryId(text, store.categories);

    // --- intention « trouver un créneau » : « créneau pour sport 1h », « dispo pour un appel de 30 min » ---
    if (RegExp(r'cr[ée]neau|trouver|disponib|libre').hasMatch(lower)) {
      var slotDur = durMin ?? 60;
      final slotDurRe = RegExp(r'(\d{1,3})\s*(h|heure|heures|min|minute|minutes)s?', caseSensitive: false);
      final sm = slotDurRe.firstMatch(text);
      if (sm != null) {
        final n = int.parse(sm.group(1)!);
        slotDur = sm.group(2)!.toLowerCase().startsWith('h') ? n * 60 : n;
        text = text.replaceFirst(sm.group(0)!, '');
      }
      // nettoie les mots de l'intention
      text = text.replaceAll(RegExp(r'cr[ée]neau|pour|trouver|disponib\w*|libre|de\s*', caseSensitive: false), ' ');
      final slots = findFreeSlots(
        events: store.visibleEvents,
        from: DateTime.now(),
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
          id: 'e_${DateTime.now().microsecondsSinceEpoch}_slot',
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
    var recurrence = const Recurrence();
    if (RegExp(r'quotidien|tous les jours|chaque jour').hasMatch(lower)) {
      recurrence = const Recurrence(freq: RecurrenceFreq.daily);
      text = text.replaceAll(RegExp(r'quotidien|tous les jours|chaque jour', caseSensitive: false), ' ');
    } else if (RegExp(r'mensuel|tous les mois|chaque mois').hasMatch(lower)) {
      recurrence = Recurrence(freq: RecurrenceFreq.monthly, monthDay: date.day);
      text = text.replaceAll(RegExp(r'mensuel|tous les mois|chaque mois', caseSensitive: false), ' ');
    } else if (RegExp(r'hebdo|toutes? les semaines|chaque semaine').hasMatch(lower)) {
      recurrence = const Recurrence(freq: RecurrenceFreq.weekly);
      text = text.replaceAll(RegExp(r'hebdo|toutes? les semaines|chaque semaine', caseSensitive: false), ' ');
    } else {
      // « tous les lundis » / « chaque mardi » / « les vendredis » → hebdo ce jour-là
      for (final e in dayWords.entries) {
        if (RegExp('(tous les|chaque|les)\\s*${e.key}s?\\b').hasMatch(lower)) {
          recurrence = Recurrence(freq: RecurrenceFreq.weekly, weekdays: [e.value]);
          text = text.replaceFirst(RegExp('(tous les|chaque|les)\\s*${e.key}s?', caseSensitive: false), ' ');
          break;
        }
      }
    }

    // --- nettoyage du titre ---
    text = text
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[-–—,:; ]+|[-–—,:; ]+$'), '')
        .trim();
    if (text.isEmpty) text = 'Nouvelle entrée';

    // un emoji en début de saisie devient l'emoji de l'événement
    String? emoji;
    final (em, rest) = splitLeadingEmoji(text);
    if (em != null) {
      emoji = em;
      text = rest.isEmpty ? 'Nouvelle entrée' : rest;
    }

    final ev = PlannerEvent(
      id: 'e_${DateTime.now().microsecondsSinceEpoch}_${text.hashCode.abs()}',
      title: text,
      emoji: emoji,
      date: date,
      startMinutes: start,
      endMinutes: end,
      categoryId: categoryId,
      priority: priority,
      recurrence: recurrence,
      owner: store.settings.profile,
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
    .split(RegExp(r'\s+(?:et|puis)\s+|[,;]\s*', caseSensitive: false))
    .map((p) => p.trim())
    .where((p) => p.isNotEmpty && p.length > 1)
    .toList();
