import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models.dart';
import 'package:intl/intl.dart';

import '../i18n.dart';
import '../log.dart';
import '../palette.dart';
import '../safe.dart';
import '../sounds.dart';
import 'color_picker.dart';
import 'widgets.dart';
import 'lock_view.dart';
import 'inbox_panel.dart' show showEditShopDialog;
import 'tasks_sheet.dart' show showTasksSheet;
import '../assistant/ai_client.dart';
import '../store.dart';
import '../sync/sync_service.dart';
import '../ics/ics.dart';
import '../sync/share_service.dart';
import '../integrations/dev_api.dart';

/// Réglages — tout est gratuit, rien n'est verrouillé (contrairement aux
/// planners propriétaires) : thèmes de page, couleur d'accent, début de
/// semaine, taille de police, rappels par défaut, export.
class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      // s est relu À CHAQUE rebuild du store : les switches bougent vraiment
      body: ListenableBuilder(listenable: store, builder: (context, _) {
        final s = store.settings;
        return ListView(
        children: [
          _section(context, 'Apparence'),
          // sélecteur de thèmes nommés avec aperçu (Aviniti noir+néon, Jour clair, etc.)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final e in [...appThemes.entries, MapEntry('perso', AppThemeDef(name: 'Personnalisé', dark: s.darkMode, page: s.pageColor, accent: s.accentColor))])
                  Builder(builder: (context) {
                    final th = e.value;
                    final selected = s.appTheme == e.key;
                    final pageCol = e.key == 'perso' ? Color(Palette.pageColorFor(s.pageColor, s.darkMode)) : Color(th.page);
                    final accCol = Color(th.accent);
                    return GestureDetector(
                      onTap: () => store.updateSettings(s.copyWith(appTheme: e.key)),
                      child: Container(
                        width: 108,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: pageCol,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: selected ? accCol : accCol.withValues(alpha: 0.25), width: selected ? 2.5 : 1),
                          boxShadow: selected ? [BoxShadow(color: accCol.withValues(alpha: 0.4), blurRadius: 8)] : null,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // aperçu : barre néon + pastille accent
                            Container(
                              height: 26,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(color: accCol.withValues(alpha: th.dark ? 0.9 : 0.6), width: 1.2),
                                color: th.dark ? accCol.withValues(alpha: 0.10) : Colors.white.withValues(alpha: 0.5),
                              ),
                              child: Center(child: Container(width: 26, height: 8, decoration: BoxDecoration(color: accCol, borderRadius: BorderRadius.circular(4)))),
                            ),
                            const SizedBox(height: 6),
                            Text(th.name.split(' — ').first, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: th.dark ? Colors.white : const Color(0xFF2B2B2B))),
                            Text(th.name.contains('—') ? th.name.split(' — ').last : '', style: TextStyle(fontSize: 9, color: th.dark ? Colors.white60 : Colors.black54), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.wb_sunny_outlined),
            title: const Text('Mode sombre (thème personnalisé)'),
            trailing: SoundSwitch(value: s.darkMode, onChanged: (v) => store.updateSettings(s.copyWith(darkMode: v, appTheme: 'perso'))),
          ),
          ListTile(
            leading: const Icon(Icons.format_color_fill_outlined),
            title: const Text('Couleur de page'),
            subtitle: const Text('Thèmes papier, ou couleur libre (hex / pipette / RVB)'),
            trailing: CircleAvatar(radius: 14, backgroundColor: Color(Palette.pageColorFor(s.pageColor, s.darkMode)), child: const Icon(Icons.chevron_right, size: 16)),
            onTap: () async {
              final c = await showColorPickerDialog(context, initial: s.pageColor, title: T('Couleur de page'));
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
              final c = await showColorPickerDialog(context, initial: s.accentColor, title: T('Couleur d’accent'));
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
            trailing: _cap(DropdownButton<String>(
                isExpanded: true,
              value: s.fontFamily.isEmpty ? '' : s.fontFamily,
              items: const [
                DropdownMenuItem(value: '', child: Text('Système')),
                DropdownMenuItem(value: 'serif', child: Text('Serif')),
                DropdownMenuItem(value: 'monospace', child: Text('Monospace')),
                DropdownMenuItem(value: 'cursive', child: Text('Cursive')),
              ],
              onChanged: (v) => store.updateSettings(s.copyWith(fontFamily: v ?? '')),
            )),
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
          // ⭐ Semaines types mises en avant : modèles de semaine réutilisables
          ListTile(
            key: const ValueKey('week_templates_tile'),
            leading: const Icon(Icons.content_copy, color: Color(0xFFFFB300)),
            title: Text(T('Semaines types — modèles de semaine réutilisables')),
            subtitle: Text(T('Enregistrez votre semaine actuelle comme modèle et appliquez-la à n’importe quelle semaine en un clic — idéal pour les chefs de projet.')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              final now = appNow();
              final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
              showTasksSheet(context, monday, (_) {}, initialTab: 5); // onglet SEMAINES TYPES
            },
          ),
          ListTile(
            leading: const Icon(Icons.grid_on),
            title: const Text('Granularité horaire (aimantation des blocs)'),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.snapMinutes,
              items: const [
                DropdownMenuItem(value: 15, child: Text('15 min')),
                DropdownMenuItem(value: 30, child: Text('30 min')),
                DropdownMenuItem(value: 60, child: Text('60 min')),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(snapMinutes: v)) : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.view_week_outlined),
            title: const Text('Jours affichés en vue semaine'),
            // trailing borné : à 360 px le libellé long ne doit pas manger toute la tuile
            trailing: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: DropdownButton<int>(
                value: s.daySpan,
                isExpanded: true,
                items: [
                  for (final span in [7, 5, 3, 2, 1])
                    DropdownMenuItem(value: span, child: Text(span == 7 ? '7 jours (semaine complète)' : spanLabel(span, s.startOfWeek))),
                ],
                onChanged: (v) => v != null ? store.updateSettings(s.copyWith(daySpan: v)) : null,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: const Text('Grille time-blocking : heure de début'),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.gridStartHour,
              items: List.generate(24, (h) => DropdownMenuItem(value: h, child: Text('$h h'))),
              onChanged: (v) => v != null && v < s.gridEndHour ? store.updateSettings(s.copyWith(gridStartHour: v)) : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title: const Text('Grille time-blocking : heure de fin'),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.gridEndHour,
              items: List.generate(24, (h) => DropdownMenuItem(value: h + 1, child: Text(h + 1 == 24 ? '0 h (minuit)' : '${h + 1} h'))),
              onChanged: (v) => v != null && v > s.gridStartHour ? store.updateSettings(s.copyWith(gridEndHour: v)) : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.first_page),
            title: const Text('Premier jour de la semaine'),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.startOfWeek,
              items: const [
                DropdownMenuItem(value: 1, child: Text('Lundi')),
                DropdownMenuItem(value: 2, child: Text('Mardi')),
                DropdownMenuItem(value: 3, child: Text('Mercredi')),
                DropdownMenuItem(value: 4, child: Text('Jeudi')),
                DropdownMenuItem(value: 5, child: Text('Vendredi')),
                DropdownMenuItem(value: 6, child: Text('Samedi')),
                DropdownMenuItem(value: 7, child: Text('Dimanche')),
              ],
              onChanged: (v) => v != null
                  // le dernier jour se règle automatiquement (veille du premier jour)
                  ? store.updateSettings(s.copyWith(startOfWeek: v, endOfWeek: autoEndOfWeek(v)))
                  : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.last_page),
            title: const Text('Dernier jour de la semaine'),
            subtitle: const Text('réglé automatiquement : veille du premier jour choisi'),
            trailing: Text(const ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'][s.endOfWeek - 1], style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          ListTile(
            leading: const Icon(Icons.public),
            title: const Text('Région française'),
            // trailing borné : les noms de régions sont longs, à 360 px il ne faut
            // pas que le dropdown mange toute la largeur de la tuile
            trailing: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: DropdownButton<String>(
                value: s.region,
                isExpanded: true,
                items: const [
                  'France métropolitaine', 'Guadeloupe', 'Martinique', 'Guyane', 'La Réunion', 'Mayotte',
                  'Saint-Pierre-et-Miquelon', 'Nouvelle-Calédonie', 'Polynésie française', 'Wallis-et-Futuna',
                ].map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                onChanged: (v) => v != null ? store.updateSettings(s.copyWith(region: v)) : null,
              ),
            ),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.tag),
            title: const Text('Numéro de semaine'),
            value: s.showWeekNumber,
            onChanged: (v) => store.updateSettings(s.copyWith(showWeekNumber: v)),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.schedule),
            title: const Text('Format 24 h (sinon AM/PM anglophone)'),
            value: s.use24h,
            onChanged: (v) => store.updateSettings(s.copyWith(use24h: v)),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.text_rotation_none),
            title: const Text('Texte adaptatif (vertical si le bloc est trop étroit)'),
            value: s.adaptiveText,
            onChanged: (v) => store.updateSettings(s.copyWith(adaptiveText: v)),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.playlist_add),
            title: const Text('Reporter les tâches non cochées au lendemain (« reporté »)'),
            subtitle: const Text('hors répétitions'),
            value: s.carryOverTasks,
            onChanged: (v) => store.updateSettings(s.copyWith(carryOverTasks: v)),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.swipe),
            title: const Text('Gestes de balayage (swipe ← → pour changer de semaine/jour)'),
            value: s.swipeGestures,
            onChanged: (v) => store.updateSettings(s.copyWith(swipeGestures: v)),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.widgets_outlined),
            title: const Text('Widget d’écran d’accueil Android (agenda du jour)'),
            subtitle: Text(T('affiche les 3 prochains blocs en un coup d’œil — données locales uniquement, aucun envoi réseau')),
            value: s.widgetEnabled,
            onChanged: (v) => store.updateSettings(s.copyWith(widgetEnabled: v)),
          ),
          _section(context, 'Fenêtre d’édition des tâches'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SegmentedButton<int>(
              key: const ValueKey('editor_mode'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, label: Text('Minimal'), icon: Icon(Icons.minimize_outlined, size: 16), tooltip: 'Peu d’options : titre, emoji, horaires complets, rappels personnalisés, sous-tâches, pièces jointes — sans pipette de couleur ni magasin'),
                ButtonSegment(value: 1, label: Text('Standard'), icon: Icon(Icons.view_agenda_outlined, size: 16), tooltip: 'Toutes les options sauf le magasin/courses (défaut)'),
                ButtonSegment(value: 2, label: Text('Complet'), icon: Icon(Icons.dashboard_customize_outlined, size: 16), tooltip: 'Fenêtre entière, magasin et produits de courses inclus'),
              ],
              selected: {s.editorMode},
              onSelectionChanged: (sel) => store.updateSettings(s.copyWith(editorMode: sel.first)),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Minimal = présets simples uniquement (titre, emoji, horaires, rappels, sous-tâches, pièces jointes). Standard = + couleur, catégorie, priorité, répétition, planning. Complet = + magasin et produits.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ),
          // Pack « expressions d'informaticien » : puces de jargon (Dev / DevOps /
          // AdminSys) ajoutées à la fenêtre d'édition quand un pack est activé.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SegmentedButton<int>(
              key: const ValueKey('info_pack'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, label: Text('Off', style: TextStyle(fontSize: 11)), icon: Icon(Icons.code_off, size: 14)),
                ButtonSegment(value: 1, label: Text('Dev', style: TextStyle(fontSize: 11)), icon: Icon(Icons.code, size: 14)),
                ButtonSegment(value: 2, label: Text('DevOps', style: TextStyle(fontSize: 11)), icon: Icon(Icons.cloud_sync, size: 14)),
                ButtonSegment(value: 3, label: Text('AdminSys', style: TextStyle(fontSize: 11)), icon: Icon(Icons.dns, size: 14)),
                ButtonSegment(value: 5, label: Text('Musiciens', style: TextStyle(fontSize: 11)), icon: Icon(Icons.theater_comedy, size: 14), tooltip: 'Concert, spectacle, expo, vernissage, cachet, répét, boeuf, cours, Guso, ticket, entrée…'),
                ButtonSegment(value: 4, label: Text('Tous', style: TextStyle(fontSize: 11)), icon: Icon(Icons.all_inclusive, size: 14)),
              ],
              selected: {s.infoPack},
              onSelectionChanged: (sel) => store.updateSettings(s.copyWith(infoPack: sel.first)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Pack info : ajoute des puces de jargon (🐛 bug, 🚀 ship, 🐳 docker, ☸️ k8s, 🖥️ poste, 🎵 concert, 💰 cachet…) dans la fenêtre d’édition des tâches, selon le métier choisi. « Tous » = Dev + DevOps + AdminSys + Musiciens & Artistes. En mode « Complet », toutes les puces du pack actif sont proposées.',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ),
          _section(context, 'Horloge & fuseau horaire'),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: const Text('Heure actuelle de l’app'),
            // horloge dans le subtitle : en trailing elle mangerait toute la tuile à 360 px
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text('synchronisée sur l’horloge réglée ci-dessous', style: TextStyle(fontSize: 12)),
                SizedBox(height: 2),
                _AppClock(),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Décalage de l’horloge'),
            subtitle: Text('actuel : ${s.clockOffsetMinutes} min — utile si l’heure du téléphone est fausse'),
          ),
          // boutons sur leur propre ligne : jamais de débordement de la tuile à 360 px
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                key: const ValueKey('clock_minus'),
                tooltip: T('−15 min'),
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => store.updateSettings(s.copyWith(clockOffsetMinutes: s.clockOffsetMinutes - 15)),
              ),
              Text('${s.clockOffsetMinutes} min', style: const TextStyle(fontWeight: FontWeight.w700)),
              IconButton(
                key: const ValueKey('clock_plus'),
                tooltip: T('+15 min'),
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => store.updateSettings(s.copyWith(clockOffsetMinutes: s.clockOffsetMinutes + 15)),
              ),
              IconButton(
                key: const ValueKey('clock_reset'),
                tooltip: T('Remettre à zéro'),
                icon: const Icon(Icons.restart_alt),
                onPressed: () => store.updateSettings(s.copyWith(clockOffsetMinutes: 0)),
              ),
            ]),
          ),
          ListTile(
            key: const ValueKey('tz_tile'),
            leading: const Icon(Icons.public),
            title: const Text('Fuseau horaire'),
            subtitle: Text(s.timeZoneName.isEmpty ? 'Fuseau local du téléphone (${localTzName()})' : s.timeZoneName),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _pickTimeZone(context, s),
          ),
          _section(context, 'Synchronisation multi-appareils'),
          const _SyncSection(),
          _section(context, 'Partage & commentaires'),
          const _ShareSection(),
          _section(context, 'Calendriers externes (Google, Outlook, Apple… via .ics)'),
          const _IcsSection(),
          _section(context, 'Outils de dev (GitHub / Linear)'),
          const _DevToolsSection(),
          _section(context, 'Marqueurs temporels (grille)'),
          ...store.settings.markers.map((m) => ListTile(
                leading: Icon(Icons.watch_later_outlined, color: Color(m.color)),
                title: Text(m.label),
                subtitle: Text('${(m.minutes ~/ 60).toString().padLeft(2, '0')}:${(m.minutes % 60).toString().padLeft(2, '0')}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  tooltip: T('Supprimer ce marqueur horaire'),
                  onPressed: () => store.updateSettings(s.copyWith(markers: store.settings.markers.where((x) => x != m).toList())),
                ),
              )),
          ListTile(
            leading: const Icon(Icons.add_alarm),
            title: const Text('Ajouter un marqueur…'),
            onTap: () => _addMarker(context, s),
          ),
          // NOTE développeur : pour ajouter une langue, il suffit d'ajouter une entrée
          // dans `strings` (lib/i18n.dart) + `supportedLocales` — aucune autre modif requise.
          _section(context, 'Langue'),
          ListTile(
            leading: Text(supportedLocales[s.locale] ?? '🇫🇷', style: const TextStyle(fontSize: 22)),
            title: Text(T('Langue de l’app')),
            subtitle: Text(s.locale == 'en' ? 'English' : 'Français'),
            trailing: _cap(DropdownButton<String>(
                isExpanded: true,
              value: s.locale,
              items: supportedLocales.entries.map((e) => DropdownMenuItem(value: e.key, child: Text('${e.value} ${e.key.toUpperCase()}'))).toList(),
              onChanged: (v) {
                if (v == null) return;
                store.updateSettings(s.copyWith(locale: v));
                gLocale = v; // T() lit cette variable globale
              },
            )),
          ),
          _section(context, 'Bruits de l’interface'),
          // interrupteur général : ne concerne QUE les bruits de gestes (playUi)
          SoundSwitchListTile(
            secondary: const Icon(Icons.music_note_outlined),
            title: const Text('Bruits activés (touches, glissements…)'),
            subtitle: const Text('Aucun son « joué » dans l’app : uniquement les bruits des interactions tactiles'),
            value: s.soundEnabled,
            onChanged: (v) => store.updateSettings(s.copyWith(soundEnabled: v)),
          ),
          // bruits d'interface UNIQUEMENT (touches, glissements, déposes) :
          // l'app ne « joue » aucun son (plus de marimba/cloche au cochage).
          SoundSwitchListTile(
            secondary: const Icon(Icons.touch_app_outlined),
            title: const Text('Bruits d’interface (touches, glissements, déposes)'),
            subtitle: const Text('Petits bruits tactiles uniquement : tap, glissé, pose d’un bloc… — aucun son joué'),
            value: s.uiSoundsEnabled,
            onChanged: (v) => store.updateSettings(s.copyWith(uiSoundsEnabled: v)),
          ),
          // choix du thème sonore d'interface (dossier assets/sfx/<theme>/)
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Thème sonore de l’interface'),
            trailing: _cap(DropdownButton<String>(
                isExpanded: true,
              value: uiSoundThemes.containsKey(s.uiSoundTheme) ? s.uiSoundTheme : 'doux',
              items: uiSoundThemes.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(uiSoundTheme: v)) : null,
            )),
          ),
          // volume des sons d'interface (les sons embarqués sont normalisés en loudness,
          // ce slider règle seulement le niveau perçu)
          ListTile(
            leading: const Icon(Icons.volume_up_outlined),
            title: const Text('Volume des sons d’interface'),
            subtitle: Slider(
              value: s.uiSoundVolume.clamp(0.0, 1.0),
              min: 0,
              max: 1,
              divisions: 20,
              label: '${(s.uiSoundVolume * 100).round()} %',
              onChanged: (v) => store.updateSettings(s.copyWith(uiSoundVolume: v)),
              onChangeEnd: (_) => SoundService.instance.playUi('click'), // aperçu immédiat
            ),
          ),
          _section(context, 'Rappels'),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Rappel par défaut'),
            subtitle: const Text('Appliqué automatiquement à chaque nouveau bloc horaire'),
            trailing: OutlinedButton.icon(
              icon: const Icon(Icons.tune, size: 16),
              label: Text(s.defaultReminderMinutes <= 0 ? 'Aucun' : formatReminder(s.defaultReminderMinutes)),
              onPressed: () async {
                final v = await showReminderPicker(context, initial: s.defaultReminderMinutes <= 0 ? null : s.defaultReminderMinutes);
                if (v == null) return; // annulé
                store.updateSettings(s.copyWith(defaultReminderMinutes: v)); // 0 = aucun
              },
            ),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('Notifications activées'),
            value: s.notificationsEnabled,
            onChanged: (v) => store.updateSettings(s.copyWith(notificationsEnabled: v)),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.vibration),
            title: const Text('Vibrations'),
            value: s.vibrate,
            onChanged: (v) => store.updateSettings(s.copyWith(vibrate: v)),
          ),
          ListTile(
            leading: const Icon(Icons.style_outlined),
            title: const Text('Style des notifications'),
            trailing: _cap(DropdownButton<String>(
                isExpanded: true,
              value: s.notifStyle,
              items: const [
                DropdownMenuItem(value: 'ligne', child: Text('Ligne du jour (texte détaillé)')),
                DropdownMenuItem(value: 'neon', child: Text('Néon (tâche en grand + temps restant)')),
                DropdownMenuItem(value: 'cadran', child: Text('Cadran (anneau de progression)')),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(notifStyle: v)) : null,
            )),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.event_repeat),
            title: const Text('Rappel « préparer la semaine »'),
            subtitle: const Text('le dernier jour de la semaine, à l’heure choisie'),
            value: s.weeklyPrepReminder,
            onChanged: (v) => store.updateSettings(s.copyWith(weeklyPrepReminder: v)),
          ),
          if (s.weeklyPrepReminder) ...[
            ListTile(
              leading: const Icon(Icons.today_outlined),
              title: const Text('Jour du rappel prépa semaine'),
              trailing: _cap(DropdownButton<int>(
                isExpanded: true,
                value: s.weeklyPrepDay,
                items: const [
                  DropdownMenuItem(value: 1, child: Text('Lundi')), DropdownMenuItem(value: 2, child: Text('Mardi')),
                  DropdownMenuItem(value: 3, child: Text('Mercredi')), DropdownMenuItem(value: 4, child: Text('Jeudi')),
                  DropdownMenuItem(value: 5, child: Text('Vendredi')), DropdownMenuItem(value: 6, child: Text('Samedi')),
                  DropdownMenuItem(value: 7, child: Text('Dimanche')),
                ],
                onChanged: (v) => v != null ? store.updateSettings(s.copyWith(weeklyPrepDay: v)) : null,
              )),
            ),
            ListTile(
              leading: const Icon(Icons.access_time),
              title: const Text('Heure du rappel prépa semaine'),
              trailing: _cap(DropdownButton<int>(
                isExpanded: true,
                value: s.weeklyPrepHour,
                items: List.generate(24, (h) => DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')} h 00'))),
                onChanged: (v) => v != null ? store.updateSettings(s.copyWith(weeklyPrepHour: v)) : null,
              )),
            ),
          ],
          SoundSwitchListTile(
            secondary: const Icon(Icons.wb_twilight),
            title: const Text('Notification chaque matin (tâches du jour)'),
            value: s.morningReminder,
            onChanged: (v) => store.updateSettings(s.copyWith(morningReminder: v)),
          ),
          if (s.morningReminder)
            ListTile(
              leading: const Icon(Icons.access_time),
              title: const Text('Heure de la notification du matin'),
              trailing: _cap(DropdownButton<int>(
                isExpanded: true,
                value: s.morningHour,
                items: List.generate(24, (h) => DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')} h 00'))),
                onChanged: (v) => v != null ? store.updateSettings(s.copyWith(morningHour: v)) : null,
              )),
            ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.push_pin_outlined),
            title: const Text('Notification « en cours » persistante'),
            subtitle: const Text('tâche en cours + temps restant + suivante, toute la journée, sans son ni vibration'),
            value: s.ongoingNotification,
            onChanged: (v) => store.updateSettings(s.copyWith(ongoingNotification: v)),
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
                    tooltip: T('Modifier cette catégorie'),
                    onPressed: () => _editCategory(context, c),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20, color: Colors.redAccent),
                    tooltip: T('Supprimer cette catégorie'),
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
          _section(context, 'Listes de courses (boîte de réception)'),
          // magasins avec pastilles de couleur (prédéfinies ou perso), façon Noublipo
          ...store.shops.map(
            (sh) => ListTile(
              leading: CircleAvatar(backgroundColor: Color(sh.color), radius: 12),
              title: Text(sh.name),
              // sous-titre : accès direct au catalogue du magasin (produits conseillés + produits perso ⭐)
              subtitle: Text('${sh.customProducts.length} produit(s) perso — catalogue & ajouts perso…'),
              isThreeLine: true,
              onTap: () => showProductCatalogDialog(context, store, sh.id),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  icon: const Icon(Icons.shopping_basket_outlined, size: 20),
                  tooltip: T('Catalogue de produits de ce magasin (ajout de produits perso ⭐)'),
                  onPressed: () => showProductCatalogDialog(context, store, sh.id),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20, color: Colors.redAccent),
                  tooltip: T('Supprimer ce magasin'),
                  onPressed: () => store.removeShop(sh.id),
                ),
              ]),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.add_business_outlined),
            title: const Text('Ajouter un magasin…'),
            onTap: () => showEditShopDialog(context),
          ),
          // catalogue produits accessible SANS magasin (alimentaire + soins/santé/propreté)
          ListTile(
            leading: const Icon(Icons.shopping_basket_outlined),
            title: const Text('Catalogue produits (sans magasin)…'),
            subtitle: const Text('aliments, soins, santé, propreté — pré-sélections directes'),
            onTap: () => showProductCatalogDialog(context, store, null),
          ),
          // préférences culinaires : tags affichés dans l'inbox
          ...store.settings.culinaryPrefs.map(
            (p) => ListTile(
              leading: const Icon(Icons.restaurant_outlined, color: Color(0xFF22C55E)),
              title: Text(p),
              trailing: IconButton(
                icon: const Icon(Icons.close, size: 18, color: Colors.redAccent),
                tooltip: T('Retirer cette préférence culinaire'),
                onPressed: () => store.updateSettings(s.copyWith(
                      culinaryPrefs: store.settings.culinaryPrefs.where((x) => x != p).toList(),
                    )),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.add_circle_outline),
            title: const Text('Ajouter une préférence culinaire…'),
            onTap: () => _editCulinaryPref(context, s),
          ),
          _section(context, 'Assistant IA (optionnel)'),
          SoundSwitchListTile(
            secondary: const Icon(Icons.auto_awesome_outlined),
            title: const Text('Assistant IA pour les saisies floues'),
            subtitle: const Text('hors ligne par défaut ; l’IA (tier gratuit) n’est appelée que si la saisie locale échoue'),
            value: s.aiEnabled,
            onChanged: (v) => store.updateSettings(s.copyWith(aiEnabled: v)),
          ),
          ListTile(
            leading: const Icon(Icons.data_usage_outlined),
            title: const Text('Quota IA restant aujourd’hui'),
            subtitle: Text(aiAvailableNow()
                ? '${aiCallsLeftToday()} appel(s) restant(s) sur 25 — 100 % gratuit, l’appli fonctionne sans l’IA de toute façon'
                : aiUnavailableMessage()),
          ),
          // fournisseur IA au choix
          ListTile(
            leading: const Icon(Icons.swap_horiz),
            title: const Text('Fournisseur IA'),
            trailing: _cap(DropdownButton<String>(
                isExpanded: true,
              value: s.aiProvider == 'mistral' ? 'mistral' : 'gemini',
              items: const [
                DropdownMenuItem(value: 'gemini', child: Text('Gemini (Google, gratuit)')),
                DropdownMenuItem(value: 'mistral', child: Text('Mistral (Paris, UE, gratuit)')),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(aiProvider: v)) : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.model_training_outlined),
            title: const Text('Modèle IA'),
            subtitle: Text(s.aiModel.isEmpty ? 'par défaut : ${s.aiProvider == 'mistral' ? 'mistral-small-latest' : 'gemini-3.1-flash-lite'} (gratuit)' : s.aiModel),
            onTap: () async {
              final ctrl = TextEditingController(text: s.aiModel);
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Modèle IA'),
                  content: TextField(
                    controller: ctrl,
                    decoration: InputDecoration(
                      labelText: T('Nom du modèle'),
                      hintText: s.aiProvider == 'mistral' ? 'mistral-small-latest' : 'gemini-3.1-flash-lite',
                    ),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
                  ],
                ),
              );
              if (ok == true) store.updateSettings(s.copyWith(aiModel: ctrl.text.trim()));
            },
          ),
          ListTile(
            leading: const Icon(Icons.link_outlined, color: Color(0xFF6366F1)),
            title: const Text('Créer ma clé API gratuite (Gemini)'),
            subtitle: const Text('aistudio.google.com → « Get API key » (offre gratuite incluse)'),
            onTap: () async {
              const url = 'https://aistudio.google.com/apikey';
              try {
                if (Platform.isWindows) {
                  await Process.run('cmd', ['/c', 'start', '', url]);
                } else if (Platform.isMacOS) {
                  await Process.run('open', [url]);
                } else if (Platform.isAndroid) {
                  await Process.run('am', ['start', '-a', 'android.intent.action.VIEW', '-d', url]);
                } else if (Platform.isLinux) {
                  await Process.run('xdg-open', [url]);
                }
              } catch (_) {
                // si l'ouverture auto échoue, l'URL reste affichée à copier
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Si le navigateur ne s’ouvre pas, copiez : aistudio.google.com/apikey')),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.link_outlined, color: Color(0xFFFA6A2A)),
            title: const Text('Créer ma clé API gratuite (Mistral, Paris)'),
            subtitle: const Text('console.mistral.ai → « API keys » → « Create API key »'),
            onTap: () async {
              const url = 'https://console.mistral.ai/api-keys/';
              try {
                if (Platform.isWindows) {
                  await Process.run('cmd', ['/c', 'start', '', url]);
                } else if (Platform.isMacOS) {
                  await Process.run('open', [url]);
                } else if (Platform.isAndroid) {
                  await Process.run('am', ['start', '-a', 'android.intent.action.VIEW', '-d', url]);
                } else if (Platform.isLinux) {
                  await Process.run('xdg-open', [url]);
                }
              } catch (_) {}
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Si le navigateur ne s’ouvre pas, copiez : console.mistral.ai/api-keys/')),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.vpn_key_outlined),
            title: const Text('Clé API Mistral'),
            subtitle: Text(s.aiApiKey.isEmpty ? 'non renseignée — 100 % local' : '••••••••${s.aiApiKey.length > 4 ? s.aiApiKey.substring(s.aiApiKey.length - 4) : ''}'),
            onTap: () async {
              final ctrl = TextEditingController(text: s.aiApiKey);
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Clé API Mistral'),
                  content: TextField(
                    controller: ctrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Clé (stockée localement sur l’appareil uniquement)'),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
                  ],
                ),
              );
              if (ok == true) store.updateSettings(s.copyWith(aiApiKey: ctrl.text.trim()));
            },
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
            SoundSwitchListTile(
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
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Données exportées ✓')));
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
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sauvegarde créée ✓')));
                }
              } catch (e) {
                debugPrint('sauvegarde/export : $e'); // détail en console, message générique pour l'utilisateur
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Échec de l’opération')));
                }
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.restore_outlined),
            title: const Text('Restaurer une sauvegarde (JSON)'),
            onTap: () => Safe.runAsync('restaurer JSON', () async {
              final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
              final path = picked?.files.firstOrNull?.path;
              if (path == null) return; // sélecteur annulé
              final ok = await store.importBackup(await File(path).readAsString());
              log.info('restauration JSON : ${ok ? 'OK' : 'fichier invalide'} ($path)');
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok ? 'Sauvegarde restaurée' : 'Fichier invalide — rien n’a été modifié'),
                ));
              }
            }, context: context),
          ),
          ListTile(
            leading: const Icon(Icons.file_upload_outlined),
            title: const Text('Importer un calendrier (.ics)'),
            subtitle: const Text('Sans doublons : les événements déjà connus sont ignorés'),
            onTap: () => Safe.runAsync('importer ICS', () async {
              final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['ics']);
              final path = picked?.files.firstOrNull?.path;
              if (path == null) return; // sélecteur annulé
              final n = await store.importIcs(await File(path).readAsString());
              log.info('import ICS : $n événement(s) depuis $path');
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n événement(s) importé(s)')));
              }
            }, context: context),
          ),
          _section(context, 'Confidentialité & données (RGPD)'),
          const ListTile(
            leading: Icon(Icons.privacy_tip_outlined),
            title: Text('Données 100 % locales'),
            subtitle: Text(
              'Agenda, notes, listes de courses et réglages sont stockés uniquement sur cet appareil. '
              'Aucun compte, aucune publicité, aucun pistage, aucune analytique, aucune donnée vendue ou partagée. '
              'L’assistant IA est désactivé par défaut : seules les phrases que vous dictez sont envoyées au '
              'fournisseur choisi (Google Gemini ou Mistral) avec votre propre clé API. Connexions chiffrées '
              'uniquement (HTTPS), aucun texte en clair sur le réseau.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.gavel_outlined),
            title: const Text('Vos droits (RGPD)'),
            subtitle: const Text('Accès, rectification, effacement, portabilité, opposition — exerçables à tout moment, droit de réclamation auprès de la CNIL'),
            onTap: () => _showLegalDialog(
              context,
              'Vos droits — RGPD',
              const Text(
                'Responsable du traitement : DesertYGL, développeur indépendant de Kdenza.\n\n'
                'Données traitées : uniquement celles que vous saisissez, stockées localement sur votre appareil. '
                'Aucune collecte côté serveur, aucun profilage, aucune publicité ciblée. '
                'Si vous activez l’assistant IA, seules les phrases que vous dictez sont envoyées au fournisseur que '
                'vous avez choisi (Google Gemini ou Mistral), avec votre propre clé API, via HTTPS.\n\n'
                'Vos droits, exerçables à tout moment :\n'
                '• droit d’accès et de rectification : dans l’app, ou en exportant vos données ;\n'
                '• droit à l’effacement : bouton « Tout effacer » ci-dessus ;\n'
                '• droit à la portabilité : export JSON / ICS / PDF dans la section Données ;\n'
                '• droit d’opposition et de limitation : désactivez l’assistant IA et les rappels à tout moment.\n\n'
                'Vous pouvez adresser une réclamation à la CNIL (www.cnil.fr) si vous estimez vos droits non respectés.',
              ),
            ),
          ),
          if (s.aiApiKey.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.key_off_outlined),
              title: const Text('Supprimer la clé API enregistrée'),
              subtitle: const Text('La clé disparaît de l’appareil ; l’assistant IA repasse en mode 100 % local'),
              onTap: () => store.updateSettings(s.copyWith(aiApiKey: '')),
            ),
          ListTile(
            leading: const Icon(Icons.delete_forever_outlined),
            title: const Text('Tout effacer (droit à l’effacement)'),
            subtitle: const Text('Supprime définitivement toutes les données de l’app sur cet appareil — pensez à exporter une sauvegarde avant'),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Tout effacer ?'),
                  content: const Text('Toutes les données de Kdenza sur cet appareil seront supprimées définitivement.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Tout effacer')),
                  ],
                ),
              );
              if (ok == true) {
                await store.resetAll();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Données effacées ✓')));
                }
              }
            },
          ),
          _section(context, 'Mentions légales, licence & conformité'),
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: const Text('Licence MIT — texte intégral'),
            subtitle: const Text('Kdenza est un logiciel libre : vous pouvez l’utiliser, le copier, le modifier et le redistribuer librement'),
            onTap: () => _showLegalDialog(
              context,
              'Licence MIT',
              // ouverture instantanée ; le texte intégral est chargé en tâche de fond
              FutureBuilder<String>(
                future: _licenseText(),
                builder: (ctx, snap) => SingleChildScrollView(
                  child: SelectableText(
                    snap.hasData ? snap.data! : 'Chargement de la licence…',
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                  ),
                ),
              ),
              wide: true,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_outlined),
            title: const Text('Mentions légales'),
            subtitle: const Text('Éditeur, hébergement, propriété intellectuelle, garantie et responsabilité'),
            onTap: () => _showLegalDialog(
              context,
              'Mentions légales',
              const Text(
                'Éditeur : DesertYGL — application « Kdenza » créée par DesertYGL, distribuée gratuitement.\n'
                'Directeur de la publication : DesertYGL.\n\n'
                'Hébergement : aucun. Kdenza fonctionne intégralement en local sur votre appareil ; '
                'aucune donnée n’est transmise à un serveur de l’éditeur (il n’y en a pas).\n\n'
                'Propriété intellectuelle : le code source est distribué sous licence MIT (voir la licence ci-dessus). '
                'Le nom « Kdenza », le logo et les visuels de l’app sont © 2026 DesertYGL. '
                'Les sons de l’interface proviennent de la licence Sonniss #GameAudioGDC (voir assets/sfx/NOTICE.txt).\n\n'
                'Garantie et responsabilité : le logiciel est fourni « tel quel », sans aucune garantie, '
                'conformément à la licence MIT. Dans la limite autorisée par la loi applicable, la responsabilité '
                'de l’éditeur ne saurait être engagée pour tout dommage direct ou indirect résultant de '
                'l’utilisation du logiciel. Pensez à exporter régulièrement une sauvegarde de vos données.\n\n'
                'Contact / signalement : via le dépôt du projet (bugs, questions légales, droits d’auteur).',
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.accessibility_new_outlined),
            title: const Text('Accessibilité (RGAA 4.1)'),
            subtitle: const Text('Déclaration d’accessibilité : contrastes, lecteurs d’écran, cibles tactiles, zoom, gestes désactivables'),
            onTap: () => _showLegalDialog(
              context,
              'Déclaration d’accessibilité — RGAA 4.1',
              const Text(
                'Kdenza s’engage à rendre son application accessible, conformément au RGAA 4.1 (niveau AA visé).\n\n'
                'Moyens mis en œuvre :\n'
                '• contrastes de couleurs élevés (thèmes sombre et clair) ;\n'
                '• textes redimensionnables (taille de police + zoom dédié en vue Jour) ;\n'
                '• cibles tactiles d’au moins 40 px et boutons de taille uniforme ;\n'
                '• compatibilité lecteur d’écran (labels sémantiques, tooltips sur les icônes) ;\n'
                '• aucun contenu clignotant ; animations désactivables ;\n'
                '• gestes (swipe) désactivables dans les réglages ; navigation clavier possible sur PC.\n\n'
                'État de conformité : partiellement conforme, travaux en cours. '
                'Si vous rencontrez un obstacle d’accessibilité, merci de le signaler via le dépôt du projet : '
                'il sera traité en priorité.',
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('À propos'),
            subtitle: const Text('Kdenza — visual time planner libre (MIT), créé par DesertYGL. 100 % gratuit, sans publicité, sans compte. Données locales uniquement.'),
            onTap: () => showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: const Color(0xFF0F1420), // fond sombre du logo
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset('assets/branding/kdanz_logo_full.png', fit: BoxFit.cover),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Kdenza — visual time planner\nCréée par DesertYGL · Version 1.0.0\nLibre (licence MIT) · 100 % gratuit, sans publicité, sans compte.\nToutes les données restent locales.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
                ],
              ),
            ),
          ),
        ],
      );
      }),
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

  /// Ajoute un marqueur temporel (libellé + heure + couleur) sur la grille.
  Future<void> _addMarker(BuildContext context, PlannerSettings s) async {
    final label = TextEditingController(text: 'Midi');
    var minutes = 12 * 60;
    var color = s.accentColor;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSt) {
        return AlertDialog(
          title: const Text('Nouveau marqueur temporel'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: label, decoration: const InputDecoration(labelText: 'Libellé (ex. Midi, Déjeuner…)')),
              const SizedBox(height: 8),
              DropdownButton<int>(
                value: minutes,
                isExpanded: true,
                items: List.generate(48, (i) => i * 30).map((m) => DropdownMenuItem(
                      value: m,
                      child: Text('${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}'),
                    )).toList(),
                onChanged: (v) => setSt(() => minutes = v ?? minutes),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [0xFFA855F7, 0xFF1E88E5, 0xFF43A047, 0xFFFDD835, 0xFFFB8C00, 0xFFE53935, 0xFF00ACC1, 0xFF90A4AE]
                    .map((c) => GestureDetector(
                          onTap: () => setSt(() => color = c),
                          child: CircleAvatar(radius: 12, backgroundColor: Color(c), child: c == color ? const Icon(Icons.check, size: 14, color: Colors.white) : null),
                        ))
                    .toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
            FilledButton(
              onPressed: () {
                store.updateSettings(s.copyWith(markers: [...s.markers, TimeMarker(label: label.text.trim().isEmpty ? 'Marqueur' : label.text.trim(), minutes: minutes, color: color)]));
                Navigator.of(ctx).pop();
              },
              child: const Text('Ajouter'),
            ),
          ],
        );
      }),
    );
  }

  /// Borne un widget placé en `trailing` d'une ListTile : à 360 px de large,
  /// un dropdown long ne doit pas manger toute la tuile (assertion Flutter).
  Widget _cap(Widget child) => ConstrainedBox(constraints: const BoxConstraints(maxWidth: 170), child: child);

  Widget _section(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(label.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary, letterSpacing: 1.2)),
      );

  /// Texte intégral de la licence MIT embarquée (asset), avec repli si l’asset
  /// est illisible : le texte intégral reste dans le fichier LICENSE du projet.
  static Future<String> _licenseText() async {
    try {
      return await rootBundle.loadString('assets/legal/LICENSE.txt');
    } catch (e) {
      return 'MIT License — Copyright (c) 2026 DesertYGL\n\nTexte intégral : fichier LICENSE à la racine du projet.';
    }
  }

  /// Boîte de dialogue des textes légaux (licence, mentions, RGAA, RGPD) :
  /// contenu scrollable, largeur élargie pour lire la licence confortablement.
  void _showLegalDialog(BuildContext context, String title, Widget content, {bool wide = false}) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: wide ? 560 : 380,
          child: content,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
        ],
      ),
    );
  }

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
                      final picked = await showColorPickerDialog(ctx, initial: color, title: T('Couleur de la catégorie'));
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
                  id: existing?.id ?? appNow().millisecondsSinceEpoch.toString(),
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


