import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
                    style: TextStyle(fontSize: 11 * s.fontScale, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                  ),
                ),
              );
            }),
          ),
        ),
        const Divider(height: 8),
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
              return InkWell(
                onTap: () => widget.onOpenDay(day),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: isToday ? Color(s.accentColor).withValues(alpha: 0.15) : null,
                    border: isToday ? Border.all(color: Color(s.accentColor)) : null,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('${day.day}', style: TextStyle(fontSize: 13 * s.fontScale, fontWeight: isToday ? FontWeight.bold : FontWeight.normal)),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final e in evts.take(4))
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                color: e.customColor != null ? Color(e.customColor!) : Color(store.categoryOf(e)?.color ?? 0xFF90A4AE),
                                shape: BoxShape.circle,
                              ),
                            ),
                          if (evts.length > 4)
                            Text('+${evts.length - 4}', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                        ],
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
