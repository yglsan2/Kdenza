import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import 'event_editor.dart';

/// Panneau bas façon Aviniti, **entièrement gratuit** (chez Aviniti, la
/// récurrence avancée, les objectifs et le partage sont payants) :
/// 3 onglets — RÉPARTITION (temps prévu par catégorie cette semaine),
/// TÂCHES (tâches non planifiées, par catégorie, en chips colorées à
/// glisser sur la grille pour les planifier), OBJECTIFS (objectifs de la
/// semaine + bilan).
void showTasksSheet(
  BuildContext context,
  DateTime weekStart,
  void Function(DateTime) onOpenDay, {
  int initialTab = 1,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    // ListenableBuilder : le panneau se rafraîchit dès qu'une tâche est éditée/cochée
    builder: (_) => ListenableBuilder(
      listenable: store,
      builder: (_, __) => _TasksSheet(weekStart: weekStart, onOpenDay: onOpenDay, initialTab: initialTab),
    ),
  );
}

/// Formate une durée en minutes façon Aviniti : « 7 h 30 », « 45 min ».
String fmtDur(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '$h h';
  return '$h h ${m.toString().padLeft(2, '0')}';
}

/// Temps planifié (en minutes) par catégorie sur la semaine [weekStart..+7[.
Map<String, int> categoryMinutesOfWeek(PlannerStore store, DateTime weekStart) {
  final out = <String, int>{};
  for (final e in store.eventsBetween(weekStart, weekStart.add(const Duration(days: 7)))) {
    if (e.isTask || e.startMinutes == null) continue;
    final dur = (e.endMinutes ?? (e.startMinutes! + 60)) - e.startMinutes!;
    if (dur <= 0) continue;
    out[e.categoryId ?? ''] = (out[e.categoryId ?? ''] ?? 0) + dur;
  }
  return out;
}

class _TasksSheet extends StatefulWidget {
  const _TasksSheet({required this.weekStart, required this.onOpenDay, required this.initialTab});

  final DateTime weekStart;
  final void Function(DateTime) onOpenDay;
  final int initialTab;

  @override
  State<_TasksSheet> createState() => _TasksSheetState();
}

