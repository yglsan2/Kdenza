import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import 'event_editor.dart';
import 'color_picker.dart';
import '../sounds.dart';
import 'tasks_extra_tabs.dart';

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
    _tabs = TabController(length: 7, vsync: this, initialIndex: widget.initialTab.clamp(0, 6));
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
                isScrollable: true,
                tabs: const [
                  Tab(text: 'RÉPARTITION DU TEMPS'),
                  Tab(text: 'TÂCHES'),
                  Tab(text: 'OBJECTIFS & ROUTINES'),
                  Tab(text: 'FACTURES'),
                  Tab(text: 'ANNIVERSAIRES'),
                  Tab(text: 'SEMAINES TYPES'),
                  Tab(text: 'RAPPELS'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _RepartitionTab(weekStart: widget.weekStart),
                    _TasksTab(weekStart: widget.weekStart, onOpenDay: widget.onOpenDay),
                    _GoalsTab(weekStart: widget.weekStart),
                    const _MiscTab(kind: 'facture', title: 'Factures'),
                    const _MiscTab(kind: 'anniversaire', title: 'Anniversaires'),
                    WeekTemplatesTab(weekStart: widget.weekStart),
                    const RemindersTab(),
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
            const Text('Glisser sur la grille = planifier', style: TextStyle(fontSize: 11, color: Colors.grey)),
            const Spacer(),
            // gros bouton CRÉER : éditer à la main une tâche personnalisée
            FilledButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('CRÉER'),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12)),
              onPressed: () => showEventEditor(context, store, initialDay: weekStart, onOpenDay: onOpenDay),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // tâches habituelles prédéfinies (sélectionnables, personnalisables au appui long)
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final t in defaultTaskChips)
              GestureDetector(
                onLongPress: () => _editTaskChip(context, t),
                child: ActionChip(
                  avatar: CircleAvatar(radius: 7, backgroundColor: Color(t.color)),
                  label: Text('${t.emoji} ${t.name}', style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _quickTaskFromChip(context, t, weekStart, onOpenDay),
                ),
              ),
            ActionChip(
              avatar: const Icon(Icons.add, size: 12),
              label: const Text('Autre…', style: TextStyle(fontSize: 11)),
              visualDensity: VisualDensity.compact,
              onPressed: () => showEventEditor(context, store, initialDay: weekStart, onOpenDay: onOpenDay),
            ),
          ],
        ),
        const SizedBox(height: 10),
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
        // objectif du jour
        Builder(builder: (context) {
          final today = DateTime.now();
          final dk = '${today.year}-${today.month}-${today.day}';
          final dayGoal = store.monthGoals['day:$dk'] ?? '';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('OBJECTIF DU JOUR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              TextField(
                controller: TextEditingController(text: dayGoal),
                decoration: const InputDecoration(hintText: 'Aujourd’hui, mon objectif…', border: OutlineInputBorder(), isDense: true),
                onChanged: (v) => store.setMonthGoal('day:$dk', v),
              ),
              const SizedBox(height: 12),
            ],
          );
        }),
        // objectif du mois
        Builder(builder: (context) {
          final now = DateTime.now();
          final mk = '${now.year}-${now.month.toString().padLeft(2, '0')}';
          final mg = store.monthGoals[mk] ?? '';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('OBJECTIF DU MOIS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              TextField(
                controller: TextEditingController(text: mg),
                decoration: InputDecoration(hintText: 'Mon objectif de ${DateFormat('MMMM', 'fr').format(now)}…', border: const OutlineInputBorder(), isDense: true),
                onChanged: (v) => store.setMonthGoal(mk, v),
              ),
              const SizedBox(height: 12),
            ],
          );
        }),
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
        const SizedBox(height: 16),
        // ---------------- ROUTINES (habitudes) ----------------
        Row(
          children: [
            const Text('ROUTINES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
            const Spacer(),
            FilledButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Nouvelle routine'),
              onPressed: () => _addRoutineDialog(context),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // routines prédéfinies, sélectionnables en un tap
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final r in const [('🧘', 'Méditation'), ('🏃', 'Sport'), ('📚', 'Lecture'), ('💧', 'Boire de l’eau'), ('😴', 'Dormir tôt'), ('📵', 'Soir sans écran')])
              ActionChip(
                label: Text('${r.$1} ${r.$2}', style: const TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  if (!store.habits.any((h) => h.name == r.$2)) {
                    store.addHabit(Habit(id: 'h_${r.$2.hashCode.abs()}', name: r.$2, emoji: r.$1));
                  }
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (store.habits.isEmpty)
          const Text('Aucune routine. Choisissez une routine prédéfinie ou créez la vôtre.', style: TextStyle(color: Colors.grey, fontSize: 12))
        else
          for (final h in store.habits)
            CheckboxListTile(
              dense: true,
              value: store.habitDoneToday(h.id),
              onChanged: (_) => store.toggleHabitToday(h.id),
              title: Text('${h.emoji != null ? '${h.emoji} ' : ''}${h.name}', style: const TextStyle(fontSize: 13)),
              subtitle: Text('série ${store.habitStreak(h.id)} 🔥 · record ${store.habitRecord(h.id)}'),
              secondary: IconButton(
                icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                onPressed: () => store.removeHabit(h.id),
              ),
            ),
      ],
    );
  }

  /// Boîte de dialogue « Nouvelle routine » (nom + emoji au choix).
  Future<void> _addRoutineDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    var emoji = '✅';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Nouvelle routine'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'Nom de la routine')),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  for (final e in const ['✅', '🧘', '🏃', '📚', '💧', '😴', '📵', '🦷', '💊', '🎯'])
                    GestureDetector(
                      onTap: () => setState(() => emoji = e),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: emoji == e ? Border.all(color: Colors.deepPurple) : null,
                        ),
                        child: Text(e, style: const TextStyle(fontSize: 18)),
                      ),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            FilledButton(
              onPressed: () {
                if (ctrl.text.trim().isNotEmpty) {
                  store.addHabit(Habit(id: 'h_${DateTime.now().microsecondsSinceEpoch}', name: ctrl.text.trim(), emoji: emoji));
                }
                Navigator.pop(ctx);
              },
              child: const Text('Créer'),
            ),
          ],
        ),
      ),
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

