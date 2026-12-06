import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import 'event_editor.dart';
import 'week_strip.dart';
import 'widgets.dart';

/// Vue jour : timeline horaire + tâches, façon carnet.
class DayView extends StatelessWidget {
  const DayView({super.key, required this.focusedDay, required this.onDayChanged});

  final DateTime focusedDay;
  final void Function(DateTime) onDayChanged;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final day = DateTime(focusedDay.year, focusedDay.month, focusedDay.day);
    final now = DateTime.now();
    final isToday = day == DateTime(now.year, now.month, now.day);
    final events = store.eventsOn(day);
    final timed = events.where((e) => !e.isTask).toList();
    final tasks = events.where((e) => e.isTask).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => onDayChanged(day.subtract(const Duration(days: 1)))),
              Expanded(
                child: InkWell(
                  onTap: () => onDayChanged(DateTime(now.year, now.month, now.day)),
                  child: Column(
                    children: [
                      Text(
                        DateFormat('EEEE d MMMM yyyy', 'fr').format(day),
                        style: Theme.of(context).textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      if (s.showWeekNumber)
                        Text('Semaine ${isoWeekNumber(day)}', style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
                      if (isToday)
                        Text('Aujourd’hui', style: TextStyle(fontSize: 10, color: Color(s.accentColor), fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => onDayChanged(day.add(const Duration(days: 1)))),
            ],
          ),
        ),
        const Divider(height: 1),
        WeekStrip(weekStart: day, onOpenDay: onDayChanged),
        Expanded(
          child: ListView(
            children: [
              // tâches (sans heure)
              if (tasks.isNotEmpty) ...[
                _section(context, 'Tâches'),
                for (final e in tasks)
                  EventTile(event: e, store: store, onTap: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: (_) {})),
              ],
              // timeline horaire : même plage que la grille semaine (ex. 8 h → 0 h)
              _section(context, 'Horaires'),
              ...List.generate(s.gridEndHour.clamp(s.gridStartHour + 1, 24) - s.gridStartHour, (i) {
                final h = s.gridStartHour + i;
                final slotEvents = timed.where((e) => (e.startMinutes ?? 0) ~/ 60 == h).toList();
                return InkWell(
                  onTap: () => showEventEditor(
                    context,
                    store,
                    initialDay: day,
                    initialStartMinutes: h * 60,
                    onOpenDay: (_) {},
                  ),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.35))),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 52,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4, right: 6),
                            child: Text(
                              fmtTime(context, h * 60, s.use24h),
                              style: TextStyle(fontSize: 11 * s.fontScale, color: Colors.grey.shade600),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final e in slotEvents)
                                EventTile(event: e, store: store, onTap: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: (_) {})),
                              const SizedBox(height: 4),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _section(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Text(label.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey.shade600, letterSpacing: 1.2)),
      );
}
