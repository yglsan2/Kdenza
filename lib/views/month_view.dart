import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../engine.dart';
import '../models.dart';
import '../sounds.dart';
import '../store.dart';
import 'event_editor.dart';
import 'widgets.dart';
import '../i18n.dart';

/// Vue mois : deux modes.
/// - Mode grille (défaut) : cases-blocs colorées façon time-blocking, avec
///   mini-barres d'événements, barre de charge du jour, icônes facture/anniv.
///   Tap → ouvre le jour ; appui long → ajout rapide directement à cette date.
/// - Mode liste (agenda) : tous les événements du mois groupés par jour.
class MonthView extends StatefulWidget {
  const MonthView({super.key, required this.onOpenDay, this.initialMonth, this.onMonthChanged});

  final void Function(DateTime day) onOpenDay;
  final DateTime? initialMonth; // mois affiché à l'ouverture (depuis la vue Année)
  final void Function(DateTime month)? onMonthChanged;

  @override
  State<MonthView> createState() => _MonthViewState();
}

class _MonthViewState extends State<MonthView> {
  late DateTime _month; // premier jour du mois affiché
  bool _listMode = false; // false = grille time-blocking, true = liste agenda

  @override
  void initState() {
    super.initState();
    final now = appNow();
    _month = widget.initialMonth != null ? DateTime(widget.initialMonth!.year, widget.initialMonth!.month, 1) : DateTime(now.year, now.month, 1);
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
      widget.onMonthChanged?.call(_month);
    });
  }

  /// Factures / anniversaires tombant le jour [day] (anniversaire = même jour/mois, chaque année).
  List<MiscItem> _miscOn(DateTime day) {
    return store.misc.where((m) {
      final d = m.date;
      if (d == null) return false;
      if (m.kind == 'anniversaire') return d.month == day.month && d.day == day.day;
      return d.year == day.year && d.month == day.month && d.day == day.day;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final first = _month;
    final daysInMonth = DateTime(first.year, first.month + 1, 0).day;
    // NB : la colonne du 1er jour est calculée dans fullMonthGrid (grille 42 jours)
    final now = appNow();
    final today = DateTime(now.year, now.month, now.day);
    final monthStart = first;
    final monthEnd = DateTime(first.year, first.month + 1, 1); // exclusif
    final monthEvents = store.eventsBetween(monthStart, monthEnd);
    final monthTasks = monthEvents.where((e) => e.isTask).toList();
    final doneTasks = monthTasks.where((e) => e.done).length;
    // jour le plus chargé du mois
    String? busiestLabel;
    var busiestCount = 0;
    for (var d = 1; d <= daysInMonth; d++) {
      final day = DateTime(first.year, first.month, d);
      final c = store.eventsOn(day).length;
      if (c > busiestCount) {
        busiestCount = c;
        busiestLabel = '${dayLabel(day, 'E d')} ($c)';
      }
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.chevron_left), tooltip: T('Mois précédent'), onPressed: () => _shiftMonth(-1)),
              Expanded(
                child: InkWell(
                  onTap: () {
                    final n = appNow();
                    setState(() {
                      _month = DateTime(n.year, n.month, 1);
                      widget.onMonthChanged?.call(_month);
                    });
                  },
                  child: Text(
                    DateFormat('MMMM yyyy', gLocale).format(first),
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              IconButton(icon: const Icon(Icons.chevron_right), tooltip: T('Mois suivant'), onPressed: () => _shiftMonth(1)),
              // bascule grille time-blocking ↔ liste agenda du mois
              IconButton(
                tooltip: _listMode ? T('Vue grille (blocs horaires)') : T('Vue liste (agenda du mois)'),
                icon: Icon(_listMode ? Icons.grid_view : Icons.view_agenda),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  SoundService.instance.playUi('click');
                  setState(() => _listMode = !_listMode);
                },
              ),
            ],
          ),
        ),
        // résumé du mois : volume d'événements, tâches, jour le plus chargé
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Wrap(
            spacing: 6,
            runSpacing: 2,
            children: [
              _statChip(context, Icons.event, '${monthEvents.where((e) => !e.isTask).length} ${T('bloc(s)')}'),
              if (monthTasks.isNotEmpty) _statChip(context, Icons.check_circle_outline, '${T('tâches ')}$doneTasks/${monthTasks.length}'),
              if (busiestLabel != null && busiestCount > 0) _statChip(context, Icons.whatshot, '${T('jour le plus chargé : ')}$busiestLabel'),
            ],
          ),
        ),
        const SizedBox(height: 4),
        if (!_listMode) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: List.generate(7, (i) {
                final wd = ((s.startOfWeek - 1 + i) % 7) + 1;
                return Expanded(
                  child: Center(
                    child: Text(
                      // en-tête façon calendrier classique : une seule lettre L M M J V S D
                      DateFormat('E', gLocale).format(DateTime(2024, 1, wd)).substring(0, 1).toUpperCase(),
                      // en-tête coloré de la couleur du jour (UX bloc)
                      style: TextStyle(fontSize: 12 * s.fontScale, color: Color(s.weekdayColor(wd)), fontWeight: FontWeight.w800),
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
        ],
        Expanded(
          // swipe horizontal (si activé) : droite→gauche = mois SUIVANT,
          // gauche→droite = mois PRÉCÉDENT — même sens que la vue Semaine
          // SwipePager = Listener brut : le swipe n'est jamais volé par la grille scrollable
          child: SwipePager(
            enabled: s.swipeGestures,
            onSwipe: _shiftMonth, // +1 = mois suivant, -1 = mois précédent
            child: _listMode ? _buildList(context, monthEvents, first, daysInMonth) : _buildGrid(context, s, today),
          ),
        ),
      ],
    );
  }

  Widget _statChip(BuildContext context, IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: currentAccent().withValues(alpha: 0.45), width: 0.8),
        color: currentAccent().withValues(alpha: 0.08),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: currentAccent()),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  /// Mode grille : cases-blocs du mois façon time-blocking.
  Widget _buildGrid(BuildContext context, PlannerSettings s, DateTime today) {
    final first = _month;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // grille TOUJOURS complète : 42 cellules (6 semaines), trous remplis avec les
    // jours du mois précédent / suivant affichés en grisé — plus de case vide
    final grid = fullMonthGrid(first, s.startOfWeek);
    // 6 lignes toujours visibles : hauteur de cellule = hauteur dispo / 6
    return LayoutBuilder(
      builder: (context, c) {
        final rowH = (c.maxHeight / 6).clamp(44.0, 96.0);
        return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      // 6 lignes de hauteur maxH/6 : tout le mois tient à l'écran (scrollable si vraiment trop petit)
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisExtent: rowH),
      itemCount: grid.length,
      itemBuilder: (context, index) {
        final day = grid[index];
        final inMonth = day.month == first.month && day.year == first.year;
        final isToday = day == today;
        final evts = store.eventsOn(day);
        final misc = _miscOn(day);
        final dayColor = Color(s.weekdayColor(day.weekday));
        final isWeekend = day.weekday == 6 || day.weekday == 7; // samedi / dimanche
        final holiday = frenchHolidayName(day); // jour férié FR (null sinon)
        final cellBg = !inMonth
            ? Colors.transparent // jour d'un autre mois : juste le numéro grisé
            : isToday
                ? dayColor.withValues(alpha: dark ? 0.35 : 0.30)
                : isWeekend
                    ? (dark ? Colors.blueGrey.withValues(alpha: 0.16) : Colors.blueGrey.withValues(alpha: 0.10))
                    : holiday != null
                        ? (dark ? Colors.redAccent.withValues(alpha: 0.14) : Colors.redAccent.withValues(alpha: 0.08))
                        : dayColor.withValues(alpha: dark ? 0.12 : 0.16);
        return InkWell(
          // TAP = fenêtre contextuelle de CRÉATION (tâche / shopping list) en modal :
          // on reste dans la vue calendrier, on ne navigue pas vers la vue Jour.
          onTap: () {
            SoundService.instance.playUi('click');
            showEventEditor(context, store, initialDay: day, onOpenDay: widget.onOpenDay);
          },
          borderRadius: BorderRadius.circular(10),
          child: Tooltip(
            message: holiday != null ? '🎌 $holiday' : (isWeekend ? 'Week-end' : ''),
            // appui long = voir le détail du jour (vue Jour). Le GestureDetector est
            // placé DANS le child du Tooltip : son recognizer est alors le plus profond
            // de l'arène de gestes et gagne toujours contre celui du RawTooltip
            // (sinon l'appui long ouvrait l'infobulle au lieu de la vue Jour).
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: () {
                HapticFeedback.mediumImpact();
                SoundService.instance.playUi('longpress');
                widget.onOpenDay(day);
              },
              child: Container(
            margin: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              // case-bloc du jour : fond teinté (aujourd'hui / week-end / férié) + bordure couleur du jour
              color: cellBg,
              border: Border.all(
                color: !inMonth
                    ? Colors.grey.withValues(alpha: 0.15)
                    : isToday
                        ? dayColor
                        : (holiday != null ? Colors.redAccent.withValues(alpha: 0.7) : dayColor.withValues(alpha: 0.8)),
                width: isToday ? 2 : 1.2,
              ),
              borderRadius: BorderRadius.circular(10),
              boxShadow: isToday ? [BoxShadow(color: dayColor.withValues(alpha: 0.4), blurRadius: 6, offset: const Offset(0, 2))] : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // numéro du jour : en couleur si aujourd'hui, rouge si férié, grisé si autre mois
                Text('${day.day}', style: TextStyle(
                  fontSize: 13 * s.fontScale,
                  fontWeight: isToday ? FontWeight.w900 : FontWeight.w700,
                  color: !inMonth
                      ? Colors.grey.withValues(alpha: 0.45)
                      : isToday
                          ? dayColor
                          : (holiday != null ? Colors.redAccent : (isWeekend ? Colors.blueGrey : null)),
                )),
                const SizedBox(height: 3),
                // pastilles de couleur des événements du jour (style classique), max 4 + « +n »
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
                // icônes rappels hors tableau (facture 🧾, anniversaire 🎂)
                if (misc.isNotEmpty)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final m in misc.take(3))
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          child: Text(m.kind == 'anniversaire' ? '🎂' : '🧾', style: const TextStyle(fontSize: 9)),
                        ),
                    ],
                  ),
                // barre de charge du jour (vert / ambre / rouge, façon maison)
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
              ),
          ),
        );
      },
    );
      },
    );
  }

  /// Mode liste : agenda du mois, événements groupés par jour (façon Google Agenda).
  Widget _buildList(BuildContext context, List<PlannerEvent> monthEvents, DateTime first, int daysInMonth) {
    final s = store.settings;
    // jours du mois ayant au moins un événement ou un rappel
    final days = <DateTime>[];
    for (var d = 1; d <= daysInMonth; d++) {
      final day = DateTime(first.year, first.month, d);
      if (store.eventsOn(day).isNotEmpty || _miscOn(day).isNotEmpty) days.add(day);
    }
    if (days.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(T('Rien de prévu ce mois-ci. Appuyez longuement sur un jour de la grille pour ajouter un bloc.'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
        ),
      );
    }
    final today = appNow();
    bool isToday(DateTime d) => d == DateTime(today.year, today.month, today.day);
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      itemCount: days.length,
      itemBuilder: (context, i) {
        final day = days[i];
        final evts = store.eventsOn(day);
        final misc = _miscOn(day);
        final dayColor = Color(s.weekdayColor(day.weekday));
        return InkWell(
          // tap = éditeur de tâche en modal (on reste en vue calendrier) ; appui long = vue Jour
          onTap: () {
            SoundService.instance.playUi('click');
            showEventEditor(context, store, initialDay: day, onOpenDay: widget.onOpenDay);
          },
          onLongPress: () {
            HapticFeedback.mediumImpact();
            SoundService.instance.playUi('longpress');
            widget.onOpenDay(day);
          },
          borderRadius: BorderRadius.circular(10),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: dayColor.withValues(alpha: isToday(day) ? 0.22 : 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: dayColor.withValues(alpha: isToday(day) ? 1 : 0.5), width: isToday(day) ? 1.6 : 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Text(
                    '${dayLabel(day, 'EEEE d MMM')}${isToday(day) ? T(' · aujourd’hui') : ''}',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12 * s.fontScale, color: dayColor),
                  ),
                  const Spacer(),
                  Text('${evts.length} ${T('bloc(s)')}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                ]),
                const SizedBox(height: 4),
                for (final e in evts) EventTile(event: e, store: store, onTap: () => showEventDetailSheet(context, store, e, onEdit: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: widget.onOpenDay))),
                for (final m in misc)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      Text(m.kind == 'anniversaire' ? '🎂' : '🧾', style: const TextStyle(fontSize: 13)),
                      const SizedBox(width: 6),
                      Expanded(child: Text(miscTitleLoc(m), style: TextStyle(fontSize: 12, decoration: m.done ? TextDecoration.lineThrough : null))),
                      if (m.amount != null) Text('${m.amount!.toStringAsFixed(0)} €', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    ]),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// ============================================================================
/// Jours fériés de France métropolitaine (fixes + Pâques, algorithme de Meeus).
/// Retourne le nom du jour férié pour [day], ou null.
/// ============================================================================
String? frenchHolidayName(DateTime day) {
  String? name;
  if (day.month == 1 && day.day == 1) name = T('Jour de l’an');
  if (day.month == 5 && day.day == 1) name = T('Fête du Travail');
  if (day.month == 5 && day.day == 8) name = T('Victoire 1945');
  if (day.month == 7 && day.day == 14) name = T('Fête nationale');
  if (day.month == 8 && day.day == 15) name = 'Assomption';
  if (day.month == 11 && day.day == 1) name = 'Toussaint';
  if (day.month == 11 && day.day == 11) name = T('Armistice 1918');
  if (day.month == 12 && day.day == 25) name = T('Noël');
  if (name != null) return name;
  // Pâques (Meeus) + jours mobiles
  final easter = _easterSunday(day.year);
  final mobile = <DateTime, String>{
    DateTime(day.year, easter.month, easter.day + 1): T('Lundi de Pâques'),
    DateTime(day.year, easter.month, easter.day + 39): 'Ascension',
    DateTime(day.year, easter.month, easter.day + 50): T('Lundi de Pentecôte'),
  };
  return mobile[DateTime(day.year, day.month, day.day)];
}

/// Dimanche de Pâques d'une année (algorithme de Meeus/Jones/Butcher).
DateTime _easterSunday(int year) {
  final a = year % 19;
  final b = year ~/ 100;
  final c = year % 100;
  final d = b ~/ 4;
  final e = b % 4;
  final f = (b + 8) ~/ 25;
  final g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4;
  final k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final month = (h + l - 7 * m + 114) ~/ 31;
  final day = ((h + l - 7 * m + 114) % 31) + 1;
  return DateTime(year, month, day);
}
