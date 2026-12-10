import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../store.dart';
import 'event_editor.dart';
import '../models.dart';
import 'widgets.dart' show fmtTime;
import '../i18n.dart';

/// Onglet SEMAINES TYPES : enregistrer la semaine actuelle comme modèle,
/// puis l'appliquer à une autre semaine en un clic.
class WeekTemplatesTab extends StatelessWidget {
  const WeekTemplatesTab({super.key, required this.weekStart});
  final DateTime weekStart;

  @override
  Widget build(BuildContext context) {
    final names = store.weekTemplates.keys.toList();
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        Row(
          children: [
             Text(T('Semaines types'), style: TextStyle(fontWeight: FontWeight.bold)),
            const Spacer(),
            FilledButton.icon(
              icon: const Icon(Icons.save_outlined, size: 16),
              label:  Text(T('Enregistrer cette semaine')),
              onPressed: () async {
                final ctrl = TextEditingController(text: T('Semaine type'));
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title:  Text(T('Nom de la semaine type')),
                    content: TextField(controller: ctrl, autofocus: true),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child:  Text(T('Annuler'))),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child:  Text(T('Enregistrer'))),
                    ],
                  ),
                );
                if (ok == true && ctrl.text.trim().isNotEmpty) {
                  await store.saveWeekAsTemplate(ctrl.text.trim(), weekStart);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text(T('Semaine type enregistrée ✓'))));
                  }
                }
              },
            ),
          ],
        ),
        if (names.isEmpty)
           Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text(T('Aucune semaine type. Enregistrez votre semaine actuelle pour la réutiliser.'), style: TextStyle(color: Colors.grey)),
          ),
        for (final n in names)
          ListTile(
            leading: const Icon(Icons.view_week),
            title: Text(n),
            subtitle: Text('${store.weekTemplates[n]!.length}${T(' événement(s)')}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.play_circle_outline, color: Colors.green),
                  tooltip: T('Appliquer à cette semaine'),
                  onPressed: () async {
                    final count = await store.applyWeekTemplate(n, weekStart);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$count${T(' événement(s) copiés ✓')}')));
                    }
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                  tooltip: T('Supprimer cette semaine type'),
                  onPressed: () => store.deleteWeekTemplate(n),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Onglet RAPPELS (hors tableau) : tous les rappels programmés, triés par date.
class RemindersTab extends StatelessWidget {
  const RemindersTab({super.key});

  @override
  Widget build(BuildContext context) {
    final reminders = store.events
        .where((e) => e.reminderMinutes != null && e.startMinutes != null && !e.done)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
         Text(T('Rappels hors tableau'), style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        if (reminders.isEmpty)
           Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text(T('Aucun rappel. Ajoutez-en un dans l’éditeur d’un événement horaire (champ « Rappel »).'), style: TextStyle(color: Colors.grey)),
          ),
        for (final e in reminders)
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: Text(e.title),
            subtitle: Text('${DateFormat('EEE d MMM', gLocale).format(e.date)} · ${fmtTime(context, e.startMinutes!, store.settings.use24hEffective)} · ${T('rappel ')}${formatReminder(e.reminderMinutes)} ${T('avant')}'),
            onTap: () => showEventEditor(context, store, event: e, onOpenDay: (_) {}),
          ),
      ],
    );
  }
}
