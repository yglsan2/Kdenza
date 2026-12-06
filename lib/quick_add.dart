import 'package:flutter/material.dart';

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
PlannerEvent? quickAdd(String input) {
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

    // --- nettoyage du titre ---
    text = text
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[-–—,:; ]+|[-–—,:; ]+$'), '')
        .trim();
    if (text.isEmpty) text = 'Nouvelle entrée';

    final ev = PlannerEvent(
      id: 'e_${DateTime.now().microsecondsSinceEpoch}_${text.hashCode.abs()}',
      title: text,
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

  void _submit() {
    if (_busy) return;
    final ev = quickAdd(_ctrl.text);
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
          prefixIcon: const Icon(Icons.bolt, size: 16),
          hintText: 'Ajout rapide : « dentiste jeu 14h »…',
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
