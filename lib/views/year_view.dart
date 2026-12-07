import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../store.dart';

/// Vue annuelle façon Wickely : les rectangles de jours miniaturisés, sur
/// toute l'année. Chaque jour = un petit rectangle de sa couleur de semaine ;
/// plein = il contient des événements ; aujourd'hui = encadré.
/// Tap sur un rectangle → ouvre ce jour.
class YearView extends StatefulWidget {
  const YearView({super.key, required this.onOpenDay});

  final void Function(DateTime day) onOpenDay;

  @override
  State<YearView> createState() => _YearViewState();
}

class _YearViewState extends State<YearView> {
  late int _year;

  @override
  void initState() {
    super.initState();
    _year = DateTime.now().year;
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final todayDay = DateTime(today.year, today.month, today.day);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _year--)),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _year = DateTime.now().year),
                  child: Text('$_year', style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
                ),
              ),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => _year++)),
            ],
          ),
        ),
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
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 0.82,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
            ),
            itemCount: 12,
            itemBuilder: (context, m) {
              final month = DateTime(_year, m + 1, 1);
              return _MiniMonth(
                month: month,
                today: todayDay,
                dark: dark,
                onOpenDay: widget.onOpenDay,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MiniMonth extends StatelessWidget {
  const _MiniMonth({required this.month, required this.today, required this.dark, required this.onOpenDay});

  final DateTime month;
  final DateTime today;
  final bool dark;
  final void Function(DateTime) onOpenDay;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final lead = (DateTime(month.year, month.month, 1).weekday - s.startOfWeek) % 7;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF14141A) : Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: currentAccent().withValues(alpha: dark ? 0.25 : 0.18)),
        boxShadow: dark ? [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 8, offset: const Offset(0, 3))] : null,
      ),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          DateFormat('MMMM', 'fr').format(month),
          style: TextStyle(fontSize: 12 * s.fontScale, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        // en-tête des jours : L M M J V S D
        Row(
          children: List.generate(7, (i) {
            final wd = ((s.startOfWeek - 1 + i) % 7) + 1;
            return Expanded(
              child: Center(
                child: Text(
                  DateFormat('E', 'fr').format(DateTime(2024, 1, wd)).substring(0, 1).toUpperCase(),
                  style: TextStyle(fontSize: 8, color: Color(s.weekdayColor(wd))),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 2, crossAxisSpacing: 2),
            itemCount: lead + daysInMonth,
            itemBuilder: (context, index) {
              if (index < lead) return const SizedBox.shrink();
              final day = DateTime(month.year, month.month, index - lead + 1);
              final isToday = day == today;
              final count = store.eventsOn(day).length;
              final color = Color(s.weekdayColor(day.weekday));
              return InkWell(
                onTap: () => onOpenDay(day),
                borderRadius: BorderRadius.circular(3),
                child: Container(
                  decoration: BoxDecoration(
                    // mini case-bloc : remplissage couleur du jour + bordure de la même couleur
                    color: count > 0
                        ? color.withValues(alpha: dark ? 0.85 : 0.95)
                        : color.withValues(alpha: dark ? 0.18 : 0.30),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: isToday ? currentAccent() : color.withValues(alpha: 0.65),
                      width: isToday ? 2 : 0.8,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      '${day.day}',
                      style: TextStyle(
                        fontSize: 8,
                        color: count > 0 ? Colors.white : (dark ? Colors.white70 : Colors.black54),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
      ),
    );
  }
}
