import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import 'event_editor.dart';

/// Grille **time-blocking** de la semaine (cœur d'Avinity, en libre) :
/// 7 colonnes-jours sur une ligne de temps 24 h, blocs colorés par
/// catégorie/couleur perso, **glisser vertical = déplacer**, **poignée basse
/// = étirer**, aimantation sur 15/30/60 min, tap sur le vide = créer à ce créneau.
const double kHourHeight = 44.0;

class BlockWeekGrid extends StatelessWidget {
  const BlockWeekGrid({super.key, required this.weekStart, required this.onOpenDay});

  final DateTime weekStart;
  final void Function(DateTime) onOpenDay;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final today = DateTime.now();
    final todayDay = DateTime(today.year, today.month, today.day);
    final days = List.generate(7, (i) => startOfWeekFor(weekStart, s.startOfWeek).add(Duration(days: i)));
    final totalH = 24 * kHourHeight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // en-tête des jours (nom + date, pastille couleur du jour)
        Row(
          children: [
            const SizedBox(width: 44),
            for (final d in days)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                    color: Color(s.weekdayColor(d.weekday)),
                    borderRadius: BorderRadius.circular(9),
                    border: d == todayDay ? Border.all(color: Colors.black87, width: 2) : null,
                    boxShadow: d == todayDay ? [BoxShadow(color: Color(s.weekdayColor(d.weekday)).withValues(alpha: 0.5), blurRadius: 7, offset: const Offset(0, 2))] : null,
                  ),
                  child: Column(
                    children: [
                      Text(
                        DateFormat('E', 'fr').format(d).substring(0, 3).toUpperCase(),
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                      Text('${d.day}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // colonne des heures
                SizedBox(
                  width: 44,
                  height: totalH,
                  child: Stack(
                    children: List.generate(25, (h) => Positioned(
                          top: h * kHourHeight - 6,
                          left: 0,
                          right: 0,
                          child: Text('${h.toString().padLeft(2, '0')}h', textAlign: TextAlign.right, style: TextStyle(fontSize: 9, color: Colors.grey.shade600)),
                        )),
                  ),
                ),
                // colonnes jours
                for (final d in days)
                  Expanded(
                    child: _BlockColumn(day: d, isToday: d == todayDay, totalHeight: totalH, onOpenDay: onOpenDay),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BlockColumn extends StatefulWidget {
  const _BlockColumn({required this.day, required this.isToday, required this.totalHeight, required this.onOpenDay});

  final DateTime day;
  final bool isToday;
  final double totalHeight;
  final void Function(DateTime) onOpenDay;

  @override
  State<_BlockColumn> createState() => _BlockColumnState();
}

class _BlockColumnState extends State<_BlockColumn> {
  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final snap = s.snapMinutes;
    final events = store.eventsOn(widget.day).where((e) => !e.isTask && e.startMinutes != null).toList();
    final accent = Color(s.accentColor);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTapUp: (d) {
        // tap sur le vide : crée un bloc à ce créneau aimanté
        final minutes = snapMinutesOf((d.localPosition.dy / kHourHeight * 60).round(), snap);
        showEventEditor(context, store, initialDay: widget.day, initialStartMinutes: minutes, onOpenDay: widget.onOpenDay);
      },
      child: Container(
        height: widget.totalHeight,
        decoration: BoxDecoration(
          color: widget.isToday ? accent.withValues(alpha: dark ? 0.10 : 0.05) : null,
          border: Border(left: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: 0.5))),
        ),
        child: Stack(
          children: [
            // lignes horaires + sous-lignes (15 min si snap=15)
            ...List.generate(24, (h) => Positioned(
                  top: (h + 1) * kHourHeight,
                  left: 0,
                  right: 0,
                  child: Divider(height: 1, thickness: h % 1 == 0 ? 0.8 : 0.4, color: Theme.of(context).dividerColor.withValues(alpha: 0.5)),
                )),
            if (snap == 15)
              ...List.generate(24 * 3, (q) => Positioned(
                    top: q * kHourHeight / 4 + kHourHeight / 4,
                    left: 0,
                    right: 0,
                    child: Container(height: 0.5, color: Theme.of(context).dividerColor.withValues(alpha: 0.18)),
                  )),
            // ligne « maintenant »
            if (widget.isToday)
              Positioned(
                top: (DateTime.now().hour * 60 + DateTime.now().minute) / 60 * kHourHeight,
                left: 0,
                right: 0,
                child: Container(height: 2, color: Colors.redAccent),
              ),
            // blocs événements
            for (final e in events)
              _EventBlock(event: e, snap: snap, day: widget.day, onOpenDay: widget.onOpenDay),
          ],
        ),
      ),
    );
  }
}

class _EventBlock extends StatefulWidget {
  const _EventBlock({required this.event, required this.snap, required this.day, required this.onOpenDay});

  final PlannerEvent event;
  final int snap;
  final DateTime day;
  final void Function(DateTime) onOpenDay;

  @override
  State<_EventBlock> createState() => _EventBlockState();
}

class _EventBlockState extends State<_EventBlock> {
  double _dragDelta = 0;
  double _resizeDelta = 0;

  int get _start => widget.event.startMinutes! + (_dragDelta / kHourHeight * 60).round();
  int get _end {
    final base = widget.event.endMinutes ?? (widget.event.startMinutes! + widget.snap);
    return base + (_resizeDelta / kHourHeight * 60).round();
  }

  void _commit({required bool resizing}) {
    final snap = widget.snap;
    var start = snapMinutesOf(_start, snap);
    var end = snapMinutesOf(_end, snap);
    if (end <= start) end = start + snap;
    store.updateEvent(widget.event.copyWith(startMinutes: start, endMinutes: end));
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
    final start = e.startMinutes! + (_dragDelta / kHourHeight * 60).round();
    final end = (e.endMinutes ?? (e.startMinutes! + widget.snap)) + (_resizeDelta / kHourHeight * 60).round();
    final top = start / 60 * kHourHeight;
    final height = ((end - start).clamp(widget.snap, 24 * 60)) / 60 * kHourHeight;

    return Positioned(
      top: top,
      left: 2,
      right: 2,
      height: height,
      child: GestureDetector(
        // drag vertical du corps = déplacer le bloc dans la journée
        onVerticalDragUpdate: (d) => setState(() => _dragDelta += d.delta.dy),
        onVerticalDragEnd: (_) => _commit(resizing: false),
        onTap: () => showEventEditor(context, store, event: e, initialDay: widget.day, onOpenDay: widget.onOpenDay),
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                color: color.withValues(alpha: e.done ? 0.35 : 0.85),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: color, width: 1),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${e.emoji != null ? '${e.emoji} ' : ''}${e.title}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w600, decoration: e.done ? TextDecoration.lineThrough : null),
                  ),
                  if (height > 30)
                    Text(
                      '${_hm(start)}–${_hm(end)}',
                      style: TextStyle(fontSize: 8.5, color: Colors.white.withValues(alpha: 0.9)),
                    ),
                ],
              ),
            ),
            // poignée basse = étirer (redimensionner la durée)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 14,
              child: GestureDetector(
                onVerticalDragUpdate: (d) => setState(() => _resizeDelta += d.delta.dy),
                onVerticalDragEnd: (_) => _commit(resizing: true),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.35),
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(6)),
                  ),
                  child: const Center(child: Icon(Icons.drag_handle, size: 12, color: Colors.white)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _hm(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }
}