// -------------------------------------------------- tâches prédéfinies (chips)

/// Tâches habituelles prédéfinies, sélectionnables, personnalisables (couleur,
/// sonnerie) au appui long, supprimables.
class TaskChip {
  const TaskChip(this.name, this.emoji, this.color);
  final String name;
  final String emoji;
  final int color;
}

const defaultTaskChips = <TaskChip>[
  TaskChip('Travail', '💼', 0xFFEA580C),
  TaskChip('Sport', '🏃', 0xFF16A34A),
  TaskChip('Lectures', '📚', 0xFF7C3AED),
  TaskChip('Piscine', '🏊', 0xFF0EA5E9),
  TaskChip('Épicerie', '🛒', 0xFF2563EB),
  TaskChip('RDV', '📅', 0xFF9F1239),
  TaskChip('Entretien d’embauche', '🤝', 0xFFDB2777),
  TaskChip('Ménage', '🧹', 0xFF0D9488),
  TaskChip('Shopping', '🛍️', 0xFFEA580C),
  TaskChip('Coiffeur', '💇', 0xFF7C3AED),
  TaskChip('Courses alimentaires', '🧺', 0xFF16A34A),
  TaskChip('Courses', '🛒', 0xFF2563EB),
];

/// Crée rapidement une tâche à partir d'un chip prédéfini (catégorie créée si besoin).
Future<void> _quickTaskFromChip(BuildContext context, TaskChip t, DateTime weekStart, void Function(DateTime) onOpenDay) async {
  var cat = store.categories.where((c) => c.name.toLowerCase() == t.name.toLowerCase()).firstOrNull;
  cat ??= await () async {
    final c = Category(id: 'cat_${t.name.hashCode.abs()}', name: t.name, color: t.color);
    await store.addCategory(c);
    return c;
  }();
  await showEventEditor(context, store, initialDay: weekStart, initialCategoryId: cat.id, onOpenDay: onOpenDay);
}

