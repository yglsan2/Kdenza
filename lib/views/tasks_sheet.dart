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
    _tabs = TabController(length: 3, vsync: this, initialIndex: widget.initialTab);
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
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _RepartitionTab(weekStart: widget.weekStart),
                    _TasksTab(weekStart: widget.weekStart, onOpenDay: widget.onOpenDay),
                    _GoalsTab(weekStart: widget.weekStart),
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
        child: LongPressDraggable<PlannerEvent>(
          data: e,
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dragging ? 0.95 : 0.9),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '${e.emoji != null ? '${e.emoji} ' : ''}${e.title}',
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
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
