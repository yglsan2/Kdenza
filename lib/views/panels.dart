import '../palette.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import 'dart:async';

import '../engine.dart';
import '../log.dart';
import '../sounds.dart' show SoundService, availableSounds;
import '../store.dart';
import '../reports.dart';
import 'event_editor.dart';
import 'tasks_sheet.dart' show fmtDur, categoryMinutesOfWeek;
import 'widgets.dart' show fmtTime, fmtMinutes;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../i18n.dart';

/// Panneau « Rappels » (icône cloche), version visuelle : en-tête en dégradé,
/// rappels groupés par jour avec pastille colorée du jour, cartes arrondies.
void showRemindersSheet(BuildContext context) {
  final s = store.settings;
  final accent = currentAccent();
  final reminders = store.events
      .where((e) => e.reminderMinutes != null && e.startMinutes != null && !e.done)
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  final byDay = <DateTime, List<PlannerEvent>>{};
  for (final e in reminders) {
    final d = DateTime(e.date.year, e.date.month, e.date.day);
    byDay.putIfAbsent(d, () => []).add(e);
  }
  final days = byDay.keys.toList()..sort();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [accent, accent.withValues(alpha: 0.55)]),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(
                children: [
                  const CircleAvatar(radius: 20, backgroundColor: Colors.white24, child: Icon(Icons.notifications_active, color: Colors.white)),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                       Text(T('Rappels'), style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                      Text('${reminders.length} ${T('rappel(s) actif(s)')}${s.notificationsEnabled ? '' : T(' — notifications désactivées')}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: days.isEmpty
                  ?  Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(T('Aucun rappel actif.\nAjoutez-en un dans la fiche d’un événement (champ « Rappel »).'),
                            textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: days.length,
                      itemBuilder: (context, i) {
                        final d = days[i];
                        final dayColor = Color(s.weekdayColor(d.weekday));
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: dayColor, borderRadius: BorderRadius.circular(10)),
                                child: Text(dayChipLabel(d).toUpperCase(),
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                              ),
                            ),
                            for (final e in byDay[d]!)
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: dayColor.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: dayColor.withValues(alpha: 0.45)),
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(radius: 16, backgroundColor: dayColor, child: const Icon(Icons.alarm, size: 16, color: Colors.white)),
                                    const SizedBox(width: 10),
                                    Expanded(child: Text(T(e.title), style: const TextStyle(fontWeight: FontWeight.w700))),
                                    Chip(
                                      label: Text(e.startMinutes != null ? fmtMinutes(e.startMinutes!, s.use24hEffective) : '—'),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    const SizedBox(width: 6),
                                    Chip(
                                      label: Text('-${formatReminder(e.reminderMinutes)}', style: const TextStyle(fontSize: 10)),
                                      visualDensity: VisualDensity.compact,
                                      backgroundColor: accent.withValues(alpha: 0.15),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    ),
            ),
            const Divider(height: 1),
            _AlarmSoundSection(accent: accent),
          ],
        ),
      ),
    ),
  );
}

/// Section « Sonnerie d'alarme » du panneau Rappels :
/// 'system' = sonnerie d'alarme du téléphone (défaut), 'app' = son embarqué
/// (assets/sounds), 'file' = fichier audio personnel choisi via FilePicker.
class _AlarmSoundSection extends StatefulWidget {
  final Color accent;
  const _AlarmSoundSection({required this.accent});

  @override
  State<_AlarmSoundSection> createState() => _AlarmSoundSectionState();
}