class _TasksSheetState extends State<_TasksSheet> with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this, initialIndex: widget.initialTab.clamp(0, 3));
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Color(store.settings.accentColor);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.62,
          child: Column(
            children: [
              // poignée
              Container(
                margin: const EdgeInsets.only(top: 8),
                width: 42,
                height: 4,
                decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(2)),
              ),
              TabBar(
                controller: _tabs,
                labelColor: accent,
                indicatorColor: accent,
                tabs: const [
                  Tab(text: 'RÉPARTITION'),
                  Tab(text: 'TÂCHES'),
                  Tab(text: 'OBJECTIFS'),
                  Tab(text: 'HABITUDES'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _RepartitionTab(weekStart: widget.weekStart),
                    _TasksTab(weekStart: widget.weekStart, onOpenDay: widget.onOpenDay),
                    _GoalsTab(weekStart: widget.weekStart),
                    const _HabitsTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ RÉPARTITION

class _RepartitionTab extends StatelessWidget {
  const _RepartitionTab({required this.weekStart});
  final DateTime weekStart;

  @override
  Widget build(BuildContext context) {
    final totals = categoryMinutesOfWeek(store, weekStart);
    final max = totals.values.isEmpty ? 1 : totals.values.reduce((a, b) => a > b ? a : b);
    final rows = totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        if (rows.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('Aucune activité planifiée cette semaine.\nTouchez un créneau de la grille pour en ajouter.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
          ),
        for (final e in rows)
          Builder(builder: (context) {
            final cat = store.categories.where((c) => c.id == e.key).firstOrNull;
            final color = cat != null ? Color(cat.color) : const Color(0xFF90A4AE);
            final name = cat?.name ?? 'Sans catégorie';
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      const Spacer(),
                      Text(fmtDur(e.value), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: e.value / max,
                      minHeight: 6,
                      color: color,
                      backgroundColor: color.withValues(alpha: 0.18),
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

// ------------------------------------------------------------------ TÂCHES

class _TasksTab extends StatelessWidget {
  const _TasksTab({required this.weekStart, required this.onOpenDay});
  final DateTime weekStart;
  final void Function(DateTime) onOpenDay;

  @override
  Widget build(BuildContext context) {
    final tasks = store.events.where((e) => e.isTask && !e.done).toList();
    final doneCount = store.events.where((e) => e.isTask && e.done).length;
    final groups = <String, List<PlannerEvent>>{};
    for (final t in tasks) {
      groups.putIfAbsent(t.categoryId ?? '', () => []).add(t);
    }
    // groupes dans l'ordre des catégories, puis « sans catégorie »
    final orderedIds = [...store.categories.map((c) => c.id), if (groups.containsKey('')) ''];

    Widget chip(PlannerEvent e) {
      final cat = store.categoryOf(e);
      final color = e.customColor != null ? Color(e.customColor!) : (cat != null ? Color(cat.color) : const Color(0xFF90A4AE));
      return Padding(
        padding: const EdgeInsets.only(right: 8, bottom: 8),
        child: LongPressDraggable<DragPayload>(
          data: DragPayload(e),
          feedback: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(20),
            child: _chipBody(e, color, dragging: true),
          ),
          childWhenDragging: Opacity(opacity: 0.35, child: _chipBody(e, color)),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => showEventEditor(context, store, event: e, onOpenDay: onOpenDay),
            child: _chipBody(e, color),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        Row(
          children: [
            const Text('Aglisser sur la grille = planifier', style: TextStyle(fontSize: 11, color: Colors.grey)),
            const Spacer(),
            FilledButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Tâche'),
              onPressed: () => showEventEditor(context, store, initialDay: weekStart, onOpenDay: onOpenDay),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (tasks.isEmpty && doneCount == 0)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('Aucune tâche pour le moment.', style: TextStyle(color: Colors.grey)),
          ),
        for (final id in orderedIds)
          if (groups[id] != null && groups[id]!.isNotEmpty)
            Builder(builder: (context) {
              final cat = store.categories.where((c) => c.id == id).firstOrNull;
              final name = cat?.name ?? 'Sans catégorie';
              final color = cat != null ? Color(cat.color) : const Color(0xFF90A4AE);
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(name.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Ajouter une tâche « $name »',
                          iconSize: 18,
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: () => showEventEditor(context, store, initialDay: weekStart, initialCategoryId: id.isEmpty ? null : id, onOpenDay: onOpenDay),
                        ),
                      ],
                    ),
                    Wrap(children: [for (final e in groups[id]!) chip(e)]),
                  ],
                ),
              );
            }),
        if (doneCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('$doneCount tâche(s) accomplie(s) — cochées dans la vue Jour.', style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ),
      ],
    );
  }

  Widget _chipBody(PlannerEvent e, Color color, {bool dragging = false}) {
    // chip-tâche soignée : pilule colorée, liseré clair, pastille coche à gauche
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withValues(alpha: dragging ? 1 : 0.95), color.withValues(alpha: dragging ? 0.85 : 0.8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 0.8),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.6),
              color: Colors.transparent,
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              '${e.emoji != null ? '${e.emoji} ' : ''}${e.title}',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ OBJECTIFS

class _GoalsTab extends StatefulWidget {
  const _GoalsTab({required this.weekStart});
  final DateTime weekStart;

  @override
  State<_GoalsTab> createState() => _GoalsTabState();
}

class _GoalsTabState extends State<_GoalsTab> {
  late TextEditingController _goal;

  @override
  void initState() {
    super.initState();
    _goal = TextEditingController(text: store.weekGoalFor(widget.weekStart));
  }

  @override
  void dispose() {
    _goal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final weekEnd = widget.weekStart.add(const Duration(days: 6));
    final weekEvents = store.eventsBetween(widget.weekStart, widget.weekStart.add(const Duration(days: 7)));
    final done = weekEvents.where((e) => e.done).length;
    final planned = weekEvents.where((e) => !e.isTask).length;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        const Text('OBJECTIFS DE LA SEMAINE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        TextField(
          controller: _goal,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: '3 objectifs pour cette semaine…',
            border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
          ),
          onChanged: (v) => store.setWeekGoal(widget.weekStart, v),
        ),
        const SizedBox(height: 16),
        Text(
          'Semaine du ${DateFormat('d MMM', 'fr').format(widget.weekStart)} au ${DateFormat('d MMM', 'fr').format(weekEnd)}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        _stat(Icons.event_available, '$planned activité(s) planifiée(s)'),
        _stat(Icons.check_circle_outline, '$done tâche(s) accomplie(s)'),
        const SizedBox(height: 16),
        const Text('OBJECTIFS CHIFFRÉS PAR CATÉGORIE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Builder(builder: (context) {
          final totals = categoryMinutesOfWeek(store, widget.weekStart);
          final targets = store.weekCatGoalsFor(widget.weekStart);
          return Column(
            children: [
              for (final c in store.categories)
                Builder(builder: (context) {
                  final color = Color(c.color);
                  final done = totals[c.id] ?? 0;
                  final target = targets[c.id] ?? 0;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                            const SizedBox(width: 8),
                            Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            const Spacer(),
                            Text('${fmtDur(done)}${target > 0 ? ' / ${fmtDur(target)}' : ''}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                            const SizedBox(width: 8),
                            DropdownButton<int>(
                              value: target,
                              underline: const SizedBox.shrink(),
                              items: [0, 60, 120, 180, 240, 300, 360, 480, 600, 720]
                                  .map((m) => DropdownMenuItem(value: m, child: Text(m == 0 ? 'sans cible' : fmtDur(m))))
                                  .toList(),
                              onChanged: (v) => v != null ? store.setWeekCatGoal(widget.weekStart, c.id, v) : null,
                            ),
                          ],
                        ),
                        if (target > 0) ...[
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (done / target).clamp(0, 1),
                              minHeight: 6,
                              color: color,
                              backgroundColor: color.withValues(alpha: 0.18),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
            ],
          );
        }),
      ],
    );
  }

  Widget _stat(IconData icon, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [Icon(icon, size: 18), const SizedBox(width: 8), Text(label)]),
    );
  }
}

// ------------------------------------------------------------------ HABITUDES

/// Onglet Habitudes façon Aviniti (gratuit chez nous) : case du jour,
/// série 🔥, record, et pastilles des 7 derniers jours.
class _HabitsTab extends StatelessWidget {
  const _HabitsTab();

  @override
  Widget build(BuildContext context) {
    final habits = store.habits;
    final today = DateTime.now();
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        Row(
          children: [
            const Text('Coche chaque jour pour entretenir la série 🔥', style: TextStyle(fontSize: 11, color: Colors.grey)),
            const Spacer(),
            FilledButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Habitude'),
              onPressed: () => _addHabit(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (habits.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('Aucune habitude. Ex. : « Boire 2 L d’eau », « Méditer », « Étirements ».', style: TextStyle(color: Colors.grey)),
          ),
        for (final h in habits)
          Builder(builder: (context) {
            final color = Color(h.color);
            final doneToday = store.habitDoneToday(h.id);
            final streak = store.habitStreak(h.id);
            final record = store.habitRecord(h.id);
            // pastilles des 7 derniers jours (aujourd’hui à droite)
            final dots = List.generate(7, (i) {
              final d = today.subtract(Duration(days: 6 - i));
              return store.habitDoneOn(h.id, d);
            });
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  Checkbox(
                    value: doneToday,
                    fillColor: WidgetStateProperty.all(color),
                    onChanged: (_) => store.toggleHabitToday(h.id),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${h.emoji != null ? '${h.emoji} ' : ''}${h.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        Row(
                          children: [
                            for (final b in dots)
                              Container(
                                width: 7, height: 7,
                                margin: const EdgeInsets.only(right: 3, top: 3),
                                decoration: BoxDecoration(color: b ? color : color.withValues(alpha: 0.2), shape: BoxShape.circle),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('🔥 $streak', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('record $record', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: () => store.removeHabit(h.id),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Future<void> _addHabit(BuildContext context) async {
    final name = TextEditingController();
    var color = store.settings.accentColor;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSt) {
        return AlertDialog(
          title: const Text('Nouvelle habitude'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Nom (ex. Boire 2 L d’eau)')),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [0xFFFB8C00, 0xFF43A047, 0xFF1E88E5, 0xFF8E24AA, 0xFFE53935, 0xFF00ACC1, 0xFF90A4AE]
                    .map((c) => GestureDetector(
                          onTap: () => setSt(() => color = c),
                          child: CircleAvatar(radius: 12, backgroundColor: Color(c), child: c == color ? const Icon(Icons.check, size: 14, color: Colors.white) : null),
                        ))
                    .toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isNotEmpty) {
                  store.addHabit(Habit(id: DateTime.now().millisecondsSinceEpoch.toString(), name: name.text.trim(), color: color));
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('Ajouter'),
            ),
          ],
        );
      }),
    );
  }
}

/// Jauge circulaire façon Aviniti : anneau de progression « 7 h 30 / 8 h »
/// pour une catégorie donnée sur la semaine.
void showCategoryRing(BuildContext context, String categoryId, DateTime weekStart) {
  final cat = store.categories.where((c) => c.id == categoryId).firstOrNull;
  final color = cat != null ? Color(cat.color) : const Color(0xFF90A4AE);
  final done = categoryMinutesOfWeek(store, weekStart)[categoryId] ?? 0;
  final target = store.weekCatGoalsFor(weekStart)[categoryId] ?? 0;
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 150,
            height: 150,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: target > 0 ? (done / target).clamp(0.0, 1.0) : 0,
                  strokeWidth: 12,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.15),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(fmtDur(done), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                    Text(target > 0 ? '/ ${fmtDur(target)}' : 'prévu', style: const TextStyle(fontSize: 14, color: Colors.grey)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(cat?.name ?? 'Sans catégorie', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Fermer')),
      ],
    ),
  );
}