/// Ajoute une préférence culinaire (tag affiché dans la boîte de réception « courses »).
Future<void> _editCulinaryPref(BuildContext context, PlannerSettings s) async {
  final ctrl = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Préférence culinaire'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'ex. végan, sans lactose, bio…'),
        onSubmitted: (_) {},
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
        FilledButton(
          onPressed: () {
            final v = ctrl.text.trim();
            if (v.isNotEmpty && !store.settings.culinaryPrefs.contains(v)) {
              store.updateSettings(store.settings.copyWith(culinaryPrefs: [...store.settings.culinaryPrefs, v]));
            }
            Navigator.of(ctx).pop();
          },
          child: const Text('Ajouter'),
        ),
      ],
    ),
  );
}

/// ============================================================================
/// Horloge de l'app vivante (section « Horloge & fuseau horaire ») :
/// affiche [appNow] (heure téléphone + décalage + fuseau choisi), rafraîchie
/// chaque seconde. Un Timer est toujours annulé dans dispose().
/// ============================================================================
class _AppClock extends StatefulWidget {
  const _AppClock();

  @override
  State<_AppClock> createState() => _AppClockState();
}

class _AppClockState extends State<_AppClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      DateFormat('HH:mm:ss · EEE d MMM yyyy', 'fr').format(appNow()),
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
    );
  }
}

