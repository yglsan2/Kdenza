import '../palette.dart';
import 'package:flutter/material.dart'; // ré-exporte aussi Feedback.forLongPress
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import '../sounds.dart';
import 'event_editor.dart';
import 'shared_event_sheet.dart';
import '../integrations/links.dart';
import 'widgets.dart';
import '../i18n.dart';

/// Grille **time-blocking** par défaut (fork libre) :
/// - jours en pastilles pleines de la couleur du jour (« LUN » + « 20 nov »,
///   texte noir lisible sur chaque couleur, coins arrondis, taille responsive) ;
/// - créneaux de [gridStartHour] à [gridEndHour] (8 h → 0 h par défaut),
///   **tous visibles d'un coup** (hauteur d'heure adaptative), cases à fine
///   bordure arrondie de la couleur du jour avec petit point discret ;
/// - marqueurs temporels colorés (lignes horizontales à heure fixe) ;
/// - blocs d'activités pleins, couleur choisie, superposés à la grille
///   (heure de début en haut, heure de fin en bas), texte vertical si étroit ;
/// - glisser vertical = déplacer, poignée basse = étirer, aimantation 15/30/60 ;
/// - tap sur le vide = créer à ce créneau ; déposer une tâche = la planifier.
class BlockWeekGrid extends StatelessWidget {
  const BlockWeekGrid({super.key, required this.weekStart, required this.onOpenDay});

  final DateTime weekStart;
  final void Function(DateTime) onOpenDay;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final today = appNow();
    final todayDay = DateTime(today.year, today.month, today.day);
    final days = visibleDaysFor(weekStart, s.daySpan, s.startOfWeek);
    final startH = s.gridStartHour.clamp(0, 23);
    final endH = s.gridEndHour.clamp(startH + 1, 24);
    final hours = endH - startH;

    return Container(
      margin: const EdgeInsets.fromLTRB(6, 0, 6, 6),
      decoration: BoxDecoration(
        // cadre « néon » violet autour de la grille en mode sombre
        border: Theme.of(context).brightness == Brightness.dark
            ? Border.all(color: currentAccent().withValues(alpha: 0.45), width: 1.2)
            : null,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // en-tête des jours : pastille couleur du jour, « LUN » + date en noir
        LayoutBuilder(
          builder: (context, cst) {
            // responsivité : les pastilles rétrécissent sur les petits écrans
            final perDay = (cst.maxWidth - 46) / days.length;
            final k = (perDay / 56).clamp(0.68, 1.0);
            return Row(
              children: [
                const SizedBox(width: 46),
                for (final d in days)
                  Expanded(
                    child: Builder(builder: (context) {
                      final c = Color(s.weekdayColor(d.weekday));
                      const onColor = Color(0xFF1A1A1A); // noir, lisible sur toutes les couleurs
                      final isToday = d == todayDay;
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                        padding: EdgeInsets.symmetric(vertical: 4 * k),
                        decoration: BoxDecoration(
                          color: c,
                          borderRadius: BorderRadius.circular(14), // coins bien arrondis, dynamique
                          border: isToday
                              ? Border.all(color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87, width: 2)
                              : null,
                          boxShadow: isToday
                              ? [BoxShadow(color: c.withValues(alpha: 0.55), blurRadius: 8, offset: const Offset(0, 2))]
                              : null,
                        ),
                        child: Column(
                          children: [
                            Text(
                              DateFormat('E', gLocale).format(d).substring(0, 3).toUpperCase(),
                              style: TextStyle(fontSize: 10 * k, fontWeight: FontWeight.w800, color: onColor),
                            ),
                            Text(
                              DateFormat('d MMM', gLocale).format(d).replaceAll('.', '').toLowerCase(),
                              style: TextStyle(fontSize: 8 * k, fontWeight: FontWeight.w600, color: onColor.withValues(alpha: 0.75)),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
              ],
            );
          },
        ),
        // grille : hauteur d'heure adaptative pour tout voir sans défiler
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final avail = constraints.maxHeight;
              // hauteur exacte : TOUTE la plage horaire tient d'un coup, sans défiler
              // (miniaturisation automatique, même sur petit écran de téléphone)
              final hourH = (avail / hours).clamp(12.0, 64.0);
              final totalH = hours * hourH;
              final grid = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // colonne des heures (blanc en mode sombre pour la lisibilité)
                  SizedBox(
                    width: 46,
                    height: totalH,
                    child: Builder(builder: (context) {
                      final dark = Theme.of(context).brightness == Brightness.dark;
                      final labelColor = dark ? Colors.white.withValues(alpha: 0.85) : Colors.grey.shade600;
                      return Stack(
                        children: List.generate(hours + 1, (i) {
                          final h = startH + i;
                          return Positioned(
                            // label calé dans la gouttière même pour la dernière heure (0 h)
                            top: (i * hourH - 6).clamp(0.0, totalH - 12),
                            left: 0,
                            right: 4,
                            child: Text(
                              fmtTime(context, h * 60, store.settings.use24hEffective),
                              textAlign: TextAlign.right,
                              style: TextStyle(fontSize: 9, color: labelColor),
                            ),
                          );
                        }),
                      );
                    }),
                  ),
                  for (var di = 0; di < days.length; di++)
                    Expanded(
                      child: _BlockColumn(
                        day: days[di],
                        isToday: days[di] == todayDay,
                        startHour: startH,
                        endHour: endH,
                        hourH: hourH,
                        totalHeight: totalH,
                        showMarkerLabels: di == 0,
                        onOpenDay: onOpenDay,
                      ),
                    ),
                ],
              );
              // si la fenêtre est trop petite, on retombe sur un défilement
              return totalH <= avail + 0.5 ? grid : SingleChildScrollView(child: grid);
            },
          ),
        ),
      ],
      ),
    );
  }
}

