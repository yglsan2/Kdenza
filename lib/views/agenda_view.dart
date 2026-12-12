// ============================================================================
// Vue « Agenda classique » façon calendrier classique : grandes cases par jour, disposées
// en zigzag 2 colonnes (Lun/Mar/Mer/Jeu à gauche, Ven/Sam/Dim à droite), plus
// une case mini-calendrier de la semaine (L19 M20 M21 J22 V23 S24 D25 avec
// pastilles d'événements). Scroll vertical infini : page = semaine suivante /
// précédente (on peut faire défiler des années entières).
// ============================================================================

import 'package:flutter/material.dart';
import '../log.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import '../sounds.dart';
import 'month_view.dart' show frenchHolidayName;
import 'widgets.dart';
import 'event_editor.dart';
import '../i18n.dart';

class AgendaView extends StatefulWidget {
  const AgendaView({super.key, required this.onOpenDay, this.initialMonth});
  final void Function(DateTime) onOpenDay;
  final DateTime? initialMonth; // mois ciblé (clic sur un mini-calendrier de la vue Année)
  /// Switch 2 positions (Time Blocking / Calendrier) — fourni par le shell.

  @override
  State<AgendaView> createState() => _AgendaViewState();
}

class _AgendaViewState extends State<AgendaView> {
  static const _basePage = 5000; // page centrale = semaine courante (scroll infini)
  late final int _initialPage;
  late final PageController _controller;
  int _page = _basePage;
  double? _swipeY; // y du pointer down : filet de sécurité anti-swipe manqué
  int _pageAtDown = _basePage;
  bool _miniCalWeekMode = false; // 8e case : false = mini-mois, true = frise de la semaine