class _AlarmSoundSectionState extends State<_AlarmSoundSection> {
  /// Ouvre le sélecteur de fichiers audio ; en cas d'échec, on ignore
  /// silencieusement (le mode 'file' restera simplement sans fichier).
  Future<void> _pickFile() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: false);
      final path = res?.files.single.path;
      if (path != null && path.isNotEmpty) {
        await store.updateSettings(store.settings.copyWith(alarmSoundMode: 'file', alarmFilePath: path));
      }
    } catch (e) {
      // sélecteur indisponible ou annulé : on logue et on ignore,
      // le mode 'file' restera simplement sans fichier
      log.warn(T('sélection du fichier d’alarme impossible'), e);
    }
  }

  @override
  Widget build(BuildContext context) {
    // ListenableBuilder : le panneau se rafraîchit dès qu'un réglage change
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final s = store.settings;
    final mode = s.alarmSoundMode;
    final appName = availableSounds.containsKey(s.alarmSoundName) ? s.alarmSoundName : availableSounds.keys.first;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: widget.accent.withValues(alpha: 0.35)))),
      // RadioGroup : un seul gestionnaire pour les 3 radios (API non dépréciée)
      child: RadioGroup<String>(
        groupValue: mode,
        onChanged: (v) {
          switch (v) {
            case 'system':
              store.updateSettings(s.copyWith(alarmSoundMode: 'system', alarmSoundName: '', alarmFilePath: ''));
              break;
            case 'app':
              store.updateSettings(s.copyWith(alarmSoundMode: 'app', alarmSoundName: appName, alarmFilePath: ''));
              break;
            case 'file':
              _pickFile();
              break;
          }
        },
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.alarm, size: 18, color: widget.accent),
            const SizedBox(width: 8),
             Text(T('Sonnerie d’alarme des rappels'), style: TextStyle(fontWeight: FontWeight.w800)),
          ]),
          RadioListTile<String>(
            value: 'system',
            dense: true,
            contentPadding: EdgeInsets.zero,
            title:  Text(T('📱 Sonnerie d’alarme du téléphone (défaut)')),
          ),
          RadioListTile<String>(
            value: 'app',
            dense: true,
            contentPadding: EdgeInsets.zero,
            title:  Text(T('🎵 Son de l’app')),
          ),
          if (mode == 'app') ...[
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: appName,
                  isExpanded: true,
                  decoration:  InputDecoration(
                    labelText: T('Son de l’app'),
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  items: [for (final e in availableSounds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                  onChanged: (v) {
                    if (v != null) store.updateSettings(store.settings.copyWith(alarmSoundMode: 'app', alarmSoundName: v));
                  },
                ),
              ),
              IconButton(
                tooltip: T('Écouter un aperçu'),
                icon: const Icon(Icons.play_circle_outline),
                onPressed: () => SoundService.instance.play(appName),
              ),
            ]),
          ],
          RadioListTile<String>(
            value: 'file',
            dense: true,
            contentPadding: EdgeInsets.zero,
            title:  Text(T('📁 Mon fichier audio (alarme perso)')),
          ),
          if (mode == 'file')
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Text(
                s.alarmFilePath.isEmpty ? T('Aucun fichier choisi') : '🎶 ${s.alarmFilePath.split(RegExp(r'[\\/]')).last}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
        ],
        ),
      ),
    );
  }
}

