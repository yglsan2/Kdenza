import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import 'event_editor.dart';
import 'widgets.dart';

/// Vue semaine façon planner papier : toute la semaine (ou 4/2/1 jours) sur
/// un écran, en-têtes de jours, pastilles colorées, numéro de semaine ISO.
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
    final span = s.daySpan.clamp(1, 7);
    final days = List.generate(span, (i) => _weekStart.add(Duration(days: i)));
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
            ],
          ),
        ),
        const Divider(height: 1),
        // les jours
        Expanded(
          child: Row(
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
    return InkWell(
      onTap: () => onOpenDay(day),
      child: Container(
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.4))),
          color: isToday ? Color(s.accentColor).withValues(alpha: dark ? 0.16 : 0.08) : null,
        ),
        child: Column(
          children: [
            // en-tête du jour
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  Text(
                    DateFormat('E', 'fr').format(day).substring(0, 3).toUpperCase(),
                    style: TextStyle(fontSize: 10 * s.fontScale, color: Colors.grey.shade600),
                  ),
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: isToday ? Color(s.accentColor) : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '${day.day}',
                        style: TextStyle(
                          fontSize: 13 * s.fontScale,
                          fontWeight: isToday ? FontWeight.bold : FontWeight.w500,
                          color: isToday ? Colors.white : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // événements du jour
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 3),
                children: [
                  for (final e in events)
                    EventTile(
                      event: e,
                      store: store,
                      compact: true,
                      onTap: () => showEventEditor(context, store, event: e, onOpenDay: onOpenDay),
                    ),
                  if (events.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text('+', style: TextStyle(color: Colors.grey.shade400, fontSize: 16)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
