import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';

/// Bandeau Wickely : petits rectangles **pleins** colorés, un par jour de la
/// semaine. Chaque jour a sa couleur (réglable jour par jour), le jour courant
/// est encadré + surélevé, et le nombre d'événements se lit en pastilles.
/// Un tap sur un rectangle ouvre ce jour.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.weekStart,
    required this.onOpenDay,
  });

  final DateTime weekStart;
  final void Function(DateTime day) onOpenDay;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final today = DateTime.now();
    final todayDay = DateTime(today.year, today.month, today.day);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final days = List.generate(7, (i) => startOfWeekFor(weekStart, s.startOfWeek).add(Duration(days: i)));

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        // contour violet « néon » en mode sombre
        border: dark ? Border.all(color: currentAccent().withValues(alpha: 0.4), width: 1) : null,
      ),
      child: Row(
        children: [
          for (final d in days)
            Expanded(
              child: _DayRect(
                day: d,
                color: Color(s.weekdayColor(d.weekday)),
                isToday: d == todayDay,
                dark: dark,
                eventCount: store.eventsOn(d).length,
                onTap: () => onOpenDay(d),
                fontScale: s.fontScale,
              ),
            ),
        ],
      ),
    );
  }
}

class _DayRect extends StatelessWidget {
  const _DayRect({
    required this.day,
    required this.color,
    required this.isToday,
    required this.dark,
    required this.eventCount,
    required this.onTap,
    required this.fontScale,
  });

  final DateTime day;
  final Color color;
  final bool isToday;
  final bool dark;
  final int eventCount;
  final VoidCallback onTap;
  final double fontScale;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 48,
          decoration: BoxDecoration(
            // bloc PLEIN de la couleur du jour, façon Wickely
            color: color,
            borderRadius: BorderRadius.circular(9),
            border: isToday ? Border.all(color: dark ? Colors.white : Colors.black87, width: 2.5) : null,
            boxShadow: isToday
                ? [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 9, offset: const Offset(0, 3))]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                DateFormat('E', 'fr').format(day).substring(0, 1).toUpperCase(),
                style: TextStyle(
                  fontSize: 11.5 * fontScale,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  shadows: [Shadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 2)],
                ),
              ),
              Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 10.5 * fontScale,
                  fontWeight: isToday ? FontWeight.bold : FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.95),
                ),
              ),
              if (eventCount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      eventCount > 5 ? 5 : eventCount,
                      (_) => Container(
                        width: 4,
                        height: 4,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