/// Panneau « Focus » (icône horloge), version visuelle : en-tête dégradé,
/// compteurs en pastilles, activités groupées par jour avec pastille colorée.
void showFocusSheet(BuildContext context, {required bool month}) {
  final s = store.settings;
  final accent = currentAccent();
  final now = appNow();
  final weekStart = startOfWeekFor(now, s.startOfWeek);
  final range = month
      ? [DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 1)]
      : [weekStart, addDays(weekStart, 7)];
  final evs = store.eventsBetween(range[0], range[1]);
  final tasks = evs.where((e) => e.isTask && !e.done).toList();
  final timed = evs.where((e) => !e.isTask).toList();
  final totalMin = timed.fold(0, (s2, e) => s2 + ((e.endMinutes ?? (e.startMinutes ?? 0) + 60) - (e.startMinutes ?? 0)));
  final byDay = <DateTime, List<PlannerEvent>>{};
  for (final e in timed) {
    final d = DateTime(e.date.year, e.date.month, e.date.day);
    byDay.putIfAbsent(d, () => []).add(e);
  }
  final days = byDay.keys.toList()..sort();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.68,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [accent, accent.withValues(alpha: 0.55)]),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const CircleAvatar(radius: 20, backgroundColor: Colors.white24, child: Icon(Icons.schedule, color: Colors.white)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(month ? '${T('Focus mois — ')}${DateFormat('MMMM yyyy', gLocale).format(now)}' : '${T('Focus semaine — ')}${DateFormat('d MMM', gLocale).format(weekStart)}',
                          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      _statChip('${timed.length}${T(' activités')}'),
                      _statChip('${fmtDur(totalMin)}${T(' planifiées')}'),
                      _statChip('${tasks.length}${T(' à faire')}'),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (tasks.isNotEmpty) ...[
                    _miniTitle(T('À FAIRE')),
                    for (final e in tasks.take(30))
                      CheckboxListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        tileColor: accent.withValues(alpha: 0.07),
                        value: false,
                        onChanged: (_) => store.toggleDone(e.id),
                        title: Text('${e.carried ? '↷ ' : ''}${e.emoji != null ? '${e.emoji} ' : ''}${T(e.title)}'),
                        secondary: Text(DateFormat('d MMM', gLocale).format(e.date), style: const TextStyle(fontSize: 10)),
                      ),
                    const SizedBox(height: 8),
                  ],
                  _miniTitle(T('ACTIVITÉS')),
                  if (days.isEmpty)
                     Padding(padding: EdgeInsets.all(12), child: Text(T('Aucune activité sur la période.'), style: TextStyle(color: Colors.grey)))
                  else
                    for (final d in days) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: Color(s.weekdayColor(d.weekday)), borderRadius: BorderRadius.circular(10)),
                          child: Text(DateFormat('E d MMM', gLocale).format(d).toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                      ),
                      for (final e in byDay[d]!)
                        Builder(builder: (context) {
                          final cat = store.categoryOf(e);
                          final color = e.customColor != null ? Color(e.customColor!) : (cat != null ? Color(cat.color) : const Color(0xFF90A4AE));
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: color.withValues(alpha: 0.5)),
                            ),
                            child: Row(children: [
                              Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                              const SizedBox(width: 10),
                              Expanded(child: Text(T(e.title), style: const TextStyle(fontWeight: FontWeight.w600))),
                              if (e.startMinutes != null)
                                Chip(
                                  label: Text('${fmtMinutes(e.startMinutes!, store.settings.use24hEffective)}${e.endMinutes != null ? '–${fmtMinutes(e.endMinutes!, store.settings.use24hEffective)}' : ''}', style: const TextStyle(fontSize: 10)),
                                  visualDensity: VisualDensity.compact,
                                ),
                            ]),
                          );
                        }),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _statChip(String label) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
    );

Widget _miniTitle(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
      child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: Colors.grey)),
    );

/// Statistiques avancées : répartition par catégorie et par jour.
void showStatsSheet(BuildContext context) {
  final now = appNow();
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
             Row(children: [Icon(Icons.insights), SizedBox(width: 8), Text(T('Statistiques avancées'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))]),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  Text('${T('Ce mois-ci : ')}${fmtDur(totalMonth)}${T(' planifiées · ')}${monthEvs.length}${T(' activités · ')}${store.eventsBetween(monthStart, monthEnd).where((e) => e.done).length}${T(' tâches accomplies')}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  _WeekReportBlock(weekStart: weekStart),
                  const SizedBox(height: 10),
                   Text(T('PAR CATÉGORIE (semaine)'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  for (final e in weekTotals.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
                    Builder(builder: (context) {
                      final cat = store.categories.where((c) => c.id == e.key).firstOrNull;
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(radius: 8, backgroundColor: cat != null ? Color(cat.color) : Colors.grey),
                        title: Text(cat?.name ?? T('Sans catégorie')),
                        trailing: Text(fmtDur(e.value), style: const TextStyle(fontWeight: FontWeight.bold)),
                      );
                    }),
                  const SizedBox(height: 10),
                   Text(T('PAR JOUR (mois en cours)'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  for (final d in busiest)
                    ListTile(
                      dense: true,
                      leading: CircleAvatar(radius: 8, backgroundColor: Color(store.settings.weekdayColor(d.key))),
                      title: Text(DateFormat('EEEE', gLocale).format(DateTime(2024, 1, d.key))), // 2024-01-01 = lundi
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
      title:  Text(T('Réinitialiser la semaine ?')),
      content: Text('${T('Supprime tous les événements (sans récurrence) de la semaine du ')}${DateFormat('d MMM', gLocale).format(weekStart)}${T(' et ses objectifs. Les notes et réglages sont conservés.')}'),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child:  Text(T('Annuler'))),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child:  Text(T('Réinitialiser'))),
      ],
    ),
  );
  if (ok == true) {
    final n = await store.resetWeek(weekStart);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n${T(' élément(s) supprimé(s) de la semaine')}')));
    }
  }
}

