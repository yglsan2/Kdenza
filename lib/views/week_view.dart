import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import 'event_editor.dart';
import 'week_strip.dart';
import 'block_week_view.dart';
import 'widgets.dart';

/// Clé du RepaintBoundary de la vue semaine (pour l'export PNG).
final weekBoundaryKey = GlobalKey();

/// Vue semaine façon planner papier : toute la semaine (ou 4/2/1 jours) sur
/// un écran, en-têtes pastel, pastilles colorées, objectifs de la semaine,
/// ajout rapide « + » par jour et glisser-déposer d'un jour à l'autre.
class WeekView extends StatefulWidget {
  const WeekView({super.key, required this.onOpenDay});

  final void Function(DateTime day) onOpenDay;

  @override
  State<WeekView> createState() => _WeekViewState();
}

class _WeekViewState extends State<WeekView> {
  late DateTime _weekStart;

  @override
  void initState() {
    super.initState();
    _weekStart = startOfWeekFor(DateTime.now(), store.settings.startOfWeek);
  }

  void _shift(int weeks) {
    setState(() => _weekStart = _weekStart.add(Duration(days: 7 * weeks)));
  }

  Future<void> _editGoals() async {
    final controller = TextEditingController(text: store.weekGoalFor(_weekStart));
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Objectifs de la semaine'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          autofocus: true,
          decoration: const InputDecoration(hintText: '3 objectifs pour cette semaine…', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              store.setWeekGoal(_weekStart, controller.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final span = s.daySpan.clamp(1, 7);
    final days = List.generate(span, (i) => _weekStart.add(Duration(days: i)));
    final weekNum = isoWeekNumber(_weekStart.add(const Duration(days: 3)));
    final goal = store.weekGoalFor(_weekStart);

    return Column(
      children: [
        // barre de navigation semaine
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _weekStart = startOfWeekFor(DateTime.now(), s.startOfWeek)),
                  child: Column(
                    children: [
                      Text(
                        s.showWeekNumber
                            ? 'Semaine $weekNum · ${DateFormat('d MMM', 'fr').format(days.first)} – ${DateFormat('d MMM', 'fr').format(days.last)}'
                            : '${DateFormat('d MMM', 'fr').format(days.first)} – ${DateFormat('d MMM', 'fr').format(days.last)}',
                        style: Theme.of(context).textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      Text('toucher pour aujourd’hui', style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
                    ],
                  ),
                ),
              ),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
              IconButton(
                tooltip: s.weekBlockMode ? 'Vue colonnes' : 'Vue time-blocking (blocs sur la ligne de temps)',
                icon: Icon(s.weekBlockMode ? Icons.view_column : Icons.view_agenda),
                onPressed: () => store.updateSettings(s.copyWith(weekBlockMode: !s.weekBlockMode)),
              ),
            ],
          ),
        ),
        // bandeau de petits rectangles colorés, un par jour (mécanique Wickely)
        WeekStrip(weekStart: _weekStart, onOpenDay: widget.onOpenDay),
        // objectifs de la semaine (case « goals » du planner papier)
        InkWell(
          onTap: _editGoals,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Color(s.accentColor).withValues(alpha: 0.10),
              border: Border.all(color: Color(s.accentColor).withValues(alpha: 0.45)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.flag_outlined, size: 16, color: Color(s.accentColor)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    goal.isEmpty ? 'Objectifs de la semaine… (toucher pour définir)' : goal,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12 * s.fontScale,
                      fontStyle: goal.isEmpty ? FontStyle.italic : FontStyle.normal,
                      color: goal.isEmpty ? Colors.grey : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        // les jours (dans un RepaintBoundary pour pouvoir exporter en image)
        Expanded(
          child: RepaintBoundary(
            key: weekBoundaryKey,
            child: s.weekBlockMode
                ? BlockWeekGrid(weekStart: _weekStart, onOpenDay: widget.onOpenDay)
                : Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final d in days)
                Expanded(
                  child: _DayColumn(
                    day: d,
                    isToday: d == today,
                    onOpenDay: widget.onOpenDay,
                  ),
                ),
            ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({required this.day, required this.isToday, required this.onOpenDay});

  final DateTime day;
  final bool isToday;
  final void Function(DateTime) onOpenDay;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final events = store.eventsOn(day);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = Color(s.accentColor);
    // la carte prend la couleur du jour (code couleur personnalisable)
    final cardTint = s.weekdayColor(day.weekday);
    return DragTarget<PlannerEvent>(
      onAcceptWithDetails: (details) {
        if (details.data.date != day) {
          store.moveEventTo(details.data.id, day);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('« ${details.data.title} » déplacé au ${DateFormat('d MMM', 'fr').format(day)}'), duration: const Duration(seconds: 2)),
          );
        }
      },
      builder: (context, candidate, rejected) {
        final hovering = candidate.isNotEmpty;
        return InkWell(
          onTap: () => onOpenDay(day),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            margin: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: isToday
                  ? accent.withValues(alpha: dark ? 0.30 : 0.18)
                  : hovering
                      ? accent.withValues(alpha: 0.10)
                      : dark
                          ? Color(cardTint).withValues(alpha: 1).withValues(alpha: 0.06)
                          : Color(cardTint).withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(14),
              border: isToday ? Border.all(color: accent, width: 1.5) : null,
            ),
            child: Column(
              children: [
                // en-tête du jour pastel + bouton d'ajout rapide
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    // bandeau plein de la couleur du jour, façon bloc Wickely
                    color: Color(cardTint),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Column(
                        children: [
                          Text(
                            DateFormat('E', 'fr').format(day).substring(0, 3).toUpperCase(),
                            style: TextStyle(fontSize: 10 * s.fontScale, color: Colors.white.withValues(alpha: 0.9), fontWeight: FontWeight.w700),
                          ),
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: isToday ? Colors.white : Colors.white.withValues(alpha: 0.25),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${day.day}',
                                style: TextStyle(
                                  fontSize: 13 * s.fontScale,
                                  fontWeight: FontWeight.bold,
                                  color: isToday ? Color(cardTint) : Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      // ajout rapide : + une tâche ce jour-là
                      IconButton(
                        tooltip: 'Ajouter à ce jour',
                        iconSize: 18,
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.add_circle_outline, color: Colors.white),
                        onPressed: () => showEventEditor(context, store, initialDay: day, onOpenDay: onOpenDay),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                // événements du jour (glissables)
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    children: [
                      for (final e in events)
                        LongPressDraggable<PlannerEvent>(
                          data: e,
                          feedback: Material(
                            elevation: 4,
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(width: 120, child: EventTile(event: e, store: store, compact: true)),
                          ),
                          childWhenDragging: Opacity(opacity: 0.3, child: EventTile(event: e, store: store, compact: true)),
                          child: EventTile(
                            event: e,
                            store: store,
                            compact: true,
                            onTap: () => showEventEditor(context, store, event: e, onOpenDay: onOpenDay),
                          ),
                        ),
                      if (events.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(6),
                          child: Text('+', style: TextStyle(color: Colors.grey)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
