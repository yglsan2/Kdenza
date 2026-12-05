import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import 'event_editor.dart';
import 'week_strip.dart';
import 'block_week_view.dart';
import 'tasks_sheet.dart';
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

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = visibleDaysFor(_weekStart, s.daySpan.clamp(1, 7), s.startOfWeek);
    final weekNum = isoWeekNumber(_weekStart.add(const Duration(days: 3)));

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
              // menu compact (responsif) : jours affichés, vue, panneau tâches
              PopupMenuButton<String>(
                tooltip: 'Options de la vue semaine',
                icon: const Icon(Icons.more_vert),
                onSelected: (v) {
                  switch (v) {
                    case 'span7': store.updateSettings(s.copyWith(daySpan: 7)); break;
                    case 'span5': store.updateSettings(s.copyWith(daySpan: 5)); break;
                    case 'span3': store.updateSettings(s.copyWith(daySpan: 3)); break;
                    case 'span2': store.updateSettings(s.copyWith(daySpan: 2)); break;
                    case 'span1': store.updateSettings(s.copyWith(daySpan: 1)); break;
                    case 'layout': store.updateSettings(s.copyWith(weekBlockMode: !s.weekBlockMode)); break;
                    case 'sheet': showTasksSheet(context, _weekStart, widget.onOpenDay); break;
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'span7', child: Text('Semaine — 7 jours ${s.daySpan == 7 ? '✓' : ''}')),
                  PopupMenuItem(value: 'span5', child: Text('5 jours (lun–ven) ${s.daySpan == 5 ? '✓' : ''}')),
                  PopupMenuItem(value: 'span3', child: Text('VSD (ven–dim) ${s.daySpan == 3 ? '✓' : ''}')),
                  PopupMenuItem(value: 'span2', child: Text('Week-end (sam–dim) ${s.daySpan == 2 ? '✓' : ''}')),
                  PopupMenuItem(value: 'span1', child: Text('1 jour ${s.daySpan == 1 ? '✓' : ''}')),
                  const PopupMenuDivider(),
                  PopupMenuItem(value: 'layout', child: Text(s.weekBlockMode ? 'Vue colonnes' : 'Vue time-blocking (blocs)')),
                  const PopupMenuDivider(),
                  const PopupMenuItem(value: 'sheet', child: Text('Répartition · Tâches · Objectifs')),
                ],
              ),
            ],
          ),
        ),
        // bandeau de petits rectangles colorés, un par jour (mécanique Wickely)
        WeekStrip(weekStart: _weekStart, onOpenDay: widget.onOpenDay),
        // bandeau répartition façon Aviniti : temps prévu par catégorie cette semaine
        CategoryStrip(weekStart: _weekStart, onOpenDay: widget.onOpenDay),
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

/// Bandeau façon Aviniti : une pastille colorée par catégorie avec le temps
/// prévu cette semaine (« Pro · 6 h »). Un tap ouvre l'onglet RÉPARTITION
/// du panneau bas ; la petite icône drapeau ouvre l'onglet OBJECTIFS.
class CategoryStrip extends StatelessWidget {
  const CategoryStrip({super.key, required this.weekStart, required this.onOpenDay});

  final DateTime weekStart;
  final void Function(DateTime) onOpenDay;

  @override
  Widget build(BuildContext context) {
    final totals = categoryMinutesOfWeek(store, weekStart);
    final entries = totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        children: [
          if (entries.isEmpty)
            Text(
              'Aucune activité cette semaine — touchez un créneau de la grille pour planifier',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontStyle: FontStyle.italic),
            )
          else
            for (final e in entries)
              Builder(builder: (context) {
                final cat = store.categories.where((c) => c.id == e.key).firstOrNull;
                final color = cat != null ? Color(cat.color) : const Color(0xFF90A4AE);
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => showTasksSheet(context, weekStart, onOpenDay, initialTab: 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: dark ? 0.9 : 0.85),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '${cat?.name ?? 'Sans catégorie'} · ${fmtDur(e.value)}',
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                );
              }),
          IconButton(
            tooltip: 'Objectifs de la semaine',
            iconSize: 17,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.flag_outlined, color: Color(store.settings.accentColor)),
            onPressed: () => showTasksSheet(context, weekStart, onOpenDay, initialTab: 2),
          ),
        ],
      ),
    );
  }
}
