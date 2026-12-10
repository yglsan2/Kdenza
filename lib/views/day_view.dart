import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../engine.dart';
import '../sounds.dart';
import '../models.dart';
import '../store.dart';
import 'event_editor.dart';
import 'week_strip.dart';
import 'widgets.dart';
import '../i18n.dart';

/// Vue jour : timeline horaire + tâches, façon carnet.
/// Zoom du texte : niveaux discrets à grands sauts (A−/A+), pincement à deux
/// doigts (tactile) et Ctrl+molette (PC) — façon les zooms des concurrents.
class DayView extends StatefulWidget {
  const DayView({super.key, required this.focusedDay, required this.onDayChanged});

  final DateTime focusedDay;
  final void Function(DateTime) onDayChanged;

  @override
  State<DayView> createState() => _DayViewState();
}

class _DayViewState extends State<DayView> {
  double? _pinchBaseZoom; // zoom de départ au début du pincement

  /// PageView de jours **infini** : ±100 000 jours ≈ **±274 ans** de navigation
  /// (autant que les grands agendas concurrents), avec le vrai mouvement de swipe.
  static const _basePage = 100000;
  late final PageController _controller;
  late final DateTime _anchor; // jour de la page centrale
  int _page = _basePage;

  DateTime _dayOf(int page) => addDays(_anchor, page - _basePage);

  @override
  void initState() {
    super.initState();
    _anchor = DateTime(widget.focusedDay.year, widget.focusedDay.month, widget.focusedDay.day);
    _controller = PageController(initialPage: _basePage);
  }

