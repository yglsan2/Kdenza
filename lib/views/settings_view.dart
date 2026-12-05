import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../models.dart';
import 'package:intl/intl.dart';

import '../palette.dart';
import 'color_picker.dart';
import 'lock_view.dart';
import '../store.dart';

/// Réglages — tout est gratuit, rien n'est verrouillé (contrairement aux
/// planners propriétaires) : thèmes de page, couleur d'accent, début de
/// semaine, taille de police, rappels par défaut, export.
class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListView(
        children: [
          _section(context, 'Apparence'),
          ListTile(
            leading: const Icon(Icons.wb_sunny_outlined),
            title: const Text('Mode sombre'),
            trailing: Switch(value: s.darkMode, onChanged: (v) => store.updateSettings(s.copyWith(darkMode: v))),
          ),
          ListTile(
            leading: const Icon(Icons.format_color_fill_outlined),
            title: const Text('Couleur de page'),
            subtitle: const Text('Thèmes papier, ou couleur libre (hex / pipette / RVB)'),
            trailing: CircleAvatar(radius: 14, backgroundColor: Color(Palette.pageColorFor(s.pageColor, s.darkMode)), child: const Icon(Icons.chevron_right, size: 16)),
            onTap: () async {
              final c = await showColorPickerDialog(context, initial: s.pageColor, title: 'Couleur de page');
              if (c != null) store.updateSettings(s.copyWith(pageColor: c));
            },
          ),
          _swatchRow(
            colors: Palette.pageThemes.keys.toList(),
            current: s.pageColor,
            onTap: (c) => store.updateSettings(s.copyWith(pageColor: c)),
          ),
          ListTile(
            leading: const Icon(Icons.check_box_outlined),
            title: const Text('Couleur des cases cochées (accent)'),
            subtitle: const Text('Presets, ou panneau complet couleur'),
            trailing: CircleAvatar(radius: 14, backgroundColor: Color(s.accentColor)),
            onTap: () async {
              final c = await showColorPickerDialog(context, initial: s.accentColor, title: 'Couleur d’accent');
              if (c != null) store.updateSettings(s.copyWith(accentColor: c));
            },
          ),
          _swatchRow(
            colors: Palette.accents.keys.toList(),
            current: s.accentColor,
            onTap: (c) => store.updateSettings(s.copyWith(accentColor: c)),
          ),
          _section(context, 'Code couleur des jours (bandeau semaine)'),
          ...List.generate(7, (i) {
            final wd = ((s.startOfWeek - 1 + i) % 7) + 1; // ordre selon début de semaine
            final name = DateFormat('EEEE', 'fr').format(DateTime(2024, 1, wd));
            final color = s.weekdayColor(wd);
            return ListTile(
              dense: true,
              leading: const Icon(Icons.crop_square),
              title: Text(name[0].toUpperCase() + name.substring(1)),
              trailing: CircleAvatar(radius: 14, backgroundColor: Color(color)),
              onTap: () async {
                final picked = await showColorPickerDialog(context, initial: color, title: 'Couleur du $name');
                if (picked == null) return;
                final list = List<int>.generate(7, (k) => s.weekdayColor(k + 1));
                list[wd - 1] = picked;
                store.updateSettings(s.copyWith(weekdayColors: list));
              },
            );
          }),
          ListTile(
            leading: const Icon(Icons.font_download_outlined),
            title: const Text('Police'),
            trailing: DropdownButton<String>(
              value: s.fontFamily.isEmpty ? '' : s.fontFamily,
              items: const [
                DropdownMenuItem(value: '', child: Text('Système')),
                DropdownMenuItem(value: 'serif', child: Text('Serif')),
                DropdownMenuItem(value: 'monospace', child: Text('Monospace')),
                DropdownMenuItem(value: 'cursive', child: Text('Cursive')),
              ],
              onChanged: (v) => store.updateSettings(s.copyWith(fontFamily: v ?? '')),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.text_fields),
            title: const Text('Taille du texte'),
            subtitle: Slider(
              value: s.fontScale,
              min: 0.85,
              max: 1.4,
              divisions: 11,
              label: '${(s.fontScale * 100).round()} %',
              onChanged: (v) => store.updateSettings(s.copyWith(fontScale: v)),
            ),
          ),
          _section(context, 'Semaine'),
          ListTile(
            leading: const Icon(Icons.grid_on),
            title: const Text('Aimantation des blocs (time-blocking)'),
            trailing: DropdownButton<int>(
              value: s.snapMinutes,
              items: const [
                DropdownMenuItem(value: 15, child: Text('15 min')),
                DropdownMenuItem(value: 30, child: Text('30 min')),
                DropdownMenuItem(value: 60, child: Text('60 min')),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(snapMinutes: v)) : null,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.view_week_outlined),
            title: const Text('Jours affichés en vue semaine'),
            trailing: DropdownButton<int>(
              value: s.daySpan,
              items: const [
                DropdownMenuItem(value: 7, child: Text('7 jours (semaine)')),
                DropdownMenuItem(value: 5, child: Text('5 jours (lun–ven)')),
                DropdownMenuItem(value: 3, child: Text('VSD (ven–dim)')),
                DropdownMenuItem(value: 2, child: Text('Week-end (sam–dim)')),
                DropdownMenuItem(value: 1, child: Text('1 jour')),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(daySpan: v)) : null,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: const Text('Grille time-blocking de… à 0 h'),
            trailing: DropdownButton<int>(
              value: s.gridStartHour,
              items: const [
                DropdownMenuItem(value: 0, child: Text('0 h (journée complète)')),
                DropdownMenuItem(value: 6, child: Text('6 h → 0 h')),
                DropdownMenuItem(value: 8, child: Text('8 h → 0 h')),
                DropdownMenuItem(value: 12, child: Text('12 h → 0 h')),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(gridStartHour: v)) : null,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.first_page),
            title: const Text('Premier jour de la semaine'),
            trailing: DropdownButton<int>(
              value: s.startOfWeek,
              items: const [
                DropdownMenuItem(value: 1, child: Text('Lundi')),
                DropdownMenuItem(value: 7, child: Text('Dimanche')),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(startOfWeek: v)) : null,
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.tag),
            title: const Text('Numéro de semaine'),
            value: s.showWeekNumber,
            onChanged: (v) => store.updateSettings(s.copyWith(showWeekNumber: v)),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.schedule),
            title: const Text('Heures au format 24 h'),
            value: s.use24h,
            onChanged: (v) => store.updateSettings(s.copyWith(use24h: v)),
          ),
          _section(context, 'Rappels'),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Rappel par défaut'),
            trailing: DropdownButton<int>(
              value: s.defaultReminderMinutes,
              items: const [
                DropdownMenuItem(value: 0, child: Text('Aucun')),
                DropdownMenuItem(value: 5, child: Text('5 min')),
                DropdownMenuItem(value: 15, child: Text('15 min')),
                DropdownMenuItem(value: 30, child: Text('30 min')),
                DropdownMenuItem(value: 60, child: Text('1 h')),
                DropdownMenuItem(value: 1440, child: Text('1 jour')),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(defaultReminderMinutes: v)) : null,
            ),
          ),
          _section(context, 'Catégories (code couleur)'),
          ...store.categories.map(
            (c) => ListTile(
              leading: CircleAvatar(backgroundColor: Color(c.color), radius: 12),
              title: Text(c.name),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: () => _editCategory(context, c),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20, color: Colors.redAccent),
                    onPressed: () => store.removeCategory(c.id),
                  ),
                ],
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.add_circle_outline),
            title: const Text('Nouvelle catégorie'),
            onTap: () => _editCategory(context, null),
          ),
          _section(context, 'Sécurité'),
          ListTile(
            leading: Icon(s.appLockPin == null ? Icons.lock_open_outlined : Icons.lock_outline),
            title: const Text('Verrouillage de l’appli (gratuit)'),
            subtitle: Text(s.appLockPin == null
                ? 'Aucun verrou — définissez un PIN à 4 chiffres'
                : 'PIN activé${s.useBiometric ? ' + biométrie' : ''} — modifier ou désactiver'),
            onTap: () => configureLockPin(context),
          ),
          if (s.appLockPin != null)
            SwitchListTile(
              secondary: const Icon(Icons.fingerprint),
              title: const Text('Biométrie (empreinte / Windows Hello)'),
              value: s.useBiometric,
              onChanged: (v) => store.updateSettings(s.copyWith(useBiometric: v)),
            ),
          _section(context, 'Données'),
          ListTile(
            leading: const Icon(Icons.file_download_outlined),
            title: const Text('Exporter au format iCalendar (.ics)'),
            onTap: () async {
              try {
                final dir = await getApplicationDocumentsDirectory();
                final file = File('${dir.path}/agenda_libre.ics');
                await file.writeAsString(store.exportIcs());
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Exporté : ${file.path}')));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export impossible : $e')));
                }
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Sauvegarder tout (JSON)'),
            subtitle: const Text('Événements, notes, catégories, réglages, objectifs'),
            onTap: () async {
              try {
                final dir = await getApplicationDocumentsDirectory();
                final file = File('${dir.path}/agenda_libre_backup.json');
                await file.writeAsString(store.exportBackup());
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sauvegarde : ${file.path}')));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Échec : $e')));
                }
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.restore_outlined),
            title: const Text('Restaurer une sauvegarde (JSON)'),
            onTap: () async {
              final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
              if (picked == null || picked.files.single.path == null) return;
              final ok = await store.importBackup(await File(picked.files.single.path!).readAsString());
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok ? 'Sauvegarde restaurée' : 'Fichier invalide'),
                ));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.file_upload_outlined),
            title: const Text('Importer un calendrier (.ics)'),
            subtitle: const Text('Sans doublons : les événements déjà connus sont ignorés'),
            onTap: () async {
              final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['ics']);
              if (picked == null || picked.files.single.path == null) return;
              final n = await store.importIcs(await File(picked.files.single.path!).readAsString());
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n événement(s) importé(s)')));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('À propos'),
            subtitle: const Text('Agenda Libre — logiciel libre (MIT), 100 % gratuit, sans publicité, sans compte. Données locales uniquement.'),
          ),
        ],
      ),
    );
  }

  /// Rangée de pastilles pleine largeur, scrollable horizontalement.
  Widget _swatchRow({required List<int> colors, required int current, required void Function(int) onTap}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final c in colors)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => onTap(c),
                  child: CircleAvatar(
                    radius: 15,
                    backgroundColor: Color(c),
                    child: current == c ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(label.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary, letterSpacing: 1.2)),
      );

  Future<void> _editCategory(BuildContext context, Category? existing) async {
    final name = TextEditingController(text: existing?.name ?? '');
    var color = existing?.color ?? Palette.categoryColors.first;
    final isNew = existing == null;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(isNew ? 'Nouvelle catégorie' : 'Renommer la catégorie'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nom'), autofocus: true),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final c in Palette.categoryColors)
                    GestureDetector(
                      onTap: () => setState(() => color = c),
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: Color(c),
                        child: color == c ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                      ),
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.colorize, size: 16),
                    label: const Text('Pipette / hex…'),
                    onPressed: () async {
                      final picked = await showColorPickerDialog(ctx, initial: color, title: 'Couleur de la catégorie');
                      if (picked != null) setState(() => color = picked);
                    },
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty) return;
                final c = Category(
                  id: existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
                  name: name.text.trim(),
                  color: color,
                );
                if (isNew) {
                  store.addCategory(c);
                } else {
                  store.updateCategory(c);
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
  }
}
