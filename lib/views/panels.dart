import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import 'dart:async';

import '../sounds.dart';
import '../store.dart';
import 'tasks_sheet.dart' show fmtDur, categoryMinutesOfWeek;

/// Panneau « Rappels » (icône cloche) : liste de tous les rappels actifs.
void showRemindersSheet(BuildContext context) {
  final reminders = store.events
      .where((e) => e.reminderMinutes != null && e.startMinutes != null && !e.done)
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.notifications_active_outlined),
              const SizedBox(width: 8),
              const Text('Rappels', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const Spacer(),
              if (!store.settings.notificationsEnabled)
                const Chip(label: Text('Notifications désactivées', style: TextStyle(fontSize: 10))),
            ]),
            const SizedBox(height: 8),
            if (reminders.isEmpty)
              const Text('Aucun rappel actif. Ajoutez-en un dans la fiche d’un événement (icône cloche).', style: TextStyle(color: Colors.grey))
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final e in reminders)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.alarm, size: 18),
                        title: Text(e.title),
                        subtitle: Text('${DateFormat('E d MMM', 'fr').format(e.date)} · ${e.startMinutes != null ? '${(e.startMinutes! ~/ 60).toString().padLeft(2, '0')}:${(e.startMinutes! % 60).toString().padLeft(2, '0')}' : ''} · rappel ${e.reminderMinutes} min avant'),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Panneau « Focus » (icône horloge) : la semaine ou le mois hors de la grille —
/// anniversaires, factures, tâches à faire… tout ce qui a une échéance.
void showFocusSheet(BuildContext context, {required bool month}) {
  final now = DateTime.now();
  final weekStart = startOfWeekFor(now, store.settings.startOfWeek);
  final range = month
      ? [DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 1)]
      : [weekStart, weekStart.add(const Duration(days: 7))];
  final evs = store.eventsBetween(range[0], range[1]);
  final tasks = evs.where((e) => e.isTask && !e.done).toList();
  final timed = evs.where((e) => !e.isTask).toList();
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.schedule),
              const SizedBox(width: 8),
              Text(month ? 'Focus — ${DateFormat('MMMM yyyy', 'fr').format(now)}' : 'Focus — semaine du ${DateFormat('d MMM', 'fr').format(weekStart)}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  Text('À FAIRE (${tasks.length})', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  if (tasks.isEmpty) const Text('  rien ✔', style: TextStyle(color: Colors.grey)) else
                    for (final e in tasks.take(30))
                      CheckboxListTile(
                        dense: true,
                        value: false,
                        onChanged: (_) => store.toggleDone(e.id),
                        title: Text('${e.carried ? '↷ ' : ''}${e.emoji != null ? '${e.emoji} ' : ''}${e.title}'),
                        secondary: Text(DateFormat('d MMM', 'fr').format(e.date), style: const TextStyle(fontSize: 10)),
                      ),
                  const SizedBox(height: 8),
                  Text('ACTIVITÉS (${timed.length})', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  if (timed.isEmpty) const Text('  aucune', style: TextStyle(color: Colors.grey)) else
                    for (final e in timed.take(40))
                      ListTile(
                        dense: true,
                        leading: Icon(Icons.event, size: 18, color: e.customColor != null ? Color(e.customColor!) : (store.categoryOf(e)?.color != null ? Color(store.categoryOf(e)!.color) : Colors.grey)),
                        title: Text(e.title),
                        subtitle: Text('${DateFormat('E d MMM', 'fr').format(e.date)} · ${e.startMinutes != null ? '${(e.startMinutes! ~/ 60).toString().padLeft(2, '0')}:${(e.startMinutes! % 60).toString().padLeft(2, '0')}' : 'toute la journée'}'),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Statistiques avancées : répartition par catégorie et par jour.
void showStatsSheet(BuildContext context) {
  final now = DateTime.now();
  final weekStart = startOfWeekFor(now, store.settings.startOfWeek);
  final monthStart = DateTime(now.year, now.month, 1);
  final monthEnd = DateTime(now.year, now.month + 1, 1);
  final weekTotals = categoryMinutesOfWeek(store, weekStart);
  final monthEvs = store.eventsBetween(monthStart, monthEnd).where((e) => !e.isTask && e.startMinutes != null).toList();
  final perDay = <int, int>{};
  for (final e in monthEvs) {
    perDay[e.date.weekday] = (perDay[e.date.weekday] ?? 0) + ((e.endMinutes ?? e.startMinutes! + 60) - e.startMinutes!);
  }
  final busiest = perDay.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final totalMonth = monthEvs.fold(0, (s, e) => s + ((e.endMinutes ?? e.startMinutes! + 60) - e.startMinutes!));
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(children: [Icon(Icons.insights), SizedBox(width: 8), Text('Statistiques avancées', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))]),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  Text('Ce mois-ci : ${fmtDur(totalMonth)} planifiées · ${monthEvs.length} activités · ${store.eventsBetween(monthStart, monthEnd).where((e) => e.done).length} tâches accomplies',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  const Text('PAR CATÉGORIE (semaine)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  for (final e in weekTotals.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
                    Builder(builder: (context) {
                      final cat = store.categories.where((c) => c.id == e.key).firstOrNull;
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(radius: 8, backgroundColor: cat != null ? Color(cat.color) : Colors.grey),
                        title: Text(cat?.name ?? 'Sans catégorie'),
                        trailing: Text(fmtDur(e.value), style: const TextStyle(fontWeight: FontWeight.bold)),
                      );
                    }),
                  const SizedBox(height: 10),
                  const Text('PAR JOUR (mois en cours)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  for (final d in busiest)
                    ListTile(
                      dense: true,
                      leading: CircleAvatar(radius: 8, backgroundColor: Color(store.settings.weekdayColor(d.key))),
                      title: Text(DateFormat('EEEE', 'fr').format(DateTime(2024, 1, d.key))), // 2024-01-01 = lundi
                      trailing: Text(fmtDur(d.value), style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Boîte de confirmation « réinitialiser la semaine ».
Future<void> confirmResetWeek(BuildContext context, DateTime weekStart) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Réinitialiser la semaine ?'),
      content: Text('Supprime tous les événements (sans récurrence) de la semaine du ${DateFormat('d MMM', 'fr').format(weekStart)} et ses objectifs. Les notes et réglages sont conservés.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Réinitialiser')),
      ],
    ),
  );
  if (ok == true) {
    final n = await store.resetWeek(weekStart);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n élément(s) supprimé(s) de la semaine')));
    }
  }
}

/// Boîte de confirmation « tout réinitialiser ».
Future<void> confirmResetAll(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Tout réinitialiser ?'),
      content: const Text('Supprime tous les événements, notes, objectifs et remet les réglages par défaut. Action irréversible.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Tout effacer')),
      ],
    ),
  );
  if (ok == true) {
    await store.resetAll();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Application réinitialisée')));
    }
  }
}