class _BlockColumn extends StatefulWidget {
  const _BlockColumn({
    required this.day,
    required this.isToday,
    required this.startHour,
    required this.endHour,
    required this.hourH,
    required this.totalHeight,
    required this.showMarkerLabels,
    required this.onOpenDay,
  });

  final DateTime day;
  final bool isToday;
  final int startHour;
  final int endHour;
  final double hourH;
  final double totalHeight;
  final bool showMarkerLabels;
  final void Function(DateTime) onOpenDay;

  @override
  State<_BlockColumn> createState() => _BlockColumnState();
}

class _BlockColumnState extends State<_BlockColumn> {
  final GlobalKey _key = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final snap = s.snapMinutes;
    final events = store.eventsOn(widget.day).where((e) => !e.isTask && e.startMinutes != null).toList();
    // blocs partagés (lecture seule) du ou des plannings rejoints
    final shared = store.sharedOn(widget.day).where((e) => !e.isTask && e.startMinutes != null).toList();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final dayColor = Color(s.weekdayColor(widget.day.weekday));
    // Teinte de case à LUMINOSITÉ FIXE : on garde la teinte du jour mais on
    // normalise value/saturation -> tous les jours ont exactement le même poids
    // visuel (le dimanche/cramoisi ne masque plus les cases).
    final hsv = HSVColor.fromColor(dayColor);
    final cellColor = hsv
        .withValue(0.55) // luminosité cible identique pour tous les jours
        .withSaturation((hsv.saturation * 0.38).clamp(0.0, 1.0))
        .toColor();
    // surbrillance « aujourd'hui » = couleur du jour (normal si aujourd'hui = dimanche)
    final hours = widget.endHour - widget.startHour;

