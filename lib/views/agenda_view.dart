// ============================================================================
// Vue « Agenda classique » façon Acalendar : grandes cases par jour, disposées
// en zigzag 2 colonnes (Lun/Mar/Mer/Jeu à gauche, Ven/Sam/Dim à droite), plus
// une case mini-calendrier de la semaine (L19 M20 M21 J22 V23 S24 D25 avec
// pastilles d'événements). Scroll vertical infini : page = semaine suivante /
// précédente (on peut faire défiler des années entières).
// ============================================================================

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import '../sounds.dart';
import 'widgets.dart';

class AgendaView extends StatefulWidget {
  const AgendaView({super.key, required this.onOpenDay});
  final void Function(DateTime) onOpenDay;

  @override
  State<AgendaView> createState() => _AgendaViewState();
}

class _AgendaViewState extends State<AgendaView> {
  static const _basePage = 5000; // page centrale = semaine courante (scroll infini)
  final _controller = PageController(initialPage: _basePage);
  int _page = _basePage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
            IconButton(
              tooltip: 'Semaine suivante',
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: () {
                SoundService.instance.playUi('swipe');
                _controller.animateToPage(_page + 1, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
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

  /// Une page = une semaine en grille 2 colonnes × 4 lignes (zigzag Acalendar).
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
                              Padding(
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
                                        color: e.done ? Colors.grey : null,
                                      ),
                                    ),
                                  ),
                                ]),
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

  /// Case mini-calendrier : la semaine en ultra simplifié (L19 M20 M21 J22 V23 S24 D25)
  /// avec une pastille par jour contenant des événements.
  Widget _miniCalCell(DateTime weekStart, PlannerSettings s) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: dark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: 0.4), width: 0.8),
          ),
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('🗓️ Semaine ${DateFormat('w', 'fr').format(weekStart)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11)),
              const SizedBox(height: 4),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 7; i++) _miniDay(addDays(weekStart, i), s),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Mini-jour : « L19 » + pastilles d'événements du jour.
  Widget _miniDay(DateTime day, PlannerSettings s) {
    final dayColor = Color(s.weekdayColor(day.weekday));
    final n = store.eventsOn(day).length;
    final isToday = isSameDay(day, DateTime.now());
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${DateFormat('E', 'fr').format(day).substring(0, 1).toUpperCase()}${day.day}',
          style: TextStyle(
            fontSize: 10,
            fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
            color: isToday ? dayColor : null,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var k = 0; k < n.clamp(0, 3); k++)
              Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.only(right: 1.5),
                decoration: BoxDecoration(color: dayColor, shape: BoxShape.circle),
              ),
          ],
        ),
      ],
    );
  }

  static String _hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}
