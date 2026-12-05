import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';

/// Bandeau Wickely : petits rectangles colorés, un par jour de la semaine.
/// Chaque jour a sa propre couleur (réglable dans les réglages), le jour
/// courant est entouré, et le nombre d'événements se lit en pastilles blanches.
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
    final days = List.generate(7, (i) {
      final d = startOfWeekFor(weekStart, s.startOfWeek).add(Duration(days: i));
      return d;
    });

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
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
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            // le rectangle prend la couleur du jour, assourdie si ce n'est pas aujourd'hui
            color: color.withValues(alpha: isToday ? (dark ? 0.85 : 0.9) : (dark ? 0.25 : 0.22)),
            borderRadius: BorderRadius.circular(8),
            border: isToday ? Border.all(color: color, width: 2) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                DateFormat('E', 'fr').format(day).substring(0, 1).toUpperCase(),
                style: TextStyle(
                  fontSize: 11 * fontScale,
                  fontWeight: FontWeight.bold,
                  color: isToday ? Colors.white : color.computeLuminance() > 0.5 ? Colors.black87 : Colors.white,
                ),
              ),
              Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 10 * fontScale,
                  color: isToday ? Colors.white : color.computeLuminance() > 0.5 ? Colors.black54 : Colors.white70,
                ),
              ),
              // pastilles = nombre d'événements du jour
              if (eventCount > 0)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(eventCount > 5 ? 5 : eventCount, (_) => Container(
                    width: 4,
                    height: 4,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(color: isToday ? Colors.white : color, shape: BoxShape.circle),
                  )),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