/// Sélecteur de fuseau horaire avec recherche (base IANA complète + « local »).
/// Robuste : en cas de base non initialisée, on l'initialise ; en cas d'échec,
/// on garde le réglage actuel (aucun crash, aucun changement involontaire).
Future<void> _pickTimeZone(BuildContext context, PlannerSettings s) async {
  try {
    tz_data.initializeTimeZones();
  } catch (e) {
    log.warn('tz database déjà initialisée (ignoré)', e);
  }
  final zones = <String>['', ...tz.timeZoneDatabase.locations.keys]..sort();
  final picked = await showDialog<String>(
    context: context,
    builder: (ctx) {
      var query = '';
      return StatefulBuilder(
        builder: (ctx, setSt) {
          final filtered = zones.where((z) => z.isEmpty || z.toLowerCase().contains(query.toLowerCase())).toList();
          return AlertDialog(
            title: const Text('🌍 Fuseau horaire'),
            content: SizedBox(
              width: 340,
              height: 420,
              child: Column(children: [
                TextField(
                  decoration: const InputDecoration(labelText: 'Rechercher un fuseau…', prefixIcon: Icon(Icons.search), isDense: true),
                  onChanged: (v) => setSt(() => query = v),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final z = filtered[i];
                      final label = z.isEmpty ? 'Fuseau local du téléphone (${localTzName()})' : z;
                      return ListTile(
                        dense: true,
                        title: Text(label),
                        trailing: (z == s.timeZoneName || (z.isEmpty && s.timeZoneName.isEmpty)) ? const Icon(Icons.check, size: 18) : null,
                        onTap: () => Navigator.pop(ctx, z),
                      );
                    },
                  ),
                ),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler'))],
          );
        },
      );
    },
  );
  if (picked != null && context.mounted) {
    store.updateSettings(store.settings.copyWith(timeZoneName: picked));
  }
}

/// ============================================================================
/// Section « Synchronisation multi-appareils » (Supabase, UE, gratuit).
/// Optionnelle et désactivée par défaut : sans compte, AUCUNE donnée ne sort
/// du téléphone. Mot de passe jamais logué ni persisté (token en mémoire).
/// ============================================================================
class _SyncSection extends StatefulWidget {
  const _SyncSection();

  @override
  State<_SyncSection> createState() => _SyncSectionState();
}

class _SyncSectionState extends State<_SyncSection> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  String _status = '';

  @override
  void initState() {
    super.initState();
    _email.text = SyncService.instance.email ?? '';
    _status = SyncService.instance.status;
  }

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _run(String what, Future<void> Function() fn) async {
    setState(() => _status = '…');
    await Safe.runAsync(what, () async {
      await fn();
      setState(() => _status = SyncService.instance.status);
    }, quiet: true);
    if (mounted) setState(() => _status = SyncService.instance.status);
  }

  @override
  Widget build(BuildContext context) {
    final svc = SyncService.instance;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!svc.configured)
            const Text(
              'Non configurée côté développeur (clés Supabase dans lib/sync/sync_key_local.dart). Sans compte, tout reste 100 % local.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          if (svc.configured) ...[
            TextField(
              key: const ValueKey('sync_email'),
              controller: _email,
              decoration: const InputDecoration(labelText: 'E-mail du compte', isDense: true),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey('sync_pass'),
              controller: _pass,
              decoration: const InputDecoration(labelText: 'Mot de passe', isDense: true),
              obscureText: true,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('sync_signup'),
                  icon: const Icon(Icons.person_add_outlined, size: 16),
                  label: const Text('Créer un compte'),
                  onPressed: () => _run('sync.signUp', () => svc.signUp(_email.text.trim(), _pass.text)),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('sync_signin'),
                  icon: const Icon(Icons.login, size: 16),
                  label: const Text('Se connecter'),
                  onPressed: () => _run('sync.signIn', () => svc.signIn(_email.text.trim(), _pass.text)),
                ),
                FilledButton.icon(
                  key: const ValueKey('sync_now'),
                  icon: const Icon(Icons.sync, size: 16),
                  label: const Text('Synchroniser maintenant'),
                  onPressed: () => _run('sync.now', () => svc.syncNow(
                        exportState: () => store.exportBackup(),
                        importState: (raw) => store.importBackup(raw),
                      )),
                ),
                if (svc.enabled)
                  OutlinedButton.icon(
                    key: const ValueKey('sync_signout'),
                    icon: const Icon(Icons.logout, size: 16),
                    label: const Text('Se déconnecter'),
                    onPressed: () {
                      svc.signOut();
                      setState(() => _status = svc.status);
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Text(
            svc.enabled
                ? 'Activée pour ${svc.email ?? ''} — dernier échange : ${svc.lastSyncAt != null ? DateFormat('d MMM yyyy HH:mm', 'fr').format(svc.lastSyncAt!) : 'jamais'}. $_status'
                : 'Désactivée — l’app reste 100 % locale. $_status',
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}


/// ============================================================================
/// Section « Partage & commentaires » : codes d'invitation pour partager SON
/// planning (lecture seule) et rejoindre celui d'un autre, plus commentaires.
/// Inactive (et tout reste local) si la synchro n'est pas connectée.
/// ============================================================================
class _ShareSection extends StatefulWidget {
  const _ShareSection();

  @override
  State<_ShareSection> createState() => _ShareSectionState();
}

class _ShareSectionState extends State<_ShareSection> {
  final _code = TextEditingController();
  final _label = TextEditingController();
  List<Map<String, dynamic>> _myCodes = [];
  List<Map<String, String>> _joined = [];
  String _status = '';

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _code.dispose();
    _label.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!ShareService.instance.ready) return;
    try {
      _myCodes = await ShareService.instance.myCodes();
      _joined = await ShareService.instance.sharedOwners();
    } catch (e) {
      log.warn('share.refresh', e);
    } finally {
      if (mounted) setState(() {});
    }
  }

  Future<void> _pull() async {
    await Safe.runAsync('share.pull', () async {
      await ShareService.instance.pullShared(
        onEvents: (ownerId, events) => store.setSharedEvents(ownerId, events),
      );
    }, quiet: true);
    if (mounted) {
      setState(() => _status = ShareService.instance.status);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ShareService.instance.status)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc = ShareService.instance;
    if (!svc.ready) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Text(
          'Connectez d’abord la synchronisation multi-appareils ci-dessus pour activer le partage. Sans compte, tout reste 100 % local.',
          style: TextStyle(fontSize: 11, color: Colors.grey),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(T('Envoyez votre code à votre équipe : vos invités voient votre dispo en lecture seule et commentent — parfait pour caler des réunions.'), style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _label,
                decoration: const InputDecoration(labelText: 'Libellé (ex. « Famille »)', isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              key: const ValueKey('share_create'),
              icon: const Icon(Icons.add_link, size: 16),
              label: const Text('Créer un code'),
              onPressed: () async {
                final code = await ShareService.instance.createShareCode(_label.text.trim());
                if (code != null && mounted) {
                  await showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Code d’invitation créé ✓'),
                      content: SelectableText(code, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2)),
                      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
                    ),
                  );
                  _refresh();
                }
              },
            ),
          ]),
          for (final c in _myCodes)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.vpn_key_outlined, size: 20),
              title: Text(c['code']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
              subtitle: Text(c['label']?.toString() ?? ''),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                tooltip: T('Révoquer ce code'),
                onPressed: () async {
                  await Safe.runAsync('share.revoke', () => ShareService.instance.revokeCode(c['code'].toString()), quiet: true);
                  _refresh();
                },
              ),
            ),
          const Divider(height: 18),
          const Text('Rejoindre le planning d’un autre avec son code :', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: TextField(
                key: const ValueKey('share_join_field'),
                controller: _code,
                decoration: const InputDecoration(labelText: 'Code à 8 caractères', isDense: true),
                textCapitalization: TextCapitalization.characters,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const ValueKey('share_join'),
              icon: const Icon(Icons.login, size: 16),
              label: const Text('Rejoindre'),
              onPressed: () async {
                final owner = await ShareService.instance.joinWithCode(_code.text);
                if (mounted) {
                  setState(() => _status = ShareService.instance.status);
                  if (owner != null) _pull();
                }
              },
            ),
          ]),
          for (final o in _joined)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.people_outline, size: 20),
              title: const Text('Planning rejoint'),
              subtitle: Text(o['id'] ?? ''),
              trailing: IconButton(
                icon: const Icon(Icons.logout, size: 20),
                tooltip: T('Quitter ce planning partagé'),
                onPressed: () async {
                  await Safe.runAsync('share.leave', () => ShareService.instance.leaveShare(o['id']!), quiet: true);
                  store.sharedByOwner.remove(o['id']);
                  store.notifyListeners();
                  _refresh();
                },
              ),
            ),
          const SizedBox(height: 6),
          Row(children: [
            OutlinedButton.icon(
              key: const ValueKey('share_pull'),
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Rafraîchir les plannings partagés'),
              onPressed: _pull,
            ),
          ]),
          if (_status.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(_status, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ],
      ),
    );
  }
}

