import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ai.dart';
import 'engine.dart';
import 'models.dart';
import 'store.dart';

/// Saisie rapide façon Todoist : on tape « dentiste jeu 14h » ou
/// « sport lun 18h30 » et l'événement est créé au bon jour, à la bonne
/// heure, avec la bonne catégorie si son nom apparaît dans la phrase.
///
/// Règles reconnues (insensibles à la casse, accents ignorés) :
/// - jour : lun, mardi, mer, jeu, ven, sam, dim, aujourd'hui, demain
/// - heure : 14h, 14h30, 9h05, ou "14:30"
/// - catégorie : si un nom de catégorie apparaît dans le texte, il est
///   retiré du titre et associé à l'événement
/// - priorité : le mot « urgent » ou « !! » donne priorité haute (2)
/// - le reste du texte devient le titre de l'événement

/// Normalise une chaîne : minuscules, sans accents.
String _norm(String s) => s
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

/// Analyse le texte et crée l'événement. Retourne l'événement créé, ou null
/// si aucun titre exploitable n'a été trouvé.
Future<PlannerEvent?> quickAdd(String input) async {
  try {
    var text = input.trim();
    if (text.isEmpty) return null;
    final now = DateTime.now();

    var date = DateTime(now.year, now.month, now.day);
    final lower = _norm(text);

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
      final cn = _norm(c.name);
      if (cn.isNotEmpty && RegExp('\\b${RegExp.escape(cn)}\\b').hasMatch(_norm(text))) {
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
        store.addEvent(ev);
        return ev;
      }
    }

    // si rien n'a été compris (ni jour ni heure) et l'IA optionnelle est activée,
    // on tente un parse distant (Mistral, européen) — voir lib/ai.dart
    if (start == null && categoryId == null && store.settings.aiEnabled && !kIsWeb) {
      final aiEv = await aiQuickAdd(input);
      if (aiEv != null) return aiEv;
    }

    // --- nettoyage du titre ---
    text = text
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[-–—,:; ]+|[-–—,:; ]+$'), '')
        .trim();
    if (text.isEmpty) text = 'Nouvelle entrée';

    // un emoji en début de saisie devient l'emoji de l'événement
    String? emoji;
    final em = RegExp(r'^\s*(\p{Emoji}(?:\p{Emoji_Modifier}|\uFE0F|\u200D\p{Emoji})*)', unicode: true).firstMatch(text);
    if (em != null) {
      emoji = em.group(1);
      text = text.substring(em.end).trim();
      if (text.isEmpty) text = 'Nouvelle entrée';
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
      owner: store.settings.profile,
    );
    store.addEvent(ev);
    return ev;
  } catch (_) {
    return null;
  }
}

/// Champ de saisie rapide affiché au-dessus de la grille semaine.
class QuickAddBar extends StatefulWidget {
  const QuickAddBar({super.key, this.onCreated});
  final void Function(PlannerEvent)? onCreated;

  @override
  State<QuickAddBar> createState() => _QuickAddBarState();
}

class _QuickAddBarState extends State<QuickAddBar> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final ev = await quickAdd(_ctrl.text);
    if (ev != null && mounted) {
      setState(() => _busy = true);
      _ctrl.clear();
      _focus.unfocus();
      widget.onCreated?.call(ev);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ev.startMinutes != null
              ? 'Ajouté : ${ev.title} — ${ev.startMinutes! ~/ 60}h${(ev.startMinutes! % 60).toString().padLeft(2, '0')}'
              : 'Ajouté : ${ev.title}'),
          duration: const Duration(seconds: 2),
        ),
      );
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) setState(() => _busy = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
      child: TextField(
        controller: _ctrl,
        focusNode: _focus,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          isDense: true,
          // ✨ quand l'assistant IA est activé, ⚡ sinon (100 % local)
          prefixIcon: store.settings.aiEnabled
              ? const Icon(Icons.auto_awesome, size: 16, color: Color(0xFFFFB300))
              : const Icon(Icons.bolt, size: 16),
          hintText: store.settings.aiEnabled
              ? 'Ajout rapide (IA activée) : « réviser le dossier demain matin pendant 2h »…'
              : 'Ajout rapide : « dentiste jeu 14h »…',
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Theme.of(context).dividerColor),
          ),
        ),
      ),
    );
  }
}