/// Appui long sur un chip : modifier (renommer, couleur, sonnerie) ou supprimer la catégorie.
Future<void> _editTaskChip(BuildContext context, TaskChip t) async {
  final cat = store.categories.where((c) => c.name.toLowerCase() == t.name.toLowerCase()).firstOrNull;
  if (cat == null) return;
  final name = TextEditingController(text: cat.name);
  var color = cat.color;
  var sound = cat.sound;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text('Modifier « ${cat.name} »'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom')),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final c in const [0xFFEA580C, 0xFF16A34A, 0xFF7C3AED, 0xFF0EA5E9, 0xFF2563EB, 0xFF9F1239, 0xFFDB2777, 0xFF0D9488, 0xFF90A4AE])
                  GestureDetector(
                    onTap: () => setState(() => color = c),
                    child: CircleAvatar(radius: 12, backgroundColor: Color(c), child: color == c ? const Icon(Icons.check, size: 14, color: Colors.white) : null),
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.colorize, size: 14),
                  label: const Text('Pipette…'),
                  onPressed: () async {
                    final picked = await showColorPickerDialog(ctx, initial: color, title: 'Couleur de la tâche');
                    if (picked != null) setState(() => color = picked);
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: sound.isEmpty ? '' : sound,
              decoration: const InputDecoration(labelText: 'Sonnerie (défaut = celle de l’app)', isDense: true),
              items: [
                const DropdownMenuItem(value: '', child: Text('Celle de l’app')),
                for (final s in availableSounds.entries) DropdownMenuItem(value: s.key, child: Text(s.value)),
              ],
              onChanged: (v) => setState(() => sound = v ?? ''),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () { store.removeCategory(cat.id); Navigator.pop(ctx); },
            child: const Text('Supprimer', style: TextStyle(color: Colors.redAccent)),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              store.updateCategory(cat.copyWith(name: name.text.trim(), color: color, sound: sound));
              Navigator.pop(ctx);
            },
            child: const Text('Modifier'),
          ),
        ],
      ),
    ),
  );
}

// -------------------------------------------------- onglet FACTURES / ANNIVERSAIRES

class _MiscTab extends StatelessWidget {
  const _MiscTab({required this.kind, required this.title});
  final String kind;
  final String title;

  @override
  Widget build(BuildContext context) {
    final items = store.misc.where((m) => m.kind == kind).toList()
      ..sort((a, b) => (a.date ?? DateTime(2100)).compareTo(b.date ?? DateTime(2100)));
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        Row(
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            const Spacer(),
            FilledButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: Text('Ajouter'),
              onPressed: () => _addMisc(context, kind),
            ),
          ],
        ),
        if (items.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Text('Rien pour le moment.', style: TextStyle(color: Colors.grey))),
        for (final m in items)
          CheckboxListTile(
            value: m.done,
            onChanged: (_) => store.toggleMiscDone(m.id),
            title: Text(m.title, style: TextStyle(decoration: m.done ? TextDecoration.lineThrough : null)),
            subtitle: Text([
              if (m.amount != null) '${m.amount!.toStringAsFixed(2)} €',
              if (m.date != null) DateFormat('d MMM yyyy', 'fr').format(m.date!),
            ].join(' · ')),
            secondary: IconButton(
              icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
              onPressed: () => store.removeMisc(m.id),
            ),
          ),
      ],
    );
  }

  Future<void> _addMisc(BuildContext context, String kind) async {
    final title = TextEditingController();
    final amount = TextEditingController();
    DateTime? date;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(kind == 'facture' ? 'Nouvelle facture' : 'Nouvel anniversaire'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: title, autofocus: true, decoration: InputDecoration(labelText: kind == 'facture' ? 'Nom (ex. Électricité)' : 'Prénom + nom')),
              if (kind == 'facture') TextField(controller: amount, decoration: const InputDecoration(labelText: 'Montant (€)'), keyboardType: TextInputType.number),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Text(date == null ? 'Date' : DateFormat('d MMM yyyy', 'fr').format(date!)),
                onPressed: () async {
                  final p = await showDatePicker(context: ctx, initialDate: date ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('fr'));
                  if (p != null) setState(() => date = p);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            FilledButton(
              onPressed: () {
                if (title.text.trim().isEmpty) return;
                store.addMisc(MiscItem(
                  id: 'm_${DateTime.now().microsecondsSinceEpoch}',
                  title: title.text.trim(),
                  kind: kind,
                  amount: kind == 'facture' ? double.tryParse(amount.text.replaceAll(',', '.')) : null,
                  date: date,
                ));
                Navigator.pop(ctx);
              },
              child: const Text('Ajouter'),
            ),
          ],
        ),
      ),
    );
  }
}
