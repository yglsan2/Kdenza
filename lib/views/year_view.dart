import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../store.dart';
import '../models.dart';
import 'widgets.dart' show SwipePager;
import 'month_view.dart' show frenchHolidayName;
import '../i18n.dart';

/// Vue annuelle façon les apps propriétaires : les rectangles de jours miniaturisés, sur
/// toute l'année. Chaque jour = un petit rectangle de sa couleur de semaine,
/// dont l'intensité (heatmap) reflète le nombre d'événements du jour ;
/// aujourd'hui = encadré accent. Tap sur un rectangle → ouvre ce jour ;
/// tap sur le nom d'un mois → ouvre la vue Mois de ce mois.
/// Un bandeau de stats résume l'année (blocs, tâches faites, mois le plus chargé).
class YearView extends StatefulWidget {
  const YearView({super.key, required this.onOpenDay, this.onOpenMonth});

  final void Function(DateTime day) onOpenDay;
  final void Function(DateTime month)? onOpenMonth;

  @override
  State<YearView> createState() => _YearViewState();
}

class _YearViewState extends State<YearView> {
  late int _year;

  @override
  void initState() {
    super.initState();
    _year = appNow().year;
  }

  @override
  Widget build(BuildContext context) {
    final today = appNow();
    final todayDay = DateTime(today.year, today.month, today.day);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.chevron_left), tooltip: T('Année précédente'), onPressed: () => setState(() => _year--)),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _year = appNow().year),
                  child: Text('$_year', style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
                ),
              ),
              IconButton(icon: const Icon(Icons.chevron_right), tooltip: T('Année suivante'), onPressed: () => setState(() => _year++)),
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
        const SizedBox(height: 4),
        // bandeau de stats de l'année (panorama chiffré, façon concurrents)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Builder(
            builder: (ctx) {
              final yearStart = DateTime(_year, 1, 1);
              final yearEnd = DateTime(_year + 1, 1, 1); // exclusif
              final all = store.eventsBetween(yearStart, yearEnd);
              final blocks = all.where((e) => !e.isTask).length;
              final tasks = all.where((e) => e.isTask).toList();
              final done = tasks.where((e) => e.done).length;
              // mois le plus chargé
              String? busiest;
              var best = 0;
              for (var m = 1; m <= 12; m++) {
                final c = store.eventsBetween(DateTime(_year, m, 1), DateTime(_year, m + 1, 1)).length;
                if (c > best) {
                  best = c;
                  busiest = DateFormat('MMMM', gLocale).format(DateTime(_year, m, 1));
                }
              }
              Widget chip(IconData icon, String label) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: currentAccent().withValues(alpha: 0.45), width: 0.8),
                      color: currentAccent().withValues(alpha: 0.08),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 12, color: currentAccent()),
                      const SizedBox(width: 4),
                      Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
                    ]),
                  );
              return Wrap(
                spacing: 6,
                runSpacing: 2,
                children: [
                  chip(Icons.event, '$blocks${T(' bloc(s)')}'),
                  if (tasks.isNotEmpty) chip(Icons.check_circle_outline, '${T('tâches ')}$done/${tasks.length}'),
                  if (busiest != null && best > 0) chip(Icons.whatshot, '${T('mois le plus chargé : ')}$busiest ($best)'),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          // swipe horizontal (si activé) : droite→gauche = année SUIVANTE,
          // gauche→droite = année PRÉCÉDENTE — même sens que les autres vues
          // SwipePager = Listener brut : le swipe n'est jamais volé par la GridView scrollable
          child: SwipePager(
            enabled: store.settings.swipeGestures,
            onSwipe: (d) => setState(() => _year += d), // +1 = année suivante
            child: GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 0.70,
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
                  onOpenMonth: widget.onOpenMonth,
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniMonth extends StatelessWidget {
  const _MiniMonth({required this.month, required this.today, required this.dark, required this.onOpenDay, this.onOpenMonth});

  final DateTime month;
  final DateTime today;
  final bool dark;
  final void Function(DateTime) onOpenDay;
  final void Function(DateTime)? onOpenMonth;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    // grille complète 42 jours (6 semaines) : trous remplis par les mois voisins
    final grid = fullMonthGrid(month, s.startOfWeek);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF14141A) : Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: currentAccent().withValues(alpha: dark ? 0.25 : 0.18)),
        boxShadow: dark ? [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 8, offset: const Offset(0, 3))] : null,
      ),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // tap sur le nom du mois → ouvre la vue Mois de ce mois
        Tooltip(
          message: T('Voir ce mois dans la vue Mois'),
          child: InkWell(
          onTap: onOpenMonth == null ? null : () => onOpenMonth!(month),
          borderRadius: BorderRadius.circular(6),
          child: Text(
            DateFormat('MMMM', gLocale).format(month),
            style: TextStyle(fontSize: 12 * s.fontScale, fontWeight: FontWeight.bold, color: onOpenMonth != null ? currentAccent() : null),
          ),
        ),
        ),
        const SizedBox(height: 4),
        // en-tête des jours : L M M J V S D
        Row(
          children: List.generate(7, (i) {
            final wd = ((s.startOfWeek - 1 + i) % 7) + 1;
            return Expanded(
              child: Center(
                child: Text(
                  DateFormat('E', gLocale).format(DateTime(2024, 1, wd)).substring(0, 1).toUpperCase(),
                  style: TextStyle(fontSize: 8, color: Color(s.weekdayColor(wd))),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: LayoutBuilder(
            builder: (context, bc) {
              // les 6 lignes tiennent dans la carte : hauteur de ligne = dispo / 6
              final rowH = (bc.maxHeight / 6).clamp(11.0, 20.0);
              return GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            // 8 colonnes : n° de semaine (à gauche, façon calendrier classique) + 7 jours
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 8, mainAxisSpacing: 0.5, crossAxisSpacing: 0.5, mainAxisExtent: rowH),
            itemCount: 48, // 6 lignes complètes × 8 colonnes (n° de semaine + 7 jours)
            itemBuilder: (context, index) {
              final row = index ~/ 8;
              final col = index % 8;
              if (col == 0) {
                // numéro de semaine ISO de la ligne (en gris à gauche)
                final wk = isoWeekNumber(grid[row * 7]);
                return Center(child: Text('$wk', style: TextStyle(fontSize: 7, color: Colors.grey.withValues(alpha: 0.7))));
              }
              final day = grid[row * 7 + col - 1];
              final inMonth = day.month == month.month && day.year == month.year;
              // jour d'un autre mois : « L30 »/« D10 » grisé au lieu d'une case vide
              final label = inMonth ? '${day.day}' : '${DateFormat('E', gLocale).format(day).substring(0, 1).toUpperCase()}${day.day}';
              final isToday = day == today;
              final evts = store.eventsOn(day);
              final color = Color(s.weekdayColor(day.weekday));
              final holiday = frenchHolidayName(day);
              final special = day.weekday == 7 || holiday != null; // dimanche / férié → rouge
              return Tooltip(
                message: holiday != null ? '🎌 $holiday' : T('Voir ce jour dans la vue Jour'),
                child: InkWell(
                onTap: () => onOpenDay(day),
                borderRadius: BorderRadius.circular(3),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // numéro : cerclé accent si aujourd’hui, rouge si dimanche/férié
                    Container(
                      width: 11,
                      height: 11,
                      decoration: isToday
                          ? BoxDecoration(shape: BoxShape.circle, border: Border.all(color: currentAccent(), width: 1.4))
                          : null,
                      child: Center(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: inMonth ? 8 : 6,
                            fontWeight: isToday ? FontWeight.w900 : FontWeight.w600,
                            color: !inMonth
                                ? Colors.grey.withValues(alpha: 0.55)
                                : isToday
                                    ? currentAccent()
                                    : (special ? Colors.redAccent : (dark ? Colors.white70 : Colors.black54)),
                          ),
                        ),
                      ),
                    ),
                    // pastilles de couleur des événements du jour
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final e in evts.take(2))
                          Container(
                            width: 3,
                            height: 3,
                            margin: const EdgeInsets.only(right: 1),
                            decoration: BoxDecoration(
                              color: e.customColor != null ? Color(e.customColor!) : color,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                ),
              );
            },
          );
            },
          ),
        ),
      ],
      ),
    );
  }
}