  @override
  void didUpdateWidget(covariant DayView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // navigation externe (clic depuis Mois/Année…) → on saute à la page du jour demandé
    final fd = DateTime(widget.focusedDay.year, widget.focusedDay.month, widget.focusedDay.day);
    if (fd != _dayOf(_page)) {
      final target = _basePage + fd.difference(_anchor).inDays;
      _page = target;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.jumpToPage(target);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setZoom(double z) {
    final s = store.settings;
    store.updateSettings(s.copyWith(dayZoom: z.clamp(0.8, 2.5)));
  }

  @override
  Widget build(BuildContext context) {
    final focusedDay = widget.focusedDay;
    final onDayChanged = widget.onDayChanged;
    final s = store.settings;
    // jour de la page courante du PageView (swipe animé droite→gauche = jour suivant)
    final day = _dayOf(_page);
    final now = appNow();
    final isToday = day == DateTime(now.year, now.month, now.day);
    final events = store.eventsOn(day);
    final timed = events.where((e) => !e.isTask).toList();
    final tasks = events.where((e) => e.isTask).toList();

    // Contrôles latéraux (zoom + actions du jour) : sur écran étroit, ils
    // passent en deuxième ligne pour ne JAMAIS déborder (responsive téléphone).
    final sideControls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // zoom du texte de la journée : niveaux discrets à GRANDS sauts
        // (0,8 → 1,0 → 1,3 → 1,7 → 2,2 → 2,5), persisté dans les réglages.
        // Tactile : pincement à deux doigts. PC : Ctrl + molette.
        IconButton(
          tooltip: T('Zoom arrière (niveau inférieur, texte plus petit)'),
          icon: const Icon(Icons.text_decrease),
          onPressed: () => _setZoom(dayZoomOut(s.dayZoom)),
        ),
        Text('${(s.dayZoom * 100).round()} %', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
        IconButton(
          tooltip: T('Zoom avant (niveau supérieur, texte bien plus gros)'),
          icon: const Icon(Icons.text_increase),
          onPressed: () => _setZoom(dayZoomIn(s.dayZoom)),
        ),
        // réorganiser le reste de la journée (imprévu) : compacte les blocs restants
        if (isToday) ...[
          IconButton(
            tooltip: T('Réorganiser le reste de la journée (décale les blocs restants)'),
            icon: const Icon(Icons.auto_fix_high),
            onPressed: () async {
              final moved = await store.reorganizeRestOfDay(day);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(moved > 0 ? '$moved${T(' bloc(s) décalé(s) ✓')}' : T('Rien à réorganiser')),
                  duration: const Duration(seconds: 2),
                ));
              }
            },
          ),
          // planification auto façon Motion : place les tâches du jour dans les trous libres
          IconButton(
            tooltip: T('Planifier automatiquement les tâches du jour dans les créneaux libres'),
            icon: const Icon(Icons.playlist_add_check),
            onPressed: () async {
              final placed = await store.autoPlanDay(day);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(placed > 0 ? '$placed${T(' tâche(s) placée(s) automatiquement ✓')}' : T('Aucune tâche à planifier')),
                  duration: const Duration(seconds: 2),
                ));
              }
            },
          ),
        ],
      ],
    );
    final titleBlock = Expanded(
      child: InkWell(
        onTap: () => onDayChanged(DateTime(now.year, now.month, now.day)),
        child: Column(
          children: [
            Text(
              dayLabel(day, 'EEEE d MMMM yyyy'),
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (s.showWeekNumber)
              Text(weekOfLabel(isoWeekNumber(day)), style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
            if (isToday)
              Text(T('Aujourd’hui'), style: TextStyle(fontSize: 10, color: currentAccent(), fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
    final navRow = Row(
      children: [
        IconButton(icon: const Icon(Icons.chevron_left), tooltip: T('Jour précédent'), onPressed: () => onDayChanged(addDays(day, -1))),
        titleBlock,
        IconButton(icon: const Icon(Icons.chevron_right), tooltip: T('Jour suivant'), onPressed: () => onDayChanged(addDays(day, 1))),
      ],
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          // LayoutBuilder : un seul rang si la place suffit, deux rangs sinon
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final narrow = constraints.maxWidth < 560;
              return narrow
                  ? Column(children: [navRow, const SizedBox(height: 2), Center(child: sideControls)])
                  : Row(children: [Flexible(child: navRow), sideControls]);
            },
          ),
        ),
        const Divider(height: 1),
        // résumé du jour en chips : tâches faites, temps planifié, prochaine activité
        Builder(
          builder: (ctx) {
            final nowMin = now.hour * 60 + now.minute;
            final load = computeDayLoad(day, store.visibleEvents);
            final tasksDone = tasks.where((e) => e.done).length;
            final plannedH = load.fixedMinutes ~/ 60;
            final plannedM = load.fixedMinutes % 60;
            final nextList = isToday
                ? (timed.where((e) => (e.startMinutes ?? 0) > nowMin).toList()..sort((a, b) => (a.startMinutes ?? 0).compareTo(b.startMinutes ?? 0)))
                : const <PlannerEvent>[];
            final next = nextList.isNotEmpty ? nextList.first : null;
            Widget chip(IconData icon, String label, {Color? color}) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: (color ?? currentAccent()).withValues(alpha: 0.45), width: 0.8),
                    color: (color ?? currentAccent()).withValues(alpha: 0.08),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 12, color: color ?? currentAccent()),
                    const SizedBox(width: 4),
                    Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
                  ]),
                );
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Wrap(
                spacing: 6,
                runSpacing: 2,
                children: [
                  if (tasks.isNotEmpty) chip(Icons.check_circle_outline, '${T('tâches ')}$tasksDone/${tasks.length}'),
                  if (load.fixedMinutes > 0) chip(Icons.schedule, '${plannedH > 0 ? '$plannedH ${T('h')} ' : ''}${plannedM > 0 ? '$plannedM ${T('min')}' : ''}${plannedH > 1 ? T(' planifiés') : T(' planifié')}'.trim()),
                  if (next != null)
                    chip(
                      Icons.arrow_forward,
                      'prochain : ${T(next.title)}${T(' à ')}${fmtTime(ctx, next.startMinutes!, s.use24hEffective)} (dans ${(next.startMinutes! - nowMin)} min)',
                      color: next.customColor != null ? Color(next.customColor!) : null,
                    ),
                ],
              ),
            );
          },
        ),
        WeekStrip(weekStart: day, onOpenDay: onDayChanged, selectedDay: day),
        Expanded(
          // PageView horizontal INFINI : vrai mouvement de swipe entre les jours
          // (droite→gauche = jour suivant, gauche→droite = jour précédent),
          // ±100 000 jours ≈ ±274 ans de navigation (comme les grands agendas).
          child: PageView.builder(
            controller: _controller,
            onPageChanged: (p) {
              if (store.settings.swipeGestures) SoundService.instance.playUi('swipe');
              setState(() => _page = p);
              onDayChanged(_dayOf(p)); // synchronise le shell (titre, fil d'Ariane…)
            },
            itemBuilder: (context, index) {
              final d = _dayOf(index);
              return Listener(
                // PC : Ctrl + molette de la souris = zoom avant/arrière
                onPointerSignal: (sig) {
                  if (sig is PointerScrollEvent && HardwareKeyboard.instance.isControlPressed) {
                    _setZoom(sig.scrollDelta.dy < 0 ? dayZoomIn(store.settings.dayZoom) : dayZoomOut(store.settings.dayZoom));
                  }
                },
                child: GestureDetector(
                  // tactile : pincement à deux doigts = zoom continu, borné 0,8..2,5
                  onScaleStart: (_) => _pinchBaseZoom = store.settings.dayZoom,
                  onScaleUpdate: (details) {
                    final base = _pinchBaseZoom ?? store.settings.dayZoom;
                    _setZoom(base * details.scale);
                  },
                  child: _dayBody(context, d),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
  /// Corps d'une page-jour : liste des RDV (mode calendrier) ou tâches +
  /// timeline horaire (mode time-blocking). [day] = jour de la page.
  Widget _dayBody(BuildContext context, DateTime day) {
    final s = store.settings;
    final now = appNow();
    final isToday = day == DateTime(now.year, now.month, now.day);
    final events = store.eventsOn(day);
    final timed = events.where((e) => !e.isTask).toList();
    final tasks = events.where((e) => e.isTask).toList();
    return ListView(
      children: [
              // MODE CALENDRIER : la vue Jour reste en style calendrier (liste des RDV
              // du jour façon agenda) — on ne repasse PAS en time-block en arrière-plan.
              if (s.acalendarMode) ...[
                _calDayHeader(context, day, s),
                if (events.isEmpty)
                   Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(T('Rien de prévu ce jour — touchez + pour ajouter une activité.'), style: TextStyle(color: Colors.grey)),
                  ),
                for (final e in [...timed, ...tasks]) _calEventRow(context, day, e, s),
              ],
              // MODE TIME BLOCKING : tâches (sans heure) puis timeline horaire
              if (!s.acalendarMode) ...[
              // tâches (sans heure)
              if (tasks.isNotEmpty) ...[
                _section(context, T('Tâches')),
                for (final e in tasks)
                  EventTile(event: e, store: store, zoom: s.dayZoom, onTap: () => showEventDetailSheet(context, store, e, onEdit: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: (_) {}))),
              ],
              // timeline horaire : même plage que la grille semaine (ex. 8 h → 0 h)
              _section(context, 'Horaires'),
              ],
              ...List.generate(s.gridEndHour.clamp(s.gridStartHour + 1, 24) - s.gridStartHour, (i) {
                final h = s.gridStartHour + i;
                // événements CHEVAUCHANT l'heure h (et pas seulement commençant à h)
                final slotEvents = timed.where((e) {
                  final st = e.startMinutes ?? 0;
                  final en = e.endMinutes ?? st;
                  return st < (h + 1) * 60 && en > h * 60;
                }).toList()
                  ..sort((a, b) => (a.startMinutes ?? 0).compareTo(b.startMinutes ?? 0));
                final dayColor = Color(s.weekdayColor(day.weekday));
                final dark = Theme.of(context).brightness == Brightness.dark;
                // mise en évidence de l'heure actuelle (ligne « maintenant »)
                final isCurrentHour = isToday && h == now.hour;
                return InkWell(
                  onTap: () => handleSlotTap(
                    context,
                    day: day,
                    minutes: h * 60,
                    snapMinutes: 60, // une case de la timeline = 1 heure pleine
                    onEditExisting: (ex) => showEventEditor(context, store, event: ex, initialDay: day, onOpenDay: (_) {}),
                    onCreateNew: () => showEventEditor(
                      context,
                      store,
                      initialDay: day,
                      initialStartMinutes: h * 60,
                      onOpenDay: (_) {},
                    ),
                  ),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    constraints: BoxConstraints(minHeight: 40 * s.dayZoom), // la case grandit avec le zoom
                    decoration: BoxDecoration(
                      // case horaire façon bloc : bordure arrondie de la couleur du jour
                      color: dayColor.withValues(alpha: isCurrentHour ? (dark ? 0.20 : 0.16) : (dark ? 0.08 : 0.10)),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isCurrentHour ? currentAccent() : dayColor.withValues(alpha: dark ? 0.55 : 0.7),
                        width: isCurrentHour ? 2 : 0.8,
                      ),
                      boxShadow: isCurrentHour ? [BoxShadow(color: currentAccent().withValues(alpha: 0.35), blurRadius: 6, offset: const Offset(0, 1))] : null,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 52,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4, right: 6),
                            child: Text(
                              fmtTime(context, h * 60, s.use24hEffective),
                              style: TextStyle(
                                fontSize: 11 * s.fontScale * s.dayZoom,
                                fontWeight: isCurrentHour ? FontWeight.w900 : FontWeight.w500,
                                color: isCurrentHour ? currentAccent() : (dark ? Colors.white.withValues(alpha: 0.85) : Colors.grey.shade600),
                              ),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // filet « maintenant » en haut de la case de l'heure courante
                              if (isCurrentHour)
                                Container(
                                  height: 2.5,
                                  margin: const EdgeInsets.only(top: 2, bottom: 2),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(2),
                                    gradient: LinearGradient(colors: [currentAccent(), currentAccent().withValues(alpha: 0.2)]),
                                  ),
                                ),
                              for (final e in slotEvents)
                                // un bloc qui a commencé à une heure précédente apparaît en « suite » (↳)
                                ((e.startMinutes ?? 0) ~/ 60 < h)
                                    ? Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 1.5),
                                        child: Text(
                                          '↳ ${T(e.title)}${T(' (jusqu’à ')}${fmtTime(context, e.endMinutes ?? e.startMinutes ?? 0, s.use24hEffective)})',
                                          style: TextStyle(
                                            fontSize: 11 * s.fontScale * s.dayZoom,
                                            fontStyle: FontStyle.italic,
                                            color: (e.customColor != null ? Color(e.customColor!) : dayColor).withValues(alpha: 0.85),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      )
                                    : EventTile(event: e, store: store, zoom: s.dayZoom, onTap: () => showEventDetailSheet(context, store, e, onEdit: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: (_) {}))),
                              const SizedBox(height: 4),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
      ],
    );
  }


  Widget _section(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Row(children: [
          Text(label.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: currentAccent(), letterSpacing: 1.2)),
          const SizedBox(width: 10),
          Expanded(child: Container(height: 2, decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), gradient: LinearGradient(colors: [currentAccent().withValues(alpha: 0.7), currentAccent().withValues(alpha: 0)])))),
        ]),
      );

  /// En-tête du jour en style calendrier (nom du jour coloré + bouton « + »).
  Widget _calDayHeader(BuildContext context, DateTime day, PlannerSettings s) {
    final dayColor = Color(s.weekdayColor(day.weekday));
    final name = DateFormat('EEEE', gLocale).format(day);
    final cap = name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Row(children: [
        Text('$cap ${DateFormat('d MMM', gLocale).format(day)}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: dayColor)),
        const Spacer(),
        IconButton(
          tooltip: T('Ajouter une activité ce jour'),
          icon: const Icon(Icons.add_circle_outline),
          onPressed: () => showEventEditor(context, store, initialDay: day, onOpenDay: (_) {}),
        ),
      ]),
    );
  }

  /// Ligne d'événement en style calendrier : tap = fiche détail (édition normale),
  /// appui long = éditeur direct. Le tout en modal → le calendrier reste visible derrière.
  Widget _calEventRow(BuildContext context, DateTime day, PlannerEvent e, PlannerSettings s) {
    final cat = store.categoryOf(e);
    final color = e.customColor != null ? Color(e.customColor!) : (cat != null ? Color(cat.color) : Color(s.weekdayColor(day.weekday)));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => showEventDetailSheet(context, store, e, onEdit: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: (_) {})),
      onLongPress: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: (_) {}),
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: e.done ? 0.10 : (dark ? 0.16 : 0.12)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.6), width: 0.8),
        ),
        child: Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          if (e.startMinutes != null) ...[
            Text(
              '${fmtTime(context, e.startMinutes!, s.use24hEffective)}${e.endMinutes != null ? '–${fmtTime(context, e.endMinutes!, s.use24hEffective)}' : ''}',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              '${e.emoji != null ? '${e.emoji} ' : ''}${T(e.title)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w700, decoration: e.done ? TextDecoration.lineThrough : null),
            ),
          ),
          if (e.reminderMinutes != null) const Icon(Icons.notifications_active, size: 14, color: Colors.grey),
          if (e.attachments.isNotEmpty) const Icon(Icons.attach_file, size: 14, color: Colors.grey),
        ]),
      ),
    );
  }
}
