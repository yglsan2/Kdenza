import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';

String fmtTime(BuildContext context, int minutes, bool use24h) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (use24h) return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  final h12 = ((h + 11) % 12) + 1;
  final suffix = h < 12 ? 'AM' : 'PM';
  return '$h12:${m.toString().padLeft(2, '0')} $suffix';
}

/// Pastille d'événement colorée par catégorie, avec case à cocher si tâche.
class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event, required this.store, this.onTap, this.compact = false});

  final PlannerEvent event;
  final PlannerStore store;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cat = store.categoryOf(event);
    // couleur propre à l'événement > couleur de catégorie > gris
    final base = event.customColor != null
        ? Color(event.customColor!)
        : (cat != null ? Color(cat.color) : const Color(0xFF90A4AE));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final s = store.settings;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1.5),
      child: Material(
        color: base.withValues(alpha: event.done ? 0.30 : (dark ? 0.22 : 0.14)),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: base.withValues(alpha: dark ? 0.55 : 0.45), width: 0.8),
          ),
          child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: compact ? 3 : 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (event.isTask)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: Checkbox(
                      value: event.done,
                      fillColor: WidgetStateProperty.all(base),
                      checkColor: Colors.white,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: (_) => store.toggleDone(event.id),
                    ),
                  )
                else
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(top: 5, right: 4),
                    decoration: BoxDecoration(color: base, shape: BoxShape.circle),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${event.carried ? '↷ ' : ''}${event.emoji != null ? '${event.emoji} ' : ''}${event.title}',
                        maxLines: compact ? 2 : 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: (compact ? 11 : 12.5) * s.fontScale,
                          decoration: event.done ? TextDecoration.lineThrough : null,
                          color: event.done ? Colors.grey : null,
                          fontWeight: event.isTask ? FontWeight.w400 : FontWeight.w600,
                        ),
                      ),
                      if (!event.isTask && event.startMinutes != null && !compact)
                        Text(
                          '${fmtTime(context, event.startMinutes!, s.use24h)}${event.endMinutes != null ? ' – ${fmtTime(context, event.endMinutes!, s.use24h)}' : ''}',
                          style: TextStyle(fontSize: 10.5 * s.fontScale, color: Colors.black54),
                        ),
                    ],
                  ),
                ),
                if (!event.recurrence.isNone)
                  const Icon(Icons.repeat, size: 11, color: Colors.black45),
                if (event.reminderMinutes != null)
                  const Icon(Icons.notifications_active_outlined, size: 11, color: Colors.black45),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}
