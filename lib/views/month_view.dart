import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../engine.dart';
import '../store.dart';

/// Vue mois : grille du mois, pastilles sous les jours avec événements.
class MonthView extends StatefulWidget {
  const MonthView({super.key, required this.onOpenDay});

  final void Function(DateTime day) onOpenDay;

  @override
  State<MonthView> createState() => _MonthViewState();
}

class _MonthViewState extends State<MonthView> {
  late DateTime _month; // premier jour du mois affiché

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final first = _month;
    final daysInMonth = DateTime(first.year, first.month + 1, 0).day;
    // colonne du 1er jour selon le début de semaine choisi
    final lead = (DateTime(first.year, first.month, 1).weekday - s.startOfWeek) % 7;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1, 1))),
              Expanded(
                child: InkWell(
                  onTap: () {
                    final n = DateTime.now();
                    setState(() => _month = DateTime(n.year, n.month, 1));
                  },
                  child: Text(
                    DateFormat('MMMM yyyy', 'fr').format(first),
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1, 1))),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: List.generate(7, (i) {
              final wd = ((s.startOfWeek - 1 + i) % 7) + 1;
              return Expanded(
                child: Center(
                  child: Text(
                    DateFormat('E', 'fr').format(DateTime(2024, 1, wd)).substring(0, 2).toUpperCase(),
                    // en-tête coloré de la couleur du jour (UX bloc)
                    style: TextStyle(fontSize: 11 * s.fontScale, color: Color(s.weekdayColor(wd)), fontWeight: FontWeight.w800),
                  ),
                ),
              );
            }),
          ),
        ),
        // filet dégradé accent sous l'en-tête du mois (polish)
        Container(
          height: 2,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            gradient: LinearGradient(colors: [currentAccent().withValues(alpha: 0.7), currentAccent().withValues(alpha: 0)]),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, childAspectRatio: 0.9),
            itemCount: lead + daysInMonth,
            itemBuilder: (context, index) {
              if (index < lead) return const SizedBox.shrink();
              final day = DateTime(first.year, first.month, index - lead + 1);
              final isToday = day == today;
              final evts = store.eventsOn(day);
              final dayColor = Color(s.weekdayColor(day.weekday));
              final dark = Theme.of(context).brightness == Brightness.dark;
              return InkWell(
                onTap: () => widget.onOpenDay(day),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    // case-bloc du jour : fond teinté + bordure pleine couleur du jour, coins arrondis
                    color: dayColor.withValues(alpha: isToday ? (dark ? 0.35 : 0.30) : (dark ? 0.12 : 0.16)),
                    border: Border.all(
                      color: dayColor.withValues(alpha: isToday ? 1 : 0.8),
                      width: isToday ? 2 : 1.2,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: isToday ? [BoxShadow(color: dayColor.withValues(alpha: 0.4), blurRadius: 6, offset: const Offset(0, 2))] : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('${day.day}', style: TextStyle(fontSize: 13 * s.fontScale, fontWeight: isToday ? FontWeight.w900 : FontWeight.w700, color: isToday ? dayColor : null)),
                      const SizedBox(height: 3),
                      // mini-blocs d'événements façon grille time-blocking (barres colorées)
                      Column(
                        children: [
                          for (final e in evts.take(2))
                            Container(
                              width: double.infinity,
                              height: 5,
                              margin: const EdgeInsets.fromLTRB(6, 0, 6, 2),
                              decoration: BoxDecoration(
                                color: e.customColor != null ? Color(e.customColor!) : Color(store.categoryOf(e)?.color ?? 0xFF90A4AE),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          if (evts.length > 2)
                            Text('+${evts.length - 2}', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                        ],
                      ),
                      // barre de charge du jour (vert / ambre / rouge, façon Ezenda)
                      Builder(
                        builder: (_) {
                          final load = computeDayLoad(day, store.visibleEvents);
                          if (load.eventCount == 0 && load.openTaskCount == 0) return const SizedBox.shrink();
                          final c = switch (load.band) {
                            DayLoadBand.low => const Color(0xFF22C55E),
                            DayLoadBand.medium => const Color(0xFFEAB308),
                            DayLoadBand.high => const Color(0xFFEF4444),
                          };
                          return Container(
                            width: double.infinity,
                            height: 3,
                            margin: const EdgeInsets.fromLTRB(6, 2, 6, 0),
                            decoration: BoxDecoration(color: c.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(2)),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