    return DragTarget<DragPayload>(
      onAcceptWithDetails: (details) {
        // déposer une tâche sur la colonne = la planifier à ce créneau
        final p = details.data;
        final e = p.event;
        final box = _key.currentContext?.findRenderObject() as RenderBox?;
        if (box == null) return;
        final local = box.globalToLocal(details.offset);
        final minutes = snapMinutesOf(widget.startHour * 60 + (local.dy / widget.hourH * 60).round(), snap);
        final dur = (e.startMinutes != null && e.endMinutes != null) ? e.endMinutes! - e.startMinutes! : snap;
        final start = minutes.clamp(widget.startHour * 60, widget.endHour * 60 - dur);
        if (p.inboxId != null) {
          // élément de l'inbox déposé sur un créneau = planifié à cette heure
          store.moveInboxToAgenda(p.inboxId!, widget.day, startMinutes: start, endMinutes: start + dur);
        } else {
          store.updateEvent(e.copyWith(date: widget.day, startMinutes: start, endMinutes: start + dur));
        }
        SoundService.instance.playUi('drop'); // bloc déposé = son de pose
        // (plus de son joué au dépôt : bruit de geste « drop » uniquement)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('« ${T(e.title)}${T(' » planifié à ')}${_hm(context, start)} le ${DateFormat('d MMM', gLocale).format(widget.day)}'), duration: const Duration(seconds: 2)),
        );
      },
      builder: (context, candidate, rejected) {
        final hovering = candidate.isNotEmpty;
        return Tooltip(
          message: T('Nouveau bloc à cet horaire (tapoter)'),
          child: GestureDetector(
          key: _key,
          // opaque : le tap sur une case horaire vide est toujours capté
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final box = _key.currentContext?.findRenderObject() as RenderBox?;
            if (box == null) return;
            final local = box.globalToLocal(d.globalPosition);
            final minutes = snapMinutesOf(widget.startHour * 60 + (local.dy / widget.hourH * 60).round(), snap);
            SoundService.instance.playUi('click'); // son de tap sur une case horaire
            // créneau entièrement occupé → dialogue OUI (éditer) / NON (nouveau) / ANNULER
            handleSlotTap(
              context,
              day: widget.day,
              minutes: minutes,
              snapMinutes: snap,
              onEditExisting: (ex) => showEventEditor(context, store, event: ex, initialDay: widget.day, onOpenDay: widget.onOpenDay),
              onCreateNew: () => showEventEditor(context, store, initialDay: widget.day, initialStartMinutes: minutes, onOpenDay: widget.onOpenDay),
            );
          },
          child: Container(
            height: widget.totalHeight,
            decoration: BoxDecoration(
              color: widget.isToday
                  ? cellColor.withValues(alpha: dark ? 0.10 : 0.12)
                  : (hovering ? cellColor.withValues(alpha: 0.07) : null),
            ),
            child: Stack(
              children: [
                // cases horaires : fine bordure arrondie de la couleur du jour + petit point
                for (var h = 0; h < hours; h++)
                  Positioned(
                    top: h * widget.hourH + 1,
                    left: 1.5,
                    right: 1.5,
                    height: widget.hourH - 2,
                    child: Container(
                      decoration: BoxDecoration(
                        // case horaire SUBTILE : teinte éclaircie du jour, faible alpha,
                        // identique en intensité pour tous les jours de la semaine
                        color: cellColor.withValues(alpha: widget.isToday ? (dark ? 0.10 : 0.12) : (dark ? 0.06 : 0.08)),
                        borderRadius: BorderRadius.circular(8), // bords arrondis des cases
                        border: Border.all(
                          // trait très fin, discret, façon filigrane coloré
                          color: cellColor.withValues(alpha: dark ? 0.35 : 0.5),
                          width: 0.5,
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(left: 3),
                          width: 3,
                          height: 3,
                          decoration: BoxDecoration(color: dayColor.withValues(alpha: 0.9), shape: BoxShape.circle),
                        ),
                      ),
                    ),
                  ),
                // marqueurs temporels : ligne horizontale colorée à heure fixe
                for (final m in s.markers)
                  if (m.minutes >= widget.startHour * 60 && m.minutes < widget.endHour * 60)
                    Positioned(
                      top: (m.minutes - widget.startHour * 60) / 60 * widget.hourH,
                      left: 0,
                      right: 0,
                      child: Row(
                        children: [
                          if (widget.showMarkerLabels)
                            Container(
                              margin: const EdgeInsets.only(left: 2),
                              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                              decoration: BoxDecoration(
                                color: Color(m.color),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text('${m.label} ${_hm(context, m.minutes)}', style: const TextStyle(fontSize: 7, color: Colors.white, fontWeight: FontWeight.w700)),
                            ),
                          Expanded(child: Container(height: 1.5, color: Color(m.color).withValues(alpha: 0.85))),
                        ],
                      ),
                    ),
                // ligne « maintenant »
                if (widget.isToday)
                  Positioned(
                    top: (appNow().hour * 60 + appNow().minute - widget.startHour * 60) / 60 * widget.hourH,
                    left: 0,
                    right: 0,
                    child: Row(
                      children: [
                        Container(width: 6, height: 6, decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle)),
                        Expanded(child: Container(height: 2, color: Colors.redAccent)),
                      ],
                    ),
                  ),
                // blocs d'activités superposés à la grille
                for (final e in events)
                  _EventBlock(event: e, snap: snap, day: widget.day, hourH: widget.hourH, startHour: widget.startHour, onOpenDay: widget.onOpenDay),
                // blocs partagés (lecture seule, bordure pointillée + picto people)
                for (final e in shared)
                  _SharedBlock(event: e, day: widget.day, hourH: widget.hourH, startHour: widget.startHour, ownerId: store.sharedOwnerOf(e.id) ?? ''),
              ],
            ),
          ),
          ),
        );
      },
    );
  }

  static String _hm(BuildContext ctx, int minutes) => fmtTime(ctx, minutes, store.settings.use24hEffective);
}