  @override
  void initState() {
    super.initState();
    if (widget.initialMonth != null) {
      // page de la semaine contenant le milieu du mois ciblé
      final mid = DateTime(widget.initialMonth!.year, widget.initialMonth!.month, 15);
      final ws = startOfWeekFor(DateTime(mid.year, mid.month, mid.day), store.settings.startOfWeek);
      final todayWs = startOfWeekFor(appNow(), store.settings.startOfWeek);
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
      final todayWs = startOfWeekFor(appNow(), store.settings.startOfWeek);
      final weeks = (ws.difference(todayWs).inDays / 7).round();
      _page = _basePage + weeks;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.jumpToPage(_page);
      });
    }
  }

  DateTime _weekStart(int page) {
    final today = appNow();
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
              tooltip: T('Semaine précédente'),
              icon: const Icon(Icons.keyboard_arrow_up),
              onPressed: () {
                SoundService.instance.playUi('swipe');
                _controller.animateToPage(_page - 1, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
              },
            ),
            Expanded(
              child: Text(
                '${weekOfLabel(isoWeekNumber(_weekStart(_page)))} · '
                '${DateFormat('d MMM', gLocale).format(_weekStart(_page))} – '
                '${DateFormat('d MMM y', gLocale).format(addDays(_weekStart(_page), 6))}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ),
            // NB : le switch de style (Calendrier ⇄ Time Blocking) vit dans la barre du haut.
            const SizedBox(width: 2),
            IconButton(
              tooltip: T('Semaine suivante'),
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
              tooltip: T('Ajouter une activité aujourd’hui (fenêtre de création)'),
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () {
                SoundService.instance.playUi('click');
                final now = appNow();
                showEventEditor(context, store, initialDay: DateTime(now.year, now.month, now.day), onOpenDay: widget.onOpenDay);
              },
            ),
          ]),
        ),
        Expanded(
          // pleine largeur comme les autres vues (pas de cap) : les cases restent égales
          // grâce au width: double.infinity de _dayCell/_miniCalCell
          // Listener brut : tout swipe vertical > 36 px change de semaine même si le
          // PageView a rebondi (ou qu'une liste interne a pris le geste).
          child: Listener(
            onPointerDown: (e) { _swipeY = e.position.dy; _pageAtDown = _page; },
            onPointerUp: (e) {
              final y0 = _swipeY;
              _swipeY = null;
              if (y0 == null) return;
              final dy = e.position.dy - y0;
              if (dy.abs() < 36) return;
              if (_page != _pageAtDown) return; // le PageView a déjà changé de page
              try {
                final target = (_page + (dy < 0 ? 1 : -1)).clamp(0, 2 * _basePage);
                SoundService.instance.playUi('swipe');
                _controller.animateToPage(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
              } on Exception catch (e) {
                log.warn('agenda_view swipe fallback ignoré', e);
              } catch (e, st) {
                log.error('agenda_view swipe fallback', e, st);
              } finally {
                // _swipeY remis à null : pas de swipe fantôme au geste suivant
              }
            },
            onPointerCancel: (_) => _swipeY = null,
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
    final isToday = isSameDay(day, appNow());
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
            // width: double.infinity -> la carte occupe TOUTE la largeur de la case
            // (sinon le Container rétrécit à son contenu et la case paraît plus étroite)
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: dayColor.withValues(alpha: isToday ? 0.9 : 0.45), width: isToday ? 1.6 : 0.8),
            ),
            padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // « Lundi 8 déc. » en haut à gauche de la case — tronqué proprement
                // sur les petits écrans (jamais de débordement de la case)
                Flexible(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${_cap(DateFormat('EEEE', gLocale).format(day))} ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: dayColor)),
                      TextSpan(text: DateFormat('d MMM', gLocale).format(day).replaceAll('.', ''), style: TextStyle(fontSize: 11, color: dark ? Colors.white70 : Colors.black54)),
                      if (isToday) TextSpan(text: T(' · aujourd’hui'), style: TextStyle(fontSize: 9, color: Colors.grey)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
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
                                    // Flexible : l'heure peut rétrécir si le texte est agrandi (textScale)
                                    Flexible(
                                      child: Text('${_hm(e.startMinutes!)}${e.endMinutes != null ? '–${_hm(e.endMinutes!)}' : ''} ', style: const TextStyle(fontSize: 9.5, color: Colors.grey), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                  Expanded(
                                    child: Text(
                                      '${e.emoji != null ? '${e.emoji} ' : ''}${T(e.title)}',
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

  /// 8e case de la grille (en bas à droite) : mini-vue d'ensemble qui alterne
  /// entre le MINI-Mois (42 jours complets) et la FRISE de la semaine (créneaux occupés).
  /// - tap sur le titre = bascule entre les deux modes ;
  /// - appui long = retour instantané à la semaine d'aujourd'hui.
  Widget _miniCalCell(DateTime weekStart, PlannerSettings s) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    // mois contenant le milieu de la semaine affichée
    final mid = addDays(weekStart, 3);
    final month = DateTime(mid.year, mid.month, 1);
    final today = appNow();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: dark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          // appui long = retour à la semaine d'aujourd'hui
          onLongPress: () {
            HapticFeedback.mediumImpact();
            SoundService.instance.playUi('swipe');
            _controller.animateToPage(_basePage, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
          },
          child: Container(
            width: double.infinity, // la 8e case occupe aussi toute la largeur
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withValues(alpha: 0.4), width: 0.8),
            ),
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // titre : tap = bascule mini-mois ⇄ frise de la semaine
                InkWell(
                  onTap: () => setState(() => _miniCalWeekMode = !_miniCalWeekMode),
                  child: Row(children: [
                    Icon(_miniCalWeekMode ? Icons.view_week : Icons.calendar_month, size: 13, color: Colors.grey),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _miniCalWeekMode
                            ? '${weekOfLabel(isoWeekNumber(weekStart))} · ${DateFormat('d MMM', gLocale).format(weekStart)}'
                            : DateFormat('MMMM yyyy', gLocale).format(month),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.swap_horiz, size: 12, color: Colors.grey), // indice : on peut basculer
                  ]),
                ),
                const SizedBox(height: 4),
                // en-tête L M M J V S D
                Row(
                  children: List.generate(7, (i) {
                    final wd = ((s.startOfWeek - 1 + i) % 7) + 1;
                    return Expanded(
                      child: Center(
                        child: Text(
                          DateFormat('E', gLocale).format(DateTime(2024, 1, wd)).substring(0, 1).toUpperCase(),
                          style: TextStyle(fontSize: 8, fontWeight: FontWeight.w700, color: Color(s.weekdayColor(wd))),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: _miniCalWeekMode
                      ? _weekFrise(weekStart, s)
                      : LayoutBuilder(
                          builder: (context, c) {
                            // les 6 lignes du mois tiennent TOUJOURS dans la case
                            final rowH = (c.maxHeight / 6).clamp(12.0, 24.0);
                            final grid = fullMonthGrid(month, s.startOfWeek);
                            return GridView.builder(
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 7,
                                mainAxisSpacing: 0.5,
                                crossAxisSpacing: 0.5,
                                mainAxisExtent: rowH, // 6 lignes complètes, plus de troncature
                              ),
                              itemCount: grid.length, // 42 cellules (trous remplis, ex. « L30 »…« D10 »)
                              itemBuilder: (context, index) {
                                final day = grid[index];
                                return _miniDay(day, s, today, inMonth: day.month == month.month && day.year == month.year);
                              },
                            );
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

  /// Frise condensée de la semaine (mode « aperçu graphique » de la 8e case) :
  /// 7 colonnes (jours), barres colorées proportionnelles aux créneaux occupés (plage 8 h → 0 h).
  Widget _weekFrise(DateTime weekStart, PlannerSettings s) {
    final days = List.generate(7, (i) => addDays(weekStart, i));
    const dayStart = 8 * 60, dayEnd = 24 * 60; // plage condensée 8 h → 0 h
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final d in days)
          Expanded(
            child: Column(children: [
              Text(
                DateFormat('E', gLocale).format(d).substring(0, 1).toUpperCase(),
                style: TextStyle(fontSize: 7, fontWeight: FontWeight.w700, color: Color(s.weekdayColor(d.weekday))),
              ),
              const SizedBox(height: 2),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final h = c.maxHeight;
                    final evts = store.eventsOn(d).where((e) => !e.isTask && e.startMinutes != null).toList()
                      ..sort((a, b) => (a.startMinutes ?? 0).compareTo(b.startMinutes ?? 0));
                    return Stack(children: [
                      Container(color: Colors.grey.withValues(alpha: 0.12)),
                      for (final e in evts)
                        Positioned(
                          top: ((e.startMinutes! - dayStart) / (dayEnd - dayStart) * h).clamp(0.0, h),
                          height: (((e.endMinutes ?? e.startMinutes! + 60) - e.startMinutes!) / (dayEnd - dayStart) * h).clamp(1.5, h),
                          left: 1,
                          right: 1,
                          child: Container(
                            decoration: BoxDecoration(
                              color: e.customColor != null ? Color(e.customColor!) : (store.categoryOf(e) != null ? Color(store.categoryOf(e)!.color) : Color(s.weekdayColor(d.weekday))),
                              borderRadius: BorderRadius.circular(1.5),
                            ),
                          ),
                        ),
                    ]);
                  },
                ),
              ),
            ]),
          ),
      ],
    );
  }

  /// Mini-jour du mini-calendrier : numéro (rouge si dimanche/férié, cerclé si aujourd’hui,
  /// grisé « L30 »/« D10 » si jour d’un autre mois) + pastilles de couleur des événements.
  /// Mini-jour compacte (Stack : numéro centré + pastilles en bas) pour tenir
  /// dans la hauteur de ligne calculée → les 6 semaines du mois sont visibles.
  Widget _miniDay(DateTime day, PlannerSettings s, DateTime today, {required bool inMonth}) {
    final dayColor = Color(s.weekdayColor(day.weekday));
    final evts = store.eventsOn(day);
    final isToday = isSameDay(day, today);
    final special = day.weekday == 7 || frenchHolidayName(day) != null;
    // jour d'un autre mois : « L30 » (lettre + numéro) en grisé
    final label = inMonth ? '${day.day}' : '${DateFormat('E', gLocale).format(day).substring(0, 1).toUpperCase()}${day.day}';
    return InkWell(
      borderRadius: BorderRadius.circular(3),
      onTap: () {
        SoundService.instance.playUi('click');
        widget.onOpenDay(day);
      },
      child: Stack(children: [
        Center(
          child: Container(
            width: 13,
            height: 13,
            decoration: isToday ? BoxDecoration(shape: BoxShape.circle, border: Border.all(color: dayColor, width: 1.4)) : null,
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: inMonth ? 7.5 : 5.5,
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
        ),
        if (evts.isNotEmpty)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final e in evts.take(2))
                  Container(
                    width: 3,
                    height: 3,
                    margin: const EdgeInsets.symmetric(horizontal: 0.5),
                    decoration: BoxDecoration(
                      color: e.customColor != null ? Color(e.customColor!) : (store.categoryOf(e) != null ? Color(store.categoryOf(e)!.color) : dayColor),
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
      ]),
    );
  }

  static String _hm(int m) => fmtMinutes(m, store.settings.use24hEffective); // AM/PM en EN auto

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}
