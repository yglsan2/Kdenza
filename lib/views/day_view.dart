import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../sounds.dart';
import '../store.dart';
import 'event_editor.dart';
import 'week_strip.dart';
import 'widgets.dart';

/// Vue jour : timeline horaire + tâches, façon carnet.
class DayView extends StatelessWidget {
  const DayView({super.key, required this.focusedDay, required this.onDayChanged});

  final DateTime focusedDay;
  final void Function(DateTime) onDayChanged;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final day = DateTime(focusedDay.year, focusedDay.month, focusedDay.day);
    final now = DateTime.now();
    final isToday = day == DateTime(now.year, now.month, now.day);
    final events = store.eventsOn(day);
    final timed = events.where((e) => !e.isTask).toList();
    final tasks = events.where((e) => e.isTask).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => onDayChanged(day.subtract(const Duration(days: 1)))),
              Expanded(
                child: InkWell(
                  onTap: () => onDayChanged(DateTime(now.year, now.month, now.day)),
                  child: Column(
                    children: [
                      Text(
                        DateFormat('EEEE d MMMM yyyy', 'fr').format(day),
                        style: Theme.of(context).textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      if (s.showWeekNumber)
                        Text('Semaine ${isoWeekNumber(day)}', style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
                      if (isToday)
                        Text('Aujourd’hui', style: TextStyle(fontSize: 10, color: currentAccent(), fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => onDayChanged(day.add(const Duration(days: 1)))),
              // zoom du texte de la journée (A− / A+), persisté dans les réglages
              IconButton(
                tooltip: 'Zoom arrière (texte plus petit)',
                icon: const Icon(Icons.text_decrease),
                onPressed: () => store.updateSettings(s.copyWith(dayZoom: (s.dayZoom - 0.1).clamp(0.8, 2.5))),
              ),
              Text('${(s.dayZoom * 100).round()} %', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              IconButton(
                tooltip: 'Zoom avant (texte plus gros)',
                icon: const Icon(Icons.text_increase),
                onPressed: () => store.updateSettings(s.copyWith(dayZoom: (s.dayZoom + 0.1).clamp(0.8, 2.5))),
              ),
              // réorganiser le reste de la journée (imprévu) : compacte les blocs restants
              if (isToday) ...[
                IconButton(
                  tooltip: 'Réorganiser le reste de la journée (décale les blocs restants)',
                  icon: const Icon(Icons.auto_fix_high),
                  onPressed: () async {
                    final moved = await store.reorganizeRestOfDay(day);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(moved > 0 ? '$moved bloc(s) décalé(s) ✓' : 'Rien à réorganiser'),
                        duration: const Duration(seconds: 2),
                      ));
                    }
                  },
                ),
                // planification auto façon Motion : place les tâches du jour dans les trous libres
                IconButton(
                  tooltip: 'Planifier automatiquement les tâches du jour dans les créneaux libres',
                  icon: const Icon(Icons.playlist_add_check),
                  onPressed: () async {
                    final placed = await store.autoPlanDay(day);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(placed > 0 ? '$placed tâche(s) placée(s) automatiquement ✓' : 'Aucune tâche à planifier'),
                        duration: const Duration(seconds: 2),
                      ));
                    }
                  },
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        WeekStrip(weekStart: day, onOpenDay: onDayChanged),
        Expanded(
          // swipe horizontal pour passer au jour précédent/suivant (si activé)
          child: GestureDetector(
            // opaque : le swipe est capté même entre les éléments de la liste
            behavior: HitTestBehavior.opaque,
            onHorizontalDragEnd: store.settings.swipeGestures
                ? (details) {
                    final vx = details.velocity.pixelsPerSecond.dx;
                    if (vx < -250) {
                      HapticFeedback.lightImpact(); // retour tactile discret
                      SoundService.instance.playUi('swipe'); // son de glissé
                      onDayChanged(day.add(const Duration(days: 1)));
                    } else if (vx > 250) {
                      HapticFeedback.lightImpact();
                      SoundService.instance.playUi('swipe');
                      onDayChanged(day.subtract(const Duration(days: 1)));
                    }
                  }
                : null,
            child: ListView(
            children: [
              // tâches (sans heure)
              if (tasks.isNotEmpty) ...[
                _section(context, 'Tâches'),
                for (final e in tasks)
                  EventTile(event: e, store: store, zoom: s.dayZoom, onTap: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: (_) {})),
              ],
              // timeline horaire : même plage que la grille semaine (ex. 8 h → 0 h)
              _section(context, 'Horaires'),
              ...List.generate(s.gridEndHour.clamp(s.gridStartHour + 1, 24) - s.gridStartHour, (i) {
                final h = s.gridStartHour + i;
                final slotEvents = timed.where((e) => (e.startMinutes ?? 0) ~/ 60 == h).toList();
                final dayColor = Color(s.weekdayColor(day.weekday));
                final dark = Theme.of(context).brightness == Brightness.dark;
                return InkWell(
                  onTap: () => showEventEditor(
                    context,
                    store,
                    initialDay: day,
                    initialStartMinutes: h * 60,
                    onOpenDay: (_) {},
                  ),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    constraints: BoxConstraints(minHeight: 40 * s.dayZoom), // la case grandit avec le zoom
                    decoration: BoxDecoration(
                      // case horaire façon bloc : bordure arrondie de la couleur du jour
                      color: dayColor.withValues(alpha: dark ? 0.08 : 0.10),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: dayColor.withValues(alpha: dark ? 0.55 : 0.7), width: 0.8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 52,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4, right: 6),
                            child: Text(
                              fmtTime(context, h * 60, s.use24h),
                              style: TextStyle(fontSize: 11 * s.fontScale * s.dayZoom, color: dark ? Colors.white.withValues(alpha: 0.85) : Colors.grey.shade600),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final e in slotEvents)
                                EventTile(event: e, store: store, zoom: s.dayZoom, onTap: () => showEventEditor(context, store, event: e, initialDay: day, onOpenDay: (_) {})),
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
          ),
          ),
        ),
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
}