/// Boîte de confirmation « tout réinitialiser ».
Future<void> confirmResetAll(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title:  Text(T('Tout réinitialiser ?')),
      content:  Text(T('Supprime tous les événements, notes, objectifs et remet les réglages par défaut. Action irréversible.')),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child:  Text(T('Annuler'))),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child:  Text(T('Tout effacer'))),
      ],
    ),
  );
  if (ok == true) {
    await store.resetAll();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text(T('Application réinitialisée'))));
    }
  }
}

// ------------------------------------------------------------------ MINUTEUR FOCUS

/// Minuteur « focus » par défaut (gratuit) : on choisit une tâche du jour,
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
          // plus de son joué (bruits de gestes uniquement)
          setState(() {
            _running = false;
            _remaining = 0;
          });
          if (mounted) ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text(T('⏰ Temps écoulé !'))));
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
    final today = appNow();
    final day = DateTime(today.year, today.month, today.day);
    final evs = store.eventsOn(day).where((e) => !e.done).toList();
    final tasks = evs.where((e) => e.isTask).toList();
    final timed = evs.where((e) => !e.isTask).toList();
    final accent = currentAccent();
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
             Text(T('MINUTEUR FOCUS'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
            const SizedBox(height: 12),
            // sélection de la tâche
            Wrap(
              spacing: 6,
              children: [
                for (final e in [...timed, ...tasks])
                  ChoiceChip(
                    label: Text('${e.emoji != null ? '${e.emoji} ' : ''}${T(e.title)}'),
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
                FilledButton.icon(icon: Icon(_running ? Icons.pause : Icons.play_arrow), label: Text(_running ? 'Pause' : T('Démarrer')), onPressed: _startPause),
                const SizedBox(width: 10),
                OutlinedButton.icon(icon: const Icon(Icons.restart_alt), label:  Text(T('Reset')), onPressed: _reset),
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
                        title: Text('${e.emoji != null ? '${e.emoji} ' : ''}${T(e.title)}', style: TextStyle(decoration: e.done ? TextDecoration.lineThrough : null)),
                        subtitle: e.isTask ? null : Text(e.startMinutes != null ? fmtMinutes(e.startMinutes!, store.settings.use24hEffective) : ''),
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

/// Panneau « Maintenant » (inspiré de une heuristique maison) :
/// prochain créneau, temps libre restant, charge de la journée,
/// et top des tâches ouvertes (★ d'abord).
void showNowSheet(BuildContext context) {
  final s = store.settings;
  final accent = currentAccent();
  final now = appNow();
  final today = DateTime(now.year, now.month, now.day);
  final todayEvents = store.eventsOn(today);
  final next = nextTimedEventAfter(now, store.visibleEvents);
  final free = freeMinutesUntilNext(now, todayEvents);
  final load = computeDayLoad(today, store.visibleEvents);
  final tops = topTasksNow(store.visibleEvents, now, max: 5);

  String fmtMin(int m) => m >= 60 ? '${m ~/ 60} h ${m % 60 > 0 ? '${m % 60} min' : ''}'.trim() : '$m min';

  final bandLabel = switch (load.band) {
    DayLoadBand.low => T('Légère'),
    DayLoadBand.medium => T('Modérée'),
    DayLoadBand.high => T('Chargée'),
  };
  final bandColor = switch (load.band) {
    DayLoadBand.low => const Color(0xFF22C55E),
    DayLoadBand.medium => const Color(0xFFEAB308),
    DayLoadBand.high => const Color(0xFFEF4444),
  };

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.62,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [accent, accent.withValues(alpha: 0.55)]),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.wb_sunny_outlined, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                         Text(T('Maintenant'), style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                        Text(
                          DateFormat('EEEE d MMMM', gLocale).format(today),
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // prochain créneau + temps libre
                  Row(
                    children: [
                      Expanded(
                        child: _nowCard(
                          context,
                          icon: Icons.next_plan_outlined,
                          title: T('Prochain créneau'),
                          body: next == null
                              ? T('Rien de prévu 🎉')
                              : '${T(next.title)} · ${fmtTime(context, next.startMinutes!, s.use24hEffective)}',
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _nowCard(
                          context,
                          icon: Icons.hourglass_empty,
                          title: T('Temps libre restant'),
                          body: fmtMin(free),
                          color: const Color(0xFF38BDF8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // prochain créneau libre (chercheur de disponibilités 100 % local)
                  Builder(builder: (_) {
                    final slot = findFreeSlots(
                      events: store.visibleEvents,
                      from: now,
                      durationMinutes: 60,
                      daysAhead: 7,
                      startHour: s.gridStartHour,
                      endHour: s.gridEndHour > 0 ? s.gridEndHour : 20,
                      maxResults: 1,
                    ).firstOrNull;
                    return Tooltip(
                      message: T('Créer un bloc à ce créneau (ouvre l’éditeur)'),
                      child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: slot == null ? null : () => showEventEditor(context, store, initialDay: slot.day, initialStartMinutes: slot.startMinutes, onOpenDay: (_) {}),
                      child: _nowCard(
                        context,
                        icon: Icons.event_available,
                        title: T('Prochain créneau libre de 1 h'),
                        body: slot == null
                            ? T('Aucun créneau de 1 h sur 7 jours')
                            : '${DateFormat('EEE d MMM', gLocale).format(slot.day)} · ${fmtTime(context, slot.startMinutes, s.use24hEffective)} – ${fmtTime(context, slot.endMinutes, s.use24hEffective)} (tapoter pour y mettre un bloc)',
                        color: currentAccent(),
                      ),
                    ),
                    );
                  }),
                  const SizedBox(height: 10),
                  // charge de la journée
                  _nowCard(
                    context,
                    icon: Icons.bolt,
                    title: '${T('Charge du jour — ')}$bandLabel',
                    body: '${load.eventCount}${T(' créneau(x) · ')}${fmtMin(load.fixedMinutes)}${T(' planifié · ')}'
                        'plus grand creux ${fmtMin(load.largestGapMinutes)}'
                        '${load.isFragmented ? T(' · journée fragmentée') : ''} · ${load.openTaskCount}${T(' tâche(s) ouverte(s)')}',
                    color: bandColor,
                  ),
                  const SizedBox(height: 14),
                  Text(T('À faire maintenant'), style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  if (tops.isEmpty)
                     Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(T('Aucune tâche ouverte ✨'), style: TextStyle(color: Colors.grey)),
                    )
                  else
                    for (final e in tops)
                      CheckboxListTile(
                        dense: true,
                        value: e.done,
                        onChanged: (_) => store.toggleDone(e.id),
                        secondary: e.priority >= 2
                            ? const Icon(Icons.star, color: Color(0xFFFFB300), size: 18)
                            : null,
                        title: Text(
                          '${e.carried ? '↷ ' : ''}${e.emoji != null ? '${e.emoji} ' : ''}${T(e.title)}',
                          style: TextStyle(decoration: e.done ? TextDecoration.lineThrough : null),
                        ),
                        subtitle: Text(e.date == today ? T('aujourd’hui') : DateFormat('d MMM', gLocale).format(e.date)),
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

Widget _nowCard(BuildContext context, {required IconData icon, required String title, required String body, required Color color}) {
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      border: Border.all(color: color.withValues(alpha: 0.5)),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(child: Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color))),
        ]),
        const SizedBox(height: 4),
        Text(body, style: const TextStyle(fontSize: 13)),
      ],
    ),
  );
}

/// ============================================================================
/// Bloc « rapport de la semaine » dans les statistiques : planifié vs réel,
/// réunions vs focus, tâches accomplies, comparaison semaine précédente.
/// ============================================================================
class _WeekReportBlock extends StatelessWidget {
  const _WeekReportBlock({required this.weekStart});
  final DateTime weekStart;

  @override
  Widget build(BuildContext context) {
    final r = computeWeekReport(weekStart);
    final prev = computeWeekReport(weekStart.subtract(const Duration(days: 7)));
    String pct(int a, int b) => b == 0 ? '—' : '${((a / b) * 100).round()} %';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(T('RAPPORT DE LA SEMAINE'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('${T('Planifié : ')}${fmtDur(r.plannedMinutes)} · ${T('Réel (chronométré) : ')}${fmtDur(r.trackedMinutes)} (${pct(r.trackedMinutes, r.plannedMinutes)})',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        Text('${T('Réunions : ')}${r.meetingsCount} (${fmtDur(r.meetingMinutes)}) · ${T('Focus : ')}${fmtDur(r.focusMinutes)}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        Text('${T('Tâches accomplies : ')}${r.tasksDone}/${r.tasksTotal} (${pct(r.tasksDone, r.tasksTotal)})',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        Text('${T('Semaine précédente : ')}${fmtDur(prev.plannedMinutes)}${T(' planifiées · ')}${fmtDur(prev.trackedMinutes)}${T(' réelles · ')}${prev.meetingsCount}${T(' réunions')}',
            style: const TextStyle(fontSize: 11, color: Colors.grey)),
        Builder(builder: (ctx) {
          final d = compareWeekReports(prev, r);
          String arrow(int v) => v > 0 ? '↑ +$v' : v < 0 ? '↓ $v' : '=';
          return Text('${T('Écart vs semaine précédente : ')}${T('planifié')}${arrow(d.plannedDelta)} min · ${T('réunions')}${arrow(d.meetingDelta)} · ${T('tâches')}${arrow(d.tasksDelta)}', style: const TextStyle(fontSize: 11, color: Colors.grey));
        }),
        const SizedBox(height: 6),
        for (final e in r.plannedByCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value))..take(5))
          Builder(builder: (ctx) {
            final cat = store.categories.where((c) => c.id == e.key).firstOrNull;
            final tr = r.trackedByCategory[e.key] ?? 0;
            final ratio = e.value == 0 ? 0.0 : (tr / e.value).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                SizedBox(
                  width: 92,
                  child: Text(cat?.name ?? T('Sans catégorie'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                ),
                Expanded(
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 8,
                    backgroundColor: (cat != null ? Color(cat.color) : Colors.grey).withValues(alpha: 0.2),
                    valueColor: AlwaysStoppedAnimation(cat != null ? Color(cat.color) : Colors.grey),
                  ),
                ),
                const SizedBox(width: 6),
                Text('${fmtDur(tr)}/${fmtDur(e.value)}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
              ]),
            );
          }),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          key: const ValueKey('copy_week_report'),
          icon: const Icon(Icons.copy, size: 16),
          label: Text(T('Copier le rapport')),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: buildWeekReportText(r, locale: gLocale, delta: compareWeekReports(prev, r))));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Rapport copié ✓'))));
          },
        ),
      ],
    );
  }
}
