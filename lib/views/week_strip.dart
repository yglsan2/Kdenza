import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import '../i18n.dart';

/// Bandeau les apps propriétaires : petits rectangles **pleins** colorés, un par jour de la
/// semaine. Chaque jour a sa couleur (réglable jour par jour), le jour courant
/// est encadré + surélevé, le jour **sélectionné** a un anneau accent + halo
/// lumineux + léger agrandissement (bien visible), et le nombre d'événements
/// se lit en pastilles. Un tap sur un rectangle ouvre ce jour.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.weekStart,
    required this.onOpenDay,
    this.selectedDay,
  });

  final DateTime weekStart;
  final void Function(DateTime day) onOpenDay;
  final DateTime? selectedDay; // jour actuellement ouvert (vue Jour)

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final today = appNow();
    final todayDay = DateTime(today.year, today.month, today.day);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final days = List.generate(7, (i) => addDays(startOfWeekFor(weekStart, s.startOfWeek), i));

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
                isSelected: selectedDay != null && d == DateTime(selectedDay!.year, selectedDay!.month, selectedDay!.day),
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
    required this.isSelected,
    required this.dark,
    required this.eventCount,
    required this.onTap,
    required this.fontScale,
  });

  final DateTime day;
  final Color color;
  final bool isToday;
  final bool isSelected; // jour ouvert : anneau accent + halo + zoom
  final bool dark;
  final int eventCount;
  final VoidCallback onTap;
  final double fontScale;

  @override
  Widget build(BuildContext context) {
    final accent = currentAccent();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: Tooltip(
        message: T('Ouvrir ce jour dans la vue Jour'),
        child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: AnimatedScale(
          scale: isSelected ? 1.08 : 1.0,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 48,
          decoration: BoxDecoration(
            // bloc PLEIN de la couleur du jour, façon les apps propriétaires
            color: color,
            borderRadius: BorderRadius.circular(9),
            // sélection : anneau accent vif (couleur du thème) ; aujourd'hui : bord fin blanc/noir
            border: isSelected
                ? Border.all(color: accent, width: 2.6)
                : isToday
                    ? Border.all(color: dark ? Colors.white : Colors.black87, width: 2.5)
                    : null,
            // halo lumineux : sélection = ombre accent prononcée + surélévation,
            // aujourd'hui = ombre couleur du jour plus discrète
            boxShadow: isSelected
                ? [
                    BoxShadow(color: accent.withValues(alpha: dark ? 0.75 : 0.6), blurRadius: 14, offset: const Offset(0, 4)),
                    BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 6, offset: const Offset(0, 2)),
                  ]
                : isToday
                    ? [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 9, offset: const Offset(0, 3))]
                    : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                DateFormat('E', gLocale).format(day).substring(0, 1).toUpperCase(),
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
                  fontSize: (isSelected ? 12 : 10.5) * fontScale,
                  fontWeight: (isToday || isSelected) ? FontWeight.w900 : FontWeight.w600,
                  color: Colors.white,
                  shadows: isSelected ? [Shadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 3)] : null,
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
        ),
      ),
    );
  }
}
