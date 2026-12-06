import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import 'event_editor.dart';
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
                    case 'layout': store.updateSettings(s.copyWith(weekBlockMode: !s.weekBlockMode)); break;
                    case 'sheet': showTasksSheet(context, _weekStart, widget.onOpenDay); break;
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'layout', child: Text(s.weekBlockMode ? 'Vue colonnes' : 'Vue time-blocking (blocs)')),
                  const PopupMenuDivider(),
                  const PopupMenuItem(value: 'sheet', child: Text('Répartition · Tâches · Objectifs')),
                ],
              ),
            ],
          ),
        ),
        // sélecteur de vue visible : 7 j / 5 j / VSD / week-end / 1 jour
        SpanSwitcher(weekStart: _weekStart),
        // bandeau répartition façon Aviniti : temps prévu par catégorie cette semaine
        // (le bandeau de rectangles de jours est supprimé : la grille affiche déjà
        // les 7 jours en pastilles colorées, pas de double affichage)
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

/// Sélecteur de présentation de la semaine, toujours visible :
/// **7 j** (semaine), **5 j** (lun–ven), **VSD** (ven–dim), **WE** (sam–dim), **1 j**.
/// Un tap change immédiatement le nombre de jours affichés.
class SpanSwitcher extends StatelessWidget {
  const SpanSwitcher({super.key, required this.weekStart});

  final DateTime weekStart;

  static const _items = <int, String>{
    7: '7 j',
    5: '5 j',
    3: 'VSD',
    2: 'WE',
    1: '1 j',
  };

  static const _tooltips = <int, String>{
    7: 'Semaine complète — 7 jours',
    5: '5 jours — lundi au vendredi',
    3: 'VSD — vendredi, samedi, dimanche',
    2: 'Week-end — samedi et dimanche',
    1: 'Un seul jour',
  };

  @override
  Widget build(BuildContext context) {
    // ListenableBuilder local : le sélecteur se met à jour immédiatement au clic
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.settings;
        final dark = Theme.of(context).brightness == Brightness.dark;
        final accent = Color(s.accentColor);
        return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
      child: Row(
        children: [
          for (final e in _items.entries)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Tooltip(
                  message: _tooltips[e.key]!,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => store.updateSettings(s.copyWith(daySpan: e.key)),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(
                        color: s.daySpan == e.key
                            ? accent.withValues(alpha: dark ? 0.95 : 0.85)
                            : accent.withValues(alpha: dark ? 0.12 : 0.07),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: accent.withValues(alpha: s.daySpan == e.key ? 1 : 0.45),
                          width: s.daySpan == e.key ? 1.6 : 1,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          e.value,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: s.daySpan == e.key ? FontWeight.w800 : FontWeight.w600,
                            color: s.daySpan == e.key ? Colors.white : accent.withValues(alpha: dark ? 0.95 : 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
        );
      },
    );
  }
}