// ------------------------------------------------------------------ MINUTEUR FOCUS

/// Minuteur « focus » façon Aviniti (gratuit) : on choisit une tâche du jour,
/// compte à rebours (25 min par défaut) avec anneau de progression,
/// liste des tâches du jour cochable. Son à la fin.
void showFocusTimerSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => const _FocusTimer(),
  );
}

class _FocusTimer extends StatefulWidget {
  const _FocusTimer();

  @override
  State<_FocusTimer> createState() => _FocusTimerState();
}

class _FocusTimerState extends State<_FocusTimer> {
  String? _taskId;
  int _total = 25 * 60;
  int _remaining = 25 * 60;
  bool _running = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startPause() {
    setState(() => _running = !_running);
    if (_running) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_remaining <= 1) {
          _timer?.cancel();
          SoundService.instance.play('carillon');
          setState(() {
            _running = false;
            _remaining = 0;
          });
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('⏰ Temps écoulé !')));
        } else {
          setState(() => _remaining--);
        }
      });
    } else {
      _timer?.cancel();
    }
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _running = false;
      _remaining = _total;
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    final evs = store.eventsOn(day).where((e) => !e.done).toList();
    final tasks = evs.where((e) => e.isTask).toList();
    final timed = evs.where((e) => !e.isTask).toList();
    final accent = Color(store.settings.accentColor);
    final mm = (_remaining / 60).floor().toString().padLeft(2, '0');
    final ss = (_remaining % 60).toString().padLeft(2, '0');
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 10),
            const Text('MINUTEUR FOCUS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
            const SizedBox(height: 12),
            // sélection de la tâche
            Wrap(
              spacing: 6,
              children: [
                for (final e in [...timed, ...tasks])
                  ChoiceChip(
                    label: Text('${e.emoji != null ? '${e.emoji} ' : ''}${e.title}'),
                    selected: _taskId == e.id,
                    onSelected: (_) => setState(() => _taskId = e.id),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            // grosse horloge + anneau
            SizedBox(
              width: 190,
              height: 190,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: _total > 0 ? _remaining / _total : 0,
                    strokeWidth: 10,
                    color: accent,
                    backgroundColor: accent.withValues(alpha: 0.15),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$mm:$ss', style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900)),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [1, 5, 15, 25, 45].map((m) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: ChoiceChip(label: Text('${m}m'), selected: _total == m * 60, onSelected: (_) => setState(() { _total = m * 60; _remaining = m * 60; })),
                        )).toList(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilledButton.icon(icon: Icon(_running ? Icons.pause : Icons.play_arrow), label: Text(_running ? 'Pause' : 'Démarrer'), onPressed: _startPause),
                const SizedBox(width: 10),
                OutlinedButton.icon(icon: const Icon(Icons.restart_alt), label: const Text('Reset'), onPressed: _reset),
              ],
            ),
            const SizedBox(height: 12),
            // to-do list du jour cochable
            if (evs.isNotEmpty) ...[
              const Divider(),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final e in evs)
                      CheckboxListTile(
                        dense: true,
                        value: e.done,
                        onChanged: (_) => store.toggleDone(e.id),
                        title: Text('${e.emoji != null ? '${e.emoji} ' : ''}${e.title}', style: TextStyle(decoration: e.done ? TextDecoration.lineThrough : null)),
                        subtitle: e.isTask ? null : Text(e.startMinutes != null ? '${(e.startMinutes! ~/ 60).toString().padLeft(2, '0')}:${(e.startMinutes! % 60).toString().padLeft(2, '0')}' : ''),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
