// ============================================================================
// Vue « Agenda classique » façon calendrier classique : grandes cases par jour, disposées
// en zigzag 2 colonnes (Lun/Mar/Mer/Jeu à gauche, Ven/Sam/Dim à droite), plus
// une case mini-calendrier de la semaine (L19 M20 M21 J22 V23 S24 D25 avec
// pastilles d'événements). Scroll vertical infini : page = semaine suivante /
// précédente (on peut faire défiler des années entières).
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import '../sounds.dart';
import 'month_view.dart' show frenchHolidayName;
import 'widgets.dart';
import 'event_editor.dart';

class AgendaView extends StatefulWidget {
  const AgendaView({super.key, required this.onOpenDay, this.initialMonth});
  final void Function(DateTime) onOpenDay;
  final DateTime? initialMonth; // mois ciblé (clic sur un mini-calendrier de la vue Année)

  @override
  State<AgendaView> createState() => _AgendaViewState();
}

class _AgendaViewState extends State<AgendaView> {
  static const _basePage = 5000; // page centrale = semaine courante (scroll infini)
  late final int _initialPage;
  late final PageController _controller;
  int _page = _basePage;

  @override
  void initState() {
    super.initState();
    if (widget.initialMonth != null) {
      // page de la semaine contenant le milieu du mois ciblé
      final mid = DateTime(widget.initialMonth!.year, widget.initialMonth!.month, 15);
      final ws = startOfWeekFor(DateTime(mid.year, mid.month, mid.day), store.settings.startOfWeek);
      final todayWs = startOfWeekFor(DateTime.now(), store.settings.startOfWeek);
      final weeks = (ws.difference(todayWs).inDays / 7).round();
      _initialPage = _basePage + weeks;
    } else {
      _initialPage = _basePage;
    }
    _controller = PageController(initialPage: _initialPage);
    _page = _initialPage;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Recalle la vue sur le mois de [widget.initialMonth] (clic depuis la vue Année).
  @override
  void didUpdateWidget(covariant AgendaView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialMonth != null && widget.initialMonth != oldWidget.initialMonth) {
      final mid = DateTime(widget.initialMonth!.year, widget.initialMonth!.month, 15);
      final ws = startOfWeekFor(DateTime(mid.year, mid.month, mid.day), store.settings.startOfWeek);
      final todayWs = startOfWeekFor(DateTime.now(), store.settings.startOfWeek);
      final weeks = (ws.difference(todayWs).inDays / 7).round();
      _page = _basePage + weeks;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.jumpToPage(_page);
      });
    }
  }

  DateTime _weekStart(int page) {
    final today = DateTime.now();
    final ws = startOfWeekFor(DateTime(today.year, today.month, today.day), store.settings.startOfWeek);
    return addDays(ws, 7 * (page - _basePage));
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    return Column(
      children: [
        // en-tête : semaine affichée + navigation
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
          child: Row(children: [
            IconButton(
              tooltip: 'Semaine précédente',
              icon: const Icon(Icons.keyboard_arrow_up),
              onPressed: () {
                SoundService.instance.playUi('swipe');
                _controller.animateToPage(_page - 1, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
              },
            ),
            Expanded(
              child: Text(
                'Semaine ${DateFormat('w', 'fr').format(_weekStart(_page))} · '
                '${DateFormat('d MMM', 'fr').format(_weekStart(_page))} – '
                '${DateFormat('d MMM y', 'fr').format(addDays(_weekStart(_page), 6))}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ),
            // switch de style : Calendrier ⇄ Time Blocking — seulement si la barre tient (360 px)
            if (MediaQuery.of(context).size.width >= 430) const StyleSwitch(compact: true),
            const SizedBox(width: 2),
            IconButton(
              tooltip: 'Semaine suivante',
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: () {
                SoundService.instance.playUi('swipe');
                _controller.animateToPage(_page + 1, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
              },
            ),
            // « + » : fenêtre contextuelle de création (tâche / shopping list) pour aujourd'hui,
            // en modal — on reste en mode calendrier
            IconButton(
              key: const ValueKey('agenda_add'),
              tooltip: 'Ajouter une activité aujourd’hui (fenêtre de création)',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () {
                SoundService.instance.playUi('click');
                final now = DateTime.now();
                showEventEditor(context, store, initialDay: DateTime(now.year, now.month, now.day), onOpenDay: widget.onOpenDay);
              },
            ),
          ]),
        ),
        Expanded(
          child: PageView.builder(
            controller: _controller,
            scrollDirection: Axis.vertical, // scroll haut/bas = semaine suivante/précédente
            onPageChanged: (p) {
              SoundService.instance.playUi('swipe');
              setState(() => _page = p);
            },
            itemBuilder: (context, index) => _weekPage(_weekStart(index), s),
          ),
        ),
      ],
    );
  }

  /// Une page = une semaine en grille 2 colonnes × 4 lignes (zigzag classique).
  Widget _weekPage(DateTime weekStart, PlannerSettings s) {
    // ordre zigzag : colonne gauche Lun→Jeu, colonne droite Ven→Dim, puis mini-cal
    final days = List.generate(7, (i) => addDays(weekStart, i));
    final left = days.sublist(0, 4); // Lun Mar Mer Jeu
    final right = days.sublist(4, 7); // Ven Sam Dim
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: Column(children: [for (final d in left) Expanded(child: _dayCell(d, s))])),
          const SizedBox(width: 6),
          Expanded(
            child: Column(children: [
              for (final d in right) Expanded(child: _dayCell(d, s)),
              Expanded(child: _miniCalCell(weekStart, s)), // case libre en bas à droite
            ]),
          ),
        ],
      ),
    );
  }

  /// Grande case d'un jour : nom du jour + date en haut, tous les RDV listés dessous.
  Widget _dayCell(DateTime day, PlannerSettings s) {
    final isToday = isSameDay(day, DateTime.now());
    final dayColor = Color(s.weekdayColor(day.weekday));
    final evts = store.eventsOn(day)..sort((a, b) => (a.startMinutes ?? 1440).compareTo(b.startMinutes ?? 1440));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: isToday ? dayColor.withValues(alpha: dark ? 0.30 : 0.20) : (dark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            SoundService.instance.playUi('click');
            // MODE CALENDRIER : on RESTE en mode calendrier → la fenêtre contextuelle
            // de création (tâche / shopping list…) s'ouvre EN MODAL au-dessus de l'agenda,
            // sans repasser en mode block.
            showEventEditor(context, store, initialDay: day, onOpenDay: widget.onOpenDay);
          },
          // appui long sur la case = voir le détail du jour (vue Jour)
          onLongPress: () {
            HapticFeedback.mediumImpact();
            widget.onOpenDay(day);
          },
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: dayColor.withValues(alpha: isToday ? 0.9 : 0.45), width: isToday ? 1.6 : 0.8),
            ),
            padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // « Lundi 8 déc. » en haut à gauche de la case
                Row(children: [
                  Text('${_cap(DateFormat('EEEE', 'fr').format(day))} ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: dayColor)),
                  Text(DateFormat('d MMM', 'fr').format(day).replaceAll('.', ''), style: TextStyle(fontSize: 11, color: dark ? Colors.white70 : Colors.black54)),
                  if (isToday) ...[const SizedBox(width: 4), const Text('· aujourd’hui', style: TextStyle(fontSize: 9, color: Colors.grey))],
                ]),
                const SizedBox(height: 2),
                Expanded(
                  child: evts.isEmpty
                      ? const SizedBox.shrink()
                      : ListView(
                          children: [
                            for (final e in evts.take(8))
                              // tap sur la ligne = fiche détail (édition normale, en modal :
                              // le calendrier reste visible en arrière-plan) ; appui long = éditeur direct
                              GestureDetector(
                                onTap: () => showEventDetailSheet(context, store, e, onEdit: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: widget.onOpenDay)),
                                onLongPress: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: widget.onOpenDay),
                                child: Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Row(children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    margin: const EdgeInsets.only(right: 5),
                                    decoration: BoxDecoration(
                                      color: e.customColor != null ? Color(e.customColor!) : (store.categoryOf(e) != null ? Color(store.categoryOf(e)!.color) : dayColor),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  if (e.startMinutes != null)
                                    Text('${_hm(e.startMinutes!)}${e.endMinutes != null ? '–${_hm(e.endMinutes!)}' : ''} ', style: const TextStyle(fontSize: 9.5, color: Colors.grey)),
                                  Expanded(
                                    child: Text(
                                      '${e.emoji != null ? '${e.emoji} ' : ''}${e.title}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        decoration: e.done ? TextDecoration.lineThrough : null,
                                        // titre coloré façon calendrier classique (couleur de l'événement/catégorie)
                                        color: e.done ? Colors.grey : (e.customColor != null ? Color(e.customColor!) : (store.categoryOf(e) != null ? Color(store.categoryOf(e)!.color) : null)),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ]),
                              ),
                              ),
                            if (evts.length > 8) Text('… +${evts.length - 8}', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Case mini-calendrier : le MOIS complet en ultra simplifié (ultra simplifié) —
  /// en-tête L M M J V S D, dimanches et jours fériés en rouge, aujourd’hui cerclé,
  /// pastilles de couleur sous les jours avec événements. Tap → ouvre le jour.
  Widget _miniCalCell(DateTime weekStart, PlannerSettings s) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    // mois contenant le milieu de la semaine affichée
    final mid = addDays(weekStart, 3);
    final month = DateTime(mid.year, mid.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final lead = (DateTime(month.year, month.month, 1).weekday - s.startOfWeek) % 7;
    final today = DateTime.now();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: dark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => widget.onOpenDay(month), // tap sur le titre → vue du mois
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withValues(alpha: 0.4), width: 0.8),
            ),
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.calendar_month, size: 13, color: Colors.grey),
                  const SizedBox(width: 4),
                  Text(DateFormat('MMMM yyyy', 'fr').format(month), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
                ]),
                const SizedBox(height: 4),
                // en-tête L M M J V S D
                Row(
                  children: List.generate(7, (i) {
                    final wd = ((s.startOfWeek - 1 + i) % 7) + 1;
                    return Expanded(
                      child: Center(
                        child: Text(
                          DateFormat('E', 'fr').format(DateTime(2024, 1, wd)).substring(0, 1).toUpperCase(),
                          style: TextStyle(fontSize: 8, fontWeight: FontWeight.w700, color: Color(s.weekdayColor(wd))),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 1, crossAxisSpacing: 1),
                    // grille complète 42 cellules : trous remplis par les jours
                    // du mois précédent / suivant (grisés, ex. « L30 » … « D10 »)
                    itemCount: fullMonthGrid(month, s.startOfWeek).length,
                    itemBuilder: (context, index) {
                      final day = fullMonthGrid(month, s.startOfWeek)[index];
                      return _miniDay(day, s, today, inMonth: day.month == month.month && day.year == month.year);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Mini-jour du mini-calendrier : numéro (rouge si dimanche/férié, cerclé si aujourd’hui,
  /// grisé « L30 »/« D10 » si jour d’un autre mois) + pastilles de couleur des événements.
  Widget _miniDay(DateTime day, PlannerSettings s, DateTime today, {required bool inMonth}) {
    final dayColor = Color(s.weekdayColor(day.weekday));
    final evts = store.eventsOn(day);
    final isToday = isSameDay(day, today);
    final isSunday = day.weekday == 7;
    final holiday = frenchHolidayName(day);
    final special = isSunday || holiday != null;
    // jour d'un autre mois : on affiche « L30 » (lettre du jour + numéro) en grisé
    final label = inMonth ? '${day.day}' : '${DateFormat('E', 'fr').format(day).substring(0, 1).toUpperCase()}${day.day}';
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () {
        SoundService.instance.playUi('click');
        widget.onOpenDay(day);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: isToday ? BoxDecoration(shape: BoxShape.circle, border: Border.all(color: dayColor, width: 1.6)) : null,
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: inMonth ? 8.5 : 6.5,
                  fontWeight: isToday ? FontWeight.w900 : FontWeight.w600,
                  color: !inMonth
                      ? Colors.grey.withValues(alpha: 0.55)
                      : isToday
                          ? dayColor
                          : (special ? Colors.redAccent : null),
                ),
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final e in evts.take(2))
                Container(
                  width: 4,
                  height: 4,
                  margin: const EdgeInsets.only(right: 1),
                  decoration: BoxDecoration(
                    color: e.customColor != null ? Color(e.customColor!) : (store.categoryOf(e) != null ? Color(store.categoryOf(e)!.color) : dayColor),
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}