/// ============================================================================
/// Section « Calendriers externes (.ics) » : pont universel avec Google
/// Calendar, Outlook, Apple Calendrier, Thunderbird… (import/export de fichiers
/// .ics, aucune API payante). Export : FilePicker.saveFile (l'utilisateur
/// choisit où enregistrer). Import : on lit le .ics, on dédoublonne par UID.
/// ============================================================================
class _IcsSection extends StatelessWidget {
  const _IcsSection();

  Future<void> _export(BuildContext context, DateTime start, DateTime end, String label) async {
    await Safe.runAsync('ics.export', () async {
      final events = store.eventsBetween(start, end);
      final ics = buildIcs(events, rangeStart: start, rangeEnd: end, calName: 'Kdenza — $label');
      final name = 'kdenza-$label-${DateFormat('yyyy-MM-dd').format(appNow())}.ics';
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Enregistrer le calendrier (.ics) — importable dans Google/Outlook/Apple',
        fileName: name,
        type: FileType.custom,
        allowedExtensions: ['ics'],
        bytes: utf8.encode(ics),
      );
      if (path != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Exporté : $path (${events.length} événement(s)) ✓')));
      }
    });
  }

  Future<void> _import(BuildContext context) async {
    await Safe.runAsync('ics.import', () async {
      final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['ics']);
      if (r == null || r.files.isEmpty) return;
      final f = r.files.first;
      final raw = f.path != null ? await File(f.path!).readAsString() : utf8.decode(f.bytes ?? []);
      final parsed = parseIcs(raw);
      final added = await store.importIcsEvents(parsed);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(added > 0 ? '$added événement(s) importé(s) ✓ (${parsed.length - added} déjà connus ignorés)' : 'Aucun nouvel événement dans ce fichier'),
        ));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = appNow();
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    final monthStart = DateTime(now.year, now.month, 1);
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            T('Boucle complète : exportez votre semaine en .ics pour l’envoyer aux invités (Google Calendar, Outlook, Apple…), et importez ici leurs réponses .ics — ou « Ouvrir avec Kdenza » directement depuis Gmail/Outlook.'),
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('ics_export_week'),
                icon: const Icon(Icons.upload_file, size: 16),
                label: const Text('Exporter la semaine (.ics)'),
                onPressed: () => _export(context, weekStart, weekStart.add(const Duration(days: 6)), 'semaine'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('ics_export_month'),
                icon: const Icon(Icons.upload_file, size: 16),
                label: const Text('Exporter le mois (.ics)'),
                onPressed: () => _export(context, monthStart, monthEnd, 'mois'),
              ),
              FilledButton.icon(
                key: const ValueKey('ics_import'),
                icon: const Icon(Icons.file_download, size: 16),
                label: const Text('Importer un .ics…'),
                onPressed: () => _import(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// ============================================================================
/// Section « Outils de dev (GitHub / Linear) » : token perso (PAT) saisi par
/// l'utilisateur (stocké localement dans les préférences, jamais logué) puis
/// import des tickets/issue ASSIGNÉS avec le vrai titre via l'API.
/// Les tickets importés deviennent des tâches dédoublonnées (id gh-…/lin-…).
/// ============================================================================
class _DevToolsSection extends StatefulWidget {
  const _DevToolsSection();

  @override
  State<_DevToolsSection> createState() => _DevToolsSectionState();
}

class _DevToolsSectionState extends State<_DevToolsSection> {
  static const _kGh = 'kdanza_github_pat';
  static const _kLin = 'kdanza_linear_key';
  final _gh = TextEditingController();
  final _lin = TextEditingController();
  String _status = '';

  @override
  void initState() {
    super.initState();
    () async {
      try {
        final p = await SharedPreferences.getInstance();
        _gh.text = p.getString(_kGh) ?? effectiveGithubPat(null);
        _lin.text = p.getString(_kLin) ?? effectiveLinearKey(null);
      } catch (_) {}
      if (mounted) setState(() {});
    }();
  }

  @override
  void dispose() {
    _gh.dispose();
    _lin.dispose();
    super.dispose();
  }

  Future<void> _saveTokens() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kGh, _gh.text.trim());
      await p.setString(_kLin, _lin.text.trim());
      setState(() => _status = 'Tokens enregistrés localement ✓');
    } catch (e) {
      log.warn('dev.saveTokens', e);
      setState(() => _status = 'Erreur d’enregistrement');
    }
  }

  Future<void> _importTickets() async {
    await Safe.runAsync('dev.import', () async {
      final gh = await fetchGithubAssigned(effectiveGithubPat(_gh.text));
      final lin = await fetchLinearAssigned(effectiveLinearKey(_lin.text));
      final tickets = [...gh, ...lin];
      if (!mounted) return;
      if (tickets.isEmpty) {
        setState(() => _status = 'Aucun ticket assigné ouvert trouvé (ou tokens invalides)');
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aucun ticket assigné ouvert trouvé')));
        return;
      }
      final selected = tickets.toSet();
      final ok = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setModal) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${tickets.length} ticket(s) assigné(s) — choisir à importer :', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: tickets.length,
                  itemBuilder: (ctx, i) {
                    final t = tickets[i];
                    return CheckboxListTile(
                      dense: true,
                      value: selected.contains(t),
                      onChanged: (v) => setModal(() {
                        if (v == true) {
                          selected.add(t);
                        } else {
                          selected.remove(t);
                        }
                      }),
                      title: Text('${t.emoji} ${t.title}', style: const TextStyle(fontSize: 13)),
                      subtitle: Text('${t.service == 'github' ? 'GitHub' : 'Linear'} · ${t.state}'),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                const Spacer(),
                FilledButton.icon(
                  icon: const Icon(Icons.file_download, size: 16),
                  label: Text('Importer ${selected.length} ticket(s)'),
                  onPressed: () => Navigator.pop(ctx, true),
                ),
              ]),
            ]),
          );
        }),
      );
      if (ok == true && selected.isNotEmpty) {
        final today = DateTime(appNow().year, appNow().month, appNow().day);
        final added = await store.importIcsEvents([for (final t in selected) t.toTask(today)]);
        setState(() => _status = '$added tâche(s) ajoutée(s) (${selected.length - added} déjà présentes)');
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$added ticket(s) importé(s) dans les tâches ✓')));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text(
          'Importez vos tickets assignés (GitHub Issues/PR, Linear) directement en tâches, avec le vrai titre. Token stocké uniquement sur cet appareil.',
          style: TextStyle(fontSize: 11, color: Colors.grey),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_github_pat'),
          controller: _gh,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Token GitHub (PAT, scopes repo)', isDense: true),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_linear_key'),
          controller: _lin,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Clé API Linear (lin_api_…)', isDense: true),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            key: const ValueKey('dev_save'),
            icon: const Icon(Icons.save, size: 16),
            label: const Text('Enregistrer les tokens'),
            onPressed: _saveTokens,
          ),
          FilledButton.icon(
            key: const ValueKey('dev_import'),
            icon: const Icon(Icons.download, size: 16),
            label: const Text('Importer mes tickets assignés'),
            onPressed: devConfigured(_gh.text, _lin.text) ? _importTickets : null,
          ),
        ]),
        if (_status.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(_status, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        ],
      ]),
    );
  }
}