class _EventBlock extends StatefulWidget {
  const _EventBlock({
    required this.event,
    required this.snap,
    required this.day,
    required this.hourH,
    required this.startHour,
    required this.onOpenDay,
  });

  final PlannerEvent event;
  final int snap;
  final DateTime day;
  final double hourH;
  final int startHour;
  final void Function(DateTime) onOpenDay;

  @override
  State<_EventBlock> createState() => _EventBlockState();
}

class _EventBlockState extends State<_EventBlock> {
  double _dragDelta = 0;
  double _resizeDelta = 0;

  int get _start => widget.event.startMinutes! + (_dragDelta / widget.hourH * 60).round();
  int get _end {
    final base = widget.event.endMinutes ?? (widget.event.startMinutes! + widget.snap);
    return base + (_resizeDelta / widget.hourH * 60).round();
  }

  void _commit() {
    final snap = widget.snap;
    var start = snapMinutesOf(_start, snap).clamp(widget.startHour * 60, 1439);
    var end = snapMinutesOf(_end, snap);
    if (end <= start) end = start + snap;
    store.updateEvent(widget.event.copyWith(startMinutes: start, endMinutes: end));
    // (bruit de geste uniquement, via playUi)
    setState(() {
      _dragDelta = 0;
      _resizeDelta = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final cat = store.categoryOf(e);
    final color = e.customColor != null ? Color(e.customColor!) : (cat != null ? Color(cat.color) : const Color(0xFF90A4AE));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final start = e.startMinutes! + (_dragDelta / widget.hourH * 60).round();
    final end = (e.endMinutes ?? (e.startMinutes! + widget.snap)) + (_resizeDelta / widget.hourH * 60).round();
    final top = ((start - widget.startHour * 60) / 60 * widget.hourH).clamp(0.0, 24 * widget.hourH);
    final height = ((end - start).clamp(widget.snap, 24 * 60)) / 60 * widget.hourH;
    final tall = height >= 44;
    // badge visuel de conflit (chevauchement avec un autre bloc, tampons inclus)
    final conflict = store.hasConflict(e);

    return Positioned(
      top: top,
      left: 2.5,
      right: 2.5,
      height: height,
      child: Tooltip(
        message: T('Tap = éditer ou ajouter un bloc partagé · double-tap = zoom fiche · appui long = éditer · déplacer : geste vertical ou poignée du haut (glisser vers un autre jour) · redimensionner : poignée du bas'),
        child: GestureDetector(
        // drag vertical du corps = déplacer le bloc dans la journée
        onVerticalDragUpdate: (d) => setState(() => _dragDelta += d.delta.dy),
        onVerticalDragEnd: (_) => _commit(),
        // tap simple = le bloc occupe tout le créneau → choix OUI (éditer) / NON (nouveau bloc partagé) / ANNULER
        onTap: () => handleSlotTap(
              context,
              day: widget.day,
              minutes: e.startMinutes!,
              snapMinutes: widget.snap,
              onEditExisting: (ex) => showEventEditor(context, store, event: ex, initialDay: widget.day, onOpenDay: widget.onOpenDay),
              onCreateNew: () => showEventEditor(context, store, initialDay: widget.day, initialStartMinutes: e.startMinutes, onOpenDay: widget.onOpenDay),
            ),
        // double-tap = fiche détail zoomée (double-tap sur la fiche = dézoom)
        onDoubleTap: () => showEventDetailSheet(context, store, e, onEdit: () => showEventEditor(context, store, event: e, initialDay: widget.day, onOpenDay: widget.onOpenDay)),
        // appui long = édition directe (modification / suppression)
        onLongPress: () {
          Feedback.forLongPress(context);
          SoundService.instance.playUi('pickup');
          showEventEditor(context, store, event: e, initialDay: widget.day, onOpenDay: widget.onOpenDay);
        },
        child: LayoutBuilder(
          builder: (context, bc) {
            final narrow = bc.maxWidth < 46;
            final vertical = store.settings.adaptiveText && narrow && height >= 58;
            // picto visio si le bloc embarque un lien Meet/Zoom/Teams
            final hasVisio = e.videoLink != null || videoLinkIn('${T(e.title)} ${e.note}') != null;
            return Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: e.done ? 0.35 : (dark ? 0.95 : 0.9)),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: conflict ? Colors.redAccent : color, width: conflict ? 2 : 1),
                    boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 5, offset: const Offset(0, 2))],
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  child: vertical
                      // texte vertical si le bloc est trop étroit (option « texte adaptatif »)
                      ? Center(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: Text(
                              '${e.emoji != null ? '${e.emoji} ' : ''}${T(e.title)} · ${_hm(context, start)}–${_hm(context, end)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w700, decoration: e.done ? TextDecoration.lineThrough : null),
                            ),
                          ),
                        )
                      : tall
                          // bloc haut : heure de début, titre en gras, heure de fin
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_hm(context, start), style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w600, color: Colors.white70)),
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      '${e.emoji != null ? '${e.emoji} ' : ''}${conflict ? '⚠️ ' : ''}${T(e.title)}'
                                      // progression de la checklist, ex. « · ☑ 2/4 »
                                      '${e.subtasks.isNotEmpty ? ' · ☑ ${e.subtaskProgress.$1}/${e.subtaskProgress.$2}' : ''}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        decoration: e.done ? TextDecoration.lineThrough : null,
                                      ),
                                    ),
                                  ),
                                ),
                                Row(children: [
                                  Text(_hm(context, end), style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w600, color: Colors.white70)),
                                  // symbole de rappel 🔔 si un rappel est posé sur le bloc
                                  if (e.reminderMinutes != null) ...[
                                    const SizedBox(width: 3),
                                    const Icon(Icons.notifications_active, size: 8, color: Colors.white70),
                                  ],
                                ]),
                              ],
                            )
                          // bloc court : titre + plage horaire sur une ligne
                          : Center(
                              child: Text(
                                '${e.emoji != null ? '${e.emoji} ' : ''}${conflict ? '⚠️ ' : ''}${T(e.title)} · ${_hm(context, start)}–${_hm(context, end)}${e.reminderMinutes != null ? ' 🔔' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  decoration: e.done ? TextDecoration.lineThrough : null,
                                ),
                              ),
                            ),
                ),
                // poignée haute = déplacer le bloc vers un autre jour / créneau (glisser-déposer)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 12,
                  child: LongPressDraggable<DragPayload>(
                    data: DragPayload(e),
                    onDragStarted: () => HapticFeedback.selectionClick(),
                    feedback: Material(
                      color: Colors.transparent,
                      elevation: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.95), borderRadius: BorderRadius.circular(8)),
                        child: Text(
                          '${e.emoji != null ? '${e.emoji} ' : ''}${T(e.title)} · ${_hm(context, start)}–${_hm(context, end)}',
                          style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    childWhenDragging: Container(
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: color, width: 1),
                      ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.30),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                      ),
                      child: const Center(child: Icon(Icons.drag_indicator, size: 11, color: Colors.white)),
                    ),
                  ),
                ),
                // poignée basse = étirer (redimensionner la durée)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 12,
                  child: GestureDetector(
                    onVerticalDragUpdate: (d) => setState(() => _resizeDelta += d.delta.dy),
                    onVerticalDragEnd: (_) => _commit(),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.30),
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10)),
                      ),
                      child: const Center(child: Icon(Icons.drag_handle, size: 11, color: Colors.white)),
                    ),
                  ),
                ),
                // picto visio en haut à droite si le bloc embarque un lien Meet/Zoom/Teams
                if (hasVisio)
                  const Positioned(
                    top: 2,
                    right: 3,
                    child: Icon(Icons.videocam, size: 10, color: Colors.white),
                  ),
              ],
            );
          },
        ),
        ),
      ),
    );
  }

  static String _hm(BuildContext ctx, int minutes) => fmtTime(ctx, minutes, store.settings.use24hEffective);
}

/// Bloc d'événement PARTAGÉ (lecture seule) : bordure pointillée bleue + picto
/// people. Tap = fiche détail + commentaires (jamais l'éditeur local).
class _SharedBlock extends StatelessWidget {
  const _SharedBlock({
    required this.event,
    required this.day,
    required this.hourH,
    required this.startHour,
    required this.ownerId,
  });

  final PlannerEvent event;
  final DateTime day;
  final double hourH;
  final int startHour;
  final String ownerId;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final cat = store.categoryOf(e);
    final color = e.customColor != null ? Color(e.customColor!) : (cat != null ? Color(cat.color) : Colors.blueGrey);
    final start = e.startMinutes!;
    final end = e.endMinutes ?? (start + 30);
    final top = ((start - startHour * 60) / 60 * hourH).clamp(0.0, 24 * hourH);
    final height = ((end - start).clamp(15, 24 * 60)) / 60 * hourH;

    return Positioned(
      top: top + 1,
      left: 4,
      right: 4,
      height: height - 2,
      child: Tooltip(
        message: T('Événement partagé (lecture seule) — tap = détail & commentaires'),
        child: GestureDetector(
          onTap: () {
            SoundService.instance.playUi('click');
            showSharedEventSheet(context, ownerId, e);
          },
          child: Container(
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: color, width: 1.2, style: BorderStyle.solid),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            child: Row(
              children: [
                const Icon(Icons.people_outline, size: 9, color: Colors.blue),
                const SizedBox(width: 2),
                Expanded(
                  child: Text(
                    '${e.emoji != null && e.emoji!.isNotEmpty ? '${e.emoji} ' : ''}${T(e.title)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: color.computeLuminance() > 0.5 ? Colors.black87 : Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
