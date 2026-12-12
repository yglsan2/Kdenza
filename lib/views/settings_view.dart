import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';

import 'week_view.dart' show showProfilesSheet;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models.dart';
import '../geo/timezone_regions.dart';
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
import '../sync/dispo.dart';
import '../geo/travel.dart';
import '../integrations/dev_api.dart';
import '../integrations/dev_api2.dart';
import '../integrations/dev_sync.dart';

/// Réglages — tout est gratuit, rien n'est verrouillé (contrairement aux
/// planners propriétaires) : thèmes de page, couleur d'accent, début de
/// semaine, taille de police, rappels par défaut, export.
class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title:  Text(T('Réglages'))),
      // s est relu À CHAQUE rebuild du store : les switches bougent vraiment
      body: ListenableBuilder(listenable: store, builder: (context, _) {
        final s = store.settings;
        return ListView(
        children: [
          _section(context, 'Apparence'),
          // sélecteur de thèmes nommés avec aperçu (thème néon sombre noir+néon, Jour clair, etc.)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final e in [...appThemes.entries, MapEntry('perso', AppThemeDef(name: T('Personnalisé'), dark: s.darkMode, page: s.pageColor, accent: s.accentColor))])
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
                            Text(T(th.name.split(' — ').first), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: th.dark ? Colors.white : const Color(0xFF2B2B2B))),
                            Text(th.name.contains('—') ? T(th.name.split(' — ').last) : '', style: TextStyle(fontSize: 9, color: th.dark ? Colors.white60 : Colors.black54), maxLines: 1, overflow: TextOverflow.ellipsis),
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
            title:  Text(T('Mode sombre (thème personnalisé)')),
            trailing: SoundSwitch(value: s.darkMode, onChanged: (v) => store.updateSettings(s.copyWith(darkMode: v, appTheme: 'perso'))),
          ),
          ListTile(
            leading: const Icon(Icons.format_color_fill_outlined),
            title:  Text(T('Couleur de page')),
            subtitle:  Text(T('Thèmes papier, ou couleur libre (hex / pipette / RVB)')),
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
            title:  Text(T('Couleur des cases cochées (accent)')),
            subtitle:  Text(T('Presets, ou panneau complet couleur')),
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
          _section(context, T('Code couleur des jours (bandeau semaine)')),
          ...List.generate(7, (i) {
            final wd = ((s.startOfWeek - 1 + i) % 7) + 1; // ordre selon début de semaine
            final name = DateFormat('EEEE', gLocale).format(DateTime(2024, 1, wd));
            final color = s.weekdayColor(wd);
            return ListTile(
              dense: true,
              leading: const Icon(Icons.crop_square),
              title: Text(name[0].toUpperCase() + name.substring(1)),
              trailing: CircleAvatar(radius: 14, backgroundColor: Color(color)),
              onTap: () async {
                final picked = await showColorPickerDialog(context, initial: color, title: '${T('Couleur du ')}$name');
                if (picked == null) return;
                final list = List<int>.generate(7, (k) => s.weekdayColor(k + 1));
                list[wd - 1] = picked;
                store.updateSettings(s.copyWith(weekdayColors: list));
              },
            );
          }),
          ListTile(
            leading: const Icon(Icons.font_download_outlined),
            title:  Text(T('Police')),
            trailing: _cap(DropdownButton<String>(
                isExpanded: true,
              value: s.fontFamily.isEmpty ? '' : s.fontFamily,
              items:  [
                DropdownMenuItem(value: '', child: Text(T('Système'))),
                DropdownMenuItem(value: 'serif', child: Text(T('Serif'))),
                DropdownMenuItem(value: 'monospace', child: Text(T('Monospace'))),
                DropdownMenuItem(value: 'cursive', child: Text(T('Cursive'))),
              ],
              onChanged: (v) => store.updateSettings(s.copyWith(fontFamily: v ?? '')),
            )),
          ),
          ListTile(
            leading: const Icon(Icons.text_fields),
            title:  Text(T('Taille du texte')),
            subtitle: Slider(
              value: s.fontScale,
              min: 0.85,
              max: 1.4,
              divisions: 11,
              label: '${(s.fontScale * 100).round()} %',
              onChanged: (v) => store.updateSettings(s.copyWith(fontScale: v)),
            ),
          ),
          _section(context, T('Semaine')),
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
            title:  Text(T('Granularité horaire (aimantation des blocs)')),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.snapMinutes,
              items:  [
                DropdownMenuItem(value: 15, child: Text(T('15 min'))),
                DropdownMenuItem(value: 30, child: Text(T('30 min'))),
                DropdownMenuItem(value: 60, child: Text(T('60 min'))),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(snapMinutes: v)) : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.free_breakfast_outlined),
            title:  Text(T('Tampon auto après les réunions')),
            subtitle: Text(T('Ajoute automatiquement X min d’occupation après chaque réunion (visio, invité ou catégorie réunion)')),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.autoBufferMinutes,
              items: [
                DropdownMenuItem(value: 0, child: Text(T('Aucun'))),
                DropdownMenuItem(value: 5, child: Text(T('5 min'))),
                DropdownMenuItem(value: 10, child: Text(T('10 min'))),
                DropdownMenuItem(value: 15, child: Text(T('15 min'))),
                DropdownMenuItem(value: 30, child: Text(T('30 min'))),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(autoBufferMinutes: v)) : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.directions_car_outlined),
            title:  Text(T('Temps de trajet auto si lieu renseigné')),
            subtitle: Text(T('Bloque X min avant un bloc qui a un lieu (📍) — ex. 15 min pour rejoindre le lieu')),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.travelBufferMinutes,
              items: [
                DropdownMenuItem(value: 0, child: Text(T('Aucun'))),
                DropdownMenuItem(value: 10, child: Text(T('10 min'))),
                DropdownMenuItem(value: 15, child: Text(T('15 min'))),
                DropdownMenuItem(value: 30, child: Text(T('30 min'))),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(travelBufferMinutes: v)) : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.free_breakfast_outlined),
            key: const ValueKey('prep_buffer'),
            title:  Text(T('Tampon de préparation avant les réunions')),
            subtitle: Text(T('Bloque X min avant chaque réunion (visio, invité ou catégorie réunion) pour se préparer')),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.prepBufferMinutes,
              items: [
                DropdownMenuItem(value: 0, child: Text(T('Aucun'))),
                DropdownMenuItem(value: 5, child: Text(T('5 min'))),
                DropdownMenuItem(value: 10, child: Text(T('10 min'))),
                DropdownMenuItem(value: 15, child: Text(T('15 min'))),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(prepBufferMinutes: v)) : null,
            )),
          ),
          SwitchListTile(
            value: s.autoReplan,
            title:  Text(T('Replanification auto quand un bloc déborde')),
            subtitle: Text(T('Si le chrono dépasse la durée prévue, les blocs suivants du jour sont décalés automatiquement')),
            onChanged: (v) => store.updateSettings(s.copyWith(autoReplan: v)),
          ),
          ListTile(
            leading: const Icon(Icons.undo),
            key: const ValueKey('undo_replan'),
            enabled: store.hasUndoableReplan,
            title: Text(T('Annuler le dernier replan de blocs')),
            subtitle: Text(T('Restaure les dates et horaires des blocs déplacés automatiquement après un dépassement')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final n = await store.undoLastReplan();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(n > 0 ? T('Replan annulé : ') + '$n' + T(' bloc(s) restauré(s) ✓') : T('Rien à annuler'))));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.view_week_outlined),
            title:  Text(T('Jours affichés en vue semaine')),
            // trailing borné : à 360 px le libellé long ne doit pas manger toute la tuile
            trailing: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: DropdownButton<int>(
                value: s.daySpan,
                isExpanded: true,
                items: [
                  for (final span in [7, 5, 3, 2, 1])
                    DropdownMenuItem(value: span, child: Text(span == 7 ? T('7 jours (semaine complète)') : spanLabel(span, s.startOfWeek))),
                ],
                onChanged: (v) => v != null ? store.updateSettings(s.copyWith(daySpan: v)) : null,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title:  Text(T('Grille time-blocking : heure de début')),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.gridStartHour,
              items: List.generate(24, (h) => DropdownMenuItem(value: h, child: Text('$h h'))),
              onChanged: (v) => v != null && v < s.gridEndHour ? store.updateSettings(s.copyWith(gridStartHour: v)) : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title:  Text(T('Grille time-blocking : heure de fin')),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.gridEndHour,
              items: List.generate(24, (h) => DropdownMenuItem(value: h + 1, child: Text(h + 1 == 24 ? T('0 h (minuit)') : '${h + 1} h'))),
              onChanged: (v) => v != null && v > s.gridStartHour ? store.updateSettings(s.copyWith(gridEndHour: v)) : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.first_page),
            title:  Text(T('Premier jour de la semaine')),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.startOfWeek,
              items:  [
                DropdownMenuItem(value: 1, child: Text(T('Lundi'))),
                DropdownMenuItem(value: 2, child: Text(T('Mardi'))),
                DropdownMenuItem(value: 3, child: Text(T('Mercredi'))),
                DropdownMenuItem(value: 4, child: Text(T('Jeudi'))),
                DropdownMenuItem(value: 5, child: Text(T('Vendredi'))),
                DropdownMenuItem(value: 6, child: Text(T('Samedi'))),
                DropdownMenuItem(value: 7, child: Text(T('Dimanche'))),
              ],
              onChanged: (v) => v != null
                  // le dernier jour se règle automatiquement (veille du premier jour)
                  ? store.updateSettings(s.copyWith(startOfWeek: v, endOfWeek: autoEndOfWeek(v)))
                  : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.last_page),
            title:  Text(T('Dernier jour de la semaine')),
            subtitle:  Text(T('réglé automatiquement : veille du premier jour choisi')),
            trailing: Text(T(const ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'][s.endOfWeek - 1]), style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          // Région / territoire : déduit automatiquement du fuseau horaire choisi
          // (plus de liste française en dur) — subdivisions du pays concerné.
          Builder(builder: (context) {
            // auto ON -> fuseau du téléphone ; OFF -> fuseau choisi manuellement
            final zone = effectiveZone(s.autoTimezone ? '' : s.timeZoneName, localTzName());
            final country = countryForZone(zone);
            final subs = subdivisionsForZone(zone);
            final items = subs.isEmpty ? [country.isEmpty ? zone : country] : subs;
            final value = items.contains(s.region) ? s.region : items.first;
            return ListTile(
              leading: const Icon(Icons.public),
              title: Text(T('Région / territoire')),
              subtitle: Text(country.isEmpty
                  ? '${T('Fuseau')}: $zone'
                  : '${T('Pays détecté')} : ${T(country)} (${zone.isEmpty ? T('local') : zone})'),
              // trailing borné : les noms de régions sont longs, à 360 px il ne faut
              // pas que le dropdown mange toute la largeur de la tuile
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: DropdownButton<String>(
                  value: value,
                  isExpanded: true,
                  items: [for (final r in items) DropdownMenuItem(value: r, child: Text(T(r)))],
                  onChanged: (v) => v != null ? store.updateSettings(s.copyWith(region: v)) : null,
                ),
              ),
            );
          }),
          SoundSwitchListTile(
            secondary: const Icon(Icons.tag),
            title:  Text(T('Numéro de semaine')),
            value: s.showWeekNumber,
            onChanged: (v) => store.updateSettings(s.copyWith(showWeekNumber: v)),
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: Text(T('Format des heures')),
            subtitle: Text(T('Auto = 24 h en français, 12 h (AM/PM) en anglais')),
            trailing: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: DropdownButton<String>(
                value: s.hourFormat,
                isExpanded: true,
                items: [
                  DropdownMenuItem(value: 'auto', child: Text(T('Auto'))),
                  const DropdownMenuItem(value: '24h', child: Text('24 h')),
                  const DropdownMenuItem(value: '12h', child: Text('12 h')),
                ],
                onChanged: (v) => v != null ? store.updateSettings(s.copyWith(hourFormat: v)) : null,
              ),
            ),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.text_rotation_none),
            title:  Text(T('Texte adaptatif (vertical si le bloc est trop étroit)')),
            value: s.adaptiveText,
            onChanged: (v) => store.updateSettings(s.copyWith(adaptiveText: v)),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.playlist_add),
            title:  Text(T('Reporter les tâches non cochées au lendemain (« reporté »)')),
            subtitle:  Text(T('hors répétitions')),
            value: s.carryOverTasks,
            onChanged: (v) => store.updateSettings(s.copyWith(carryOverTasks: v)),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.swipe),
            title:  Text(T('Gestes de balayage (swipe ← → pour changer de semaine/jour)')),
            value: s.swipeGestures,
            onChanged: (v) => store.updateSettings(s.copyWith(swipeGestures: v)),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.widgets_outlined),
            title:  Text(T('Widget d’écran d’accueil Android (agenda du jour)')),
            subtitle: Text(T('affiche les 3 prochains blocs en un coup d’œil — données locales uniquement, aucun envoi réseau')),
            value: s.widgetEnabled,
            onChanged: (v) => store.updateSettings(s.copyWith(widgetEnabled: v)),
          ),
          _section(context, T('Auto-planification')),
          SwitchListTile(
            key: const ValueKey('auto_schedule'),
            value: s.autoSchedule,
            title: Text(T('Auto-scheduling continu des tâches')),
            subtitle: Text(T('Les tâches non planifiées sont placées automatiquement dans les trous libres, selon vos heures habituelles par catégorie')),
            onChanged: (v) => store.updateSettings(s.copyWith(autoSchedule: v)),
          ),
          ListTile(
            leading: const Icon(Icons.date_range),
            key: const ValueKey('auto_schedule_horizon'),
            title: Text(T('Horizon d’auto-planification')),
            trailing: _cap(DropdownButton<int>(
                isExpanded: true,
              value: s.autoScheduleHorizon,
              items: [3, 7, 14, 30].map((v) => DropdownMenuItem(value: v, child: Text('$v ${T('jours')}'))).toList(),
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(autoScheduleHorizon: v)) : null,
            )),
          ),
          SwitchListTile(
            key: const ValueKey('protect_focus'),
            value: s.protectFocusBlocks,
            title: Text(T('Protéger les blocs focus')),
            subtitle: Text(T('L’auto-scheduling ne place jamais une tâche sur un bloc focus (🎯)')),
            onChanged: (v) => store.updateSettings(s.copyWith(protectFocusBlocks: v)),
          ),
          ListTile(
            leading: const Icon(Icons.undo),
            key: const ValueKey('undo_autoschedule'),
            enabled: store.hasUndoableAutoSchedule,
            title: Text(T('Annuler le dernier placement auto')),
            subtitle: Text(T('Les dernières tâches auto-placées redeviennent non planifiées')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final n = await store.undoLastAutoSchedule();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(n > 0 ? T('Placement annulé : ') + '$n' + T(' tâche(s) non planifiée(s)') : T('Rien à annuler'))));
              }
            },
          ),
          _section(context, T('✨ Mode fun')),
          SwitchListTile(
            key: const ValueKey('fun_horoscope'),
            value: s.funHoroscope,
            secondary: const Icon(Icons.auto_awesome),
            title: Text(T('🔮 Horoscope du jour')),
            subtitle: Text(T('Signe, décan, thème astral et horoscope du jour ✨ — aussi : appui long sur le logo, ou pastille 🌙 en haut')),
            onChanged: (v) async {
              store.updateSettings(s.copyWith(funHoroscope: v));
              if (v && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(T('🔮 L’astrologie entre dans votre planning — bonne lecture des astres !')),
                  duration: const Duration(seconds: 3),
                ));
                // guidage : sans date de naissance, l'horoscope ne peut pas calculer le signe
                final hasBirth = (store.settings.moiBirthdate ?? '').isNotEmpty;
                if (!hasBirth) {
                  final go = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(T('🔮 Date de naissance')),
                      content: Text(T('Pour calculer votre signe et votre décan, renseignez votre date de naissance dans la rubrique « Moi » ✨')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(T('Plus tard'))),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(T('Renseigner ma date de naissance'))),
                      ],
                    ),
                  );
                  if (go == true && context.mounted) {
                    await showProfilesSheet(context);
                  }
                }
              }
            },
          ),
          SwitchListTile(
            key: const ValueKey('fun_fortune_cookie'),
            value: s.funFortuneCookie,
            secondary: const Icon(Icons.cookie_outlined),
            title: Text(T('🥠 Gâteau de chance')),
            subtitle: Text(T('Un petit mot fun et décalé à ouvrir quand vous voulez 🥠')),
            onChanged: (v) {
              store.updateSettings(s.copyWith(funFortuneCookie: v));
              if (v && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(T('🥠 Les gâteaux de chance sont ouverts. Que la fortune soit avec vous !')),
                  duration: const Duration(seconds: 3),
                ));
              }
            },
          ),
          _section(context, T('Fenêtre d’édition des tâches')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SegmentedButton<int>(
              key: const ValueKey('editor_mode'),
              showSelectedIcon: false,
              segments:  [
                ButtonSegment(value: 0, label: Text(T('Minimal')), icon: Icon(Icons.minimize_outlined, size: 16), tooltip: T('Peu d’options : titre, emoji, horaires complets, rappels personnalisés, sous-tâches, pièces jointes — sans pipette de couleur ni magasin')),
                ButtonSegment(value: 1, label: Text(T('Standard')), icon: Icon(Icons.view_agenda_outlined, size: 16), tooltip: T('Toutes les options sauf le magasin/courses (défaut)')),
                ButtonSegment(value: 2, label: Text(T('Complet')), icon: Icon(Icons.dashboard_customize_outlined, size: 16), tooltip: T('Fenêtre entière, magasin et produits de courses inclus')),
              ],
              selected: {s.editorMode},
              onSelectionChanged: (sel) => store.updateSettings(s.copyWith(editorMode: sel.first)),
            ),
          ),
           Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(T('Minimal = présets simples uniquement (titre, emoji, horaires, rappels, sous-tâches, pièces jointes). Standard = + couleur, catégorie, priorité, répétition, planning. Complet = + magasin et produits.'),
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
              segments:  [
                ButtonSegment(value: 0, label: Text(T('Off'), style: TextStyle(fontSize: 11)), icon: Icon(Icons.code_off, size: 14)),
                ButtonSegment(value: 1, label: Text(T('Informatique'), style: TextStyle(fontSize: 11)), icon: Icon(Icons.computer, size: 14)),
                ButtonSegment(value: 2, label: Text(T('Musique & artistes'), style: TextStyle(fontSize: 11)), icon: Icon(Icons.theater_comedy, size: 14)),
                ButtonSegment(value: 3, label: Text(T('Tous'), style: TextStyle(fontSize: 11)), icon: Icon(Icons.all_inclusive, size: 14)),
              ],
              selected: {s.infoPack},
              onSelectionChanged: (sel) => store.updateSettings(s.copyWith(infoPack: sel.first)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(T('Pack info : ajoute des rubriques de jargon (💻 Informatique → Dev / DevOps / AdminSys, 🎵 Musique & artistes → concerts, répétitions…) dans la fenêtre d’édition des tâches, rangées par sous-catégories.'),
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ),
          _section(context, T('Horloge & fuseau horaire')),
          ListTile(
            leading: const Icon(Icons.schedule),
            title:  Text(T('Heure actuelle de l’app')),
            // horloge dans le subtitle : en trailing elle mangerait toute la tuile à 360 px
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children:  [
                Text(T('synchronisée sur l’horloge réglée ci-dessous'), style: TextStyle(fontSize: 12)),
                SizedBox(height: 2),
                _AppClock(),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title:  Text(T('Décalage de l’horloge')),
            subtitle: Text('actuel : ${s.clockOffsetMinutes}${T(' min — utile si l’heure du téléphone est fausse')}'),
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
          SwitchListTile(
            key: const ValueKey('tz_auto_switch'),
            secondary: const Icon(Icons.auto_awesome),
            title: Text(T('Détection auto du fuseau horaire')),
            subtitle: Text(T('Utilise le fuseau détecté automatiquement par le téléphone')),
            value: s.autoTimezone,
            onChanged: (v) => store.updateSettings(s.copyWith(
                  autoTimezone: v,
                  // ON : on repasse en fuseau local auto ; OFF : on garde le dernier choix manuel
                  timeZoneName: v ? '' : s.timeZoneName,
                )),
          ),
          ListTile(
            key: const ValueKey('tz_tile'),
            leading: const Icon(Icons.public),
            title:  Text(T('Fuseau horaire')),
            subtitle: Text((s.autoTimezone || s.timeZoneName.isEmpty)
                ? '${T('Fuseau local du téléphone (')}${localTzName()})'
                : s.timeZoneName),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _pickTimeZone(context, s),
          ),
          _section(context, T('Lieu & trajets (rappels géolocalisés)')),
          ListTile(
            key: const ValueKey('home_address_tile'),
            leading: const Icon(Icons.home_outlined),
            title: Text(T('Mon adresse (point de départ des trajets)')),
            subtitle: Text(store.settings.homeAddress.isEmpty ? T('Non renseignée') : store.settings.homeAddress, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _homeAddressDialog(context),
          ),
          ListTile(
            leading: const Icon(Icons.directions),
            key: const ValueKey('default_travel_mode'),
            title: Text(T('Mode de locomotion par défaut')),
            trailing: _cap(DropdownButton<String>(
              isExpanded: true,
              value: store.settings.defaultTravelMode,
              items: [for (final en in travelModeLabels.entries) DropdownMenuItem(value: en.key, child: Text(T(en.value)))],
              onChanged: (v) => v != null ? store.updateSettings(store.settings.copyWith(defaultTravelMode: v)) : null,
            )),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(T('Avec un lieu sur un bloc (📍) et votre adresse renseignée, Kdenza calcule la distance et vous rappelle l’heure de départ selon votre mode de locomotion (à pied, rollers, vélo, EDPM, voiture…).'),
              style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ),
          _section(context, T('Synchronisation multi-appareils')),
          const _SyncSection(),
          _section(context, T('Partage & commentaires')),
          const _ShareSection(),
          _section(context, T('Calendriers externes (Google, Outlook, Apple… via .ics)')),
          const _IcsSection(),
          _section(context, T('Outils de dev (GitHub / Linear)')),
          const _DevToolsSection(),
          _section(context, T('Marqueurs temporels (grille)')),
          ...store.settings.markers.map((m) => ListTile(
                leading: Icon(Icons.watch_later_outlined, color: Color(m.color)),
                title: Text(m.label),
                subtitle: Text(fmtTime(context, m.minutes, s.use24hEffective)),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  tooltip: T('Supprimer ce marqueur horaire'),
                  onPressed: () => store.updateSettings(s.copyWith(markers: store.settings.markers.where((x) => x != m).toList())),
                ),
              )),
          ListTile(
            leading: const Icon(Icons.add_alarm),
            title:  Text(T('Ajouter un marqueur…')),
            onTap: () => _addMarker(context, s),
          ),
          // NOTE développeur : pour ajouter une langue, il suffit d'ajouter une entrée
          // dans `strings` (lib/i18n.dart) + `supportedLocales` — aucune autre modif requise.
          _section(context, T('Langue')),
          ListTile(
            leading: flagFor(s.locale, size: 22),
            title: Text(T('Langue de l’app')),
            subtitle: Text(s.locale == 'en' ? 'English' : T('Français')),
            trailing: _cap(DropdownButton<String>(
                isExpanded: true,
              value: s.locale,
              // drapeau seul (pas de code « FR »/« GB » à côté : redondant et moins joli)
              items: supportedLocales.entries.map((e) => DropdownMenuItem(value: e.key, child: flagFor(e.key, size: 20))).toList(),
              onChanged: (v) {
                if (v == null) return;
                store.updateSettings(s.copyWith(locale: v));
                gLocale = v; // T() lit cette variable globale
              },
            )),
          ),
          _section(context, T('Bruits de l’interface')),
          // interrupteur général : ne concerne QUE les bruits de gestes (playUi)
          SoundSwitchListTile(
            secondary: const Icon(Icons.music_note_outlined),
            title:  Text(T('Bruits activés (touches, glissements…)')),
            subtitle:  Text(T('Aucun son « joué » dans l’app : uniquement les bruits des interactions tactiles')),
            value: s.soundEnabled,
            onChanged: (v) => store.updateSettings(s.copyWith(soundEnabled: v)),
          ),
          // bruits d'interface UNIQUEMENT (touches, glissements, déposes) :
          // l'app ne « joue » aucun son (plus de marimba/cloche au cochage).
          SoundSwitchListTile(
            secondary: const Icon(Icons.touch_app_outlined),
            title:  Text(T('Bruits d’interface (touches, glissements, déposes)')),
            subtitle:  Text(T('Petits bruits tactiles uniquement : tap, glissé, pose d’un bloc… — aucun son joué')),
            value: s.uiSoundsEnabled,
            onChanged: (v) => store.updateSettings(s.copyWith(uiSoundsEnabled: v)),
          ),
          // choix du thème sonore d'interface (dossier assets/sfx/<theme>/)
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title:  Text(T('Thème sonore de l’interface')),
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
            title:  Text(T('Volume des sons d’interface')),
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
          _section(context, T('Rappels')),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title:  Text(T('Rappel par défaut')),
            subtitle:  Text(T('Appliqué automatiquement à chaque nouveau bloc horaire')),
            trailing: OutlinedButton.icon(
              icon: const Icon(Icons.tune, size: 16),
              label: Text(s.defaultReminderMinutes <= 0 ? T('Aucun') : formatReminder(s.defaultReminderMinutes)),
              onPressed: () async {
                final v = await showReminderPicker(context, initial: s.defaultReminderMinutes <= 0 ? null : s.defaultReminderMinutes);
                if (v == null) return; // annulé
                store.updateSettings(s.copyWith(defaultReminderMinutes: v)); // 0 = aucun
              },
            ),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title:  Text(T('Notifications activées')),
            value: s.notificationsEnabled,
            onChanged: (v) => store.updateSettings(s.copyWith(notificationsEnabled: v)),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.vibration),
            title:  Text(T('Vibrations')),
            value: s.vibrate,
            onChanged: (v) => store.updateSettings(s.copyWith(vibrate: v)),
          ),
          ListTile(
            leading: const Icon(Icons.style_outlined),
            title:  Text(T('Style des notifications')),
            trailing: _cap(DropdownButton<String>(
                isExpanded: true,
              value: s.notifStyle,
              items:  [
                DropdownMenuItem(value: 'ligne', child: Text(T('Ligne du jour (texte détaillé)'))),
                DropdownMenuItem(value: 'neon', child: Text(T('Néon (tâche en grand + temps restant)'))),
                DropdownMenuItem(value: 'cadran', child: Text(T('Cadran (anneau de progression)'))),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(notifStyle: v)) : null,
            )),
          ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.event_repeat),
            title:  Text(T('Rappel « préparer la semaine »')),
            subtitle:  Text(T('le dernier jour de la semaine, à l’heure choisie')),
            value: s.weeklyPrepReminder,
            onChanged: (v) => store.updateSettings(s.copyWith(weeklyPrepReminder: v)),
          ),
          if (s.weeklyPrepReminder) ...[
            ListTile(
              leading: const Icon(Icons.today_outlined),
              title:  Text(T('Jour du rappel prépa semaine')),
              trailing: _cap(DropdownButton<int>(
                isExpanded: true,
                value: s.weeklyPrepDay,
                items:  [
                  DropdownMenuItem(value: 1, child: Text(T('Lundi'))), DropdownMenuItem(value: 2, child: Text(T('Mardi'))),
                  DropdownMenuItem(value: 3, child: Text(T('Mercredi'))), DropdownMenuItem(value: 4, child: Text(T('Jeudi'))),
                  DropdownMenuItem(value: 5, child: Text(T('Vendredi'))), DropdownMenuItem(value: 6, child: Text(T('Samedi'))),
                  DropdownMenuItem(value: 7, child: Text(T('Dimanche'))),
                ],
                onChanged: (v) => v != null ? store.updateSettings(s.copyWith(weeklyPrepDay: v)) : null,
              )),
            ),
            ListTile(
              leading: const Icon(Icons.access_time),
              title:  Text(T('Heure du rappel prépa semaine')),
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
            title:  Text(T('Notification chaque matin (tâches du jour)')),
            value: s.morningReminder,
            onChanged: (v) => store.updateSettings(s.copyWith(morningReminder: v)),
          ),
          if (s.morningReminder)
            ListTile(
              leading: const Icon(Icons.access_time),
              title:  Text(T('Heure de la notification du matin')),
              trailing: _cap(DropdownButton<int>(
                isExpanded: true,
                value: s.morningHour,
                items: List.generate(24, (h) => DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')} h 00'))),
                onChanged: (v) => v != null ? store.updateSettings(s.copyWith(morningHour: v)) : null,
              )),
            ),
          SoundSwitchListTile(
            secondary: const Icon(Icons.push_pin_outlined),
            title:  Text(T('Notification « en cours » persistante')),
            subtitle:  Text(T('tâche en cours + temps restant + suivante, toute la journée, sans son ni vibration')),
            value: s.ongoingNotification,
            onChanged: (v) => store.updateSettings(s.copyWith(ongoingNotification: v)),
          ),
          _section(context, T('Catégories (code couleur)')),
          ...store.categories.map(
            (c) => ListTile(
              leading: CircleAvatar(backgroundColor: Color(c.color), radius: 12),
              title: Text(T(c.name)),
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
            title:  Text(T(T('Nouvelle catégorie'))),
            onTap: () => _editCategory(context, null),
          ),
          _section(context, T('Listes de courses (boîte de réception)')),
          // magasins avec pastilles de couleur (prédéfinies ou perso), façon la liste de courses maison
          ...store.shops.map(
            (sh) => ListTile(
              leading: CircleAvatar(backgroundColor: Color(sh.color), radius: 12),
              title: Text(T(sh.name)),
              // sous-titre : accès direct au catalogue du magasin (produits conseillés + produits perso ⭐)
              subtitle: Text('${sh.customProducts.length}${T(' produit(s) perso — catalogue & ajouts perso…')}'),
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
            title:  Text(T('Ajouter un magasin…')),
            onTap: () => showEditShopDialog(context),
          ),
          // catalogue produits accessible SANS magasin (alimentaire + soins/santé/propreté)
          ListTile(
            leading: const Icon(Icons.shopping_basket_outlined),
            title:  Text(T('Catalogue produits (sans magasin)…')),
            subtitle:  Text(T('aliments, soins, santé, propreté — pré-sélections directes')),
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
            title:  Text(T('Ajouter une préférence culinaire…')),
            onTap: () => _editCulinaryPref(context, s),
          ),
          _section(context, T('Assistant IA (optionnel)')),
          SoundSwitchListTile(
            secondary: const Icon(Icons.auto_awesome_outlined),
            title:  Text(T('Assistant IA pour les saisies floues')),
            subtitle:  Text(T('hors ligne par défaut ; l’IA (tier gratuit) n’est appelée que si la saisie locale échoue')),
            value: s.aiEnabled,
            onChanged: (v) => store.updateSettings(s.copyWith(aiEnabled: v)),
          ),
          ListTile(
            leading: const Icon(Icons.data_usage_outlined),
            title:  Text(T('Quota IA restant aujourd’hui')),
            subtitle: Text(aiAvailableNow()
                ? '${aiCallsLeftToday()}${T(' appel(s) restant(s) sur 25 — 100 % gratuit, l’appli fonctionne sans l’IA de toute façon')}'
                : aiUnavailableMessage()),
          ),
          // fournisseur IA au choix
          ListTile(
            leading: const Icon(Icons.swap_horiz),
            title:  Text(T('Fournisseur IA')),
            trailing: _cap(DropdownButton<String>(
                isExpanded: true,
              value: s.aiProvider == 'mistral' ? 'mistral' : 'gemini',
              items:  [
                DropdownMenuItem(value: 'gemini', child: Text(T('Gemini (Google, gratuit)'))),
                DropdownMenuItem(value: 'mistral', child: Text(T('Mistral (Paris, UE, gratuit)'))),
              ],
              onChanged: (v) => v != null ? store.updateSettings(s.copyWith(aiProvider: v)) : null,
            )),
          ),
          ListTile(
            leading: const Icon(Icons.model_training_outlined),
            title:  Text(T('Modèle IA')),
            subtitle: Text(s.aiModel.isEmpty ? '${T('par défaut : ')}${s.aiProvider == 'mistral' ? 'mistral-small-latest' : 'gemini-3.1-flash-lite'}${T(' (gratuit)')}' : s.aiModel),
            onTap: () async {
              final ctrl = TextEditingController(text: s.aiModel);
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title:  Text(T('Modèle IA')),
                  content: TextField(
                    controller: ctrl,
                    decoration: InputDecoration(
                      labelText: T('Nom du modèle'),
                      hintText: s.aiProvider == 'mistral' ? 'mistral-small-latest' : 'gemini-3.1-flash-lite',
                    ),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child:  Text(T('Annuler'))),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child:  Text(T('Enregistrer'))),
                  ],
                ),
              );
              if (ok == true) store.updateSettings(s.copyWith(aiModel: ctrl.text.trim()));
            },
          ),
          ListTile(
            leading: const Icon(Icons.link_outlined, color: Color(0xFF6366F1)),
            title:  Text(T('Créer ma clé API gratuite (Gemini)')),
            subtitle:  Text(T('aistudio.google.com → « Get API key » (offre gratuite incluse)')),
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
                   SnackBar(content: Text(T('Si le navigateur ne s’ouvre pas, copiez : aistudio.google.com/apikey'))),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.link_outlined, color: Color(0xFFFA6A2A)),
            title:  Text(T('Créer ma clé API gratuite (Mistral, Paris)')),
            subtitle:  Text(T('console.mistral.ai → « API keys » → « Create API key »')),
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
                   SnackBar(content: Text(T('Si le navigateur ne s’ouvre pas, copiez : console.mistral.ai/api-keys/'))),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.vpn_key_outlined),
            title:  Text(T('Clé API Mistral')),
            subtitle: Text(s.aiApiKey.isEmpty ? T('non renseignée — 100 % local') : '••••••••${s.aiApiKey.length > 4 ? s.aiApiKey.substring(s.aiApiKey.length - 4) : ''}'),
            onTap: () async {
              final ctrl = TextEditingController(text: s.aiApiKey);
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title:  Text(T('Clé API Mistral')),
                  content: TextField(
                    controller: ctrl,
                    obscureText: true,
                    decoration:  InputDecoration(labelText: T('Clé (stockée localement sur l’appareil uniquement)')),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child:  Text(T('Annuler'))),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child:  Text(T('Enregistrer'))),
                  ],
                ),
              );
              if (ok == true) store.updateSettings(s.copyWith(aiApiKey: ctrl.text.trim()));
            },
          ),
          _section(context, T('Sécurité')),
          ListTile(
            leading: Icon(s.appLockPin == null ? Icons.lock_open_outlined : Icons.lock_outline),
            title:  Text(T('Verrouillage de l’appli (gratuit)')),
            subtitle: Text(s.appLockPin == null
                ? T('Aucun verrou — définissez un PIN à 4 chiffres')
                : '${T('PIN activé')}${s.useBiometric ? T(' + biométrie') : ''}${T(' — modifier ou désactiver')}'),
            onTap: () => configureLockPin(context),
          ),
          if (s.appLockPin != null)
            SoundSwitchListTile(
              secondary: const Icon(Icons.fingerprint),
              title:  Text(T('Biométrie (empreinte / Windows Hello)')),
              value: s.useBiometric,
              onChanged: (v) => store.updateSettings(s.copyWith(useBiometric: v)),
            ),
          _section(context, T('Données')),
          ListTile(
            leading: const Icon(Icons.file_download_outlined),
            title:  Text(T('Exporter au format iCalendar (.ics)')),
            onTap: () async {
              try {
                final dir = await getApplicationDocumentsDirectory();
                final file = File('${dir.path}/agenda_libre.ics');
                await file.writeAsString(store.exportIcs());
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Données exportées ✓'))));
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
            title:  Text(T('Sauvegarder tout (JSON)')),
            subtitle:  Text(T('Événements, notes, catégories, réglages, objectifs')),
            onTap: () async {
              try {
                final dir = await getApplicationDocumentsDirectory();
                final file = File('${dir.path}/agenda_libre_backup.json');
                await file.writeAsString(store.exportBackup());
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Sauvegarde créée ✓'))));
                }
              } catch (e) {
                debugPrint('sauvegarde/export : $e'); // détail en console, message générique pour l'utilisateur
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Échec de l’opération'))));
                }
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.restore_outlined),
            title:  Text(T('Restaurer une sauvegarde (JSON)')),
            onTap: () => Safe.runAsync('restaurer JSON', () async {
              final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
              final path = picked?.files.firstOrNull?.path;
              if (path == null) return; // sélecteur annulé
              final ok = await store.importBackup(await File(path).readAsString());
              log.info('restauration JSON : ${ok ? 'OK' : 'fichier invalide'} ($path)');
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok ? T('Sauvegarde restaurée') : T('Fichier invalide — rien n’a été modifié')),
                ));
              }
            }, context: context),
          ),
          ListTile(
            leading: const Icon(Icons.file_upload_outlined),
            title:  Text(T('Importer un calendrier (.ics)')),
            subtitle:  Text(T('Sans doublons : les événements déjà connus sont ignorés')),
            onTap: () => Safe.runAsync(T('importer ICS'), () async {
              final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['ics']);
              final path = picked?.files.firstOrNull?.path;
              if (path == null) return; // sélecteur annulé
              final n = await store.importIcs(await File(path).readAsString());
              log.info('import ICS : $n${T(' événement(s) depuis ')}$path');
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n${T(' événement(s) importé(s)')}')));
              }
            }, context: context),
          ),
          _section(context, T('Confidentialité & données (RGPD)')),
           ListTile(
            leading: Icon(Icons.privacy_tip_outlined),
            title: Text(T('Données 100 % locales')),
            subtitle: Text(T('Agenda, notes, listes de courses et réglages sont stockés uniquement sur cet appareil. Aucun compte, aucune publicité, aucun pistage, aucune analytique, aucune donnée vendue ou partagée. L’assistant IA est désactivé par défaut : seules les phrases que vous dictez sont envoyées au fournisseur choisi (Google Gemini ou Mistral) avec votre propre clé API. Connexions chiffrées uniquement (HTTPS), aucun texte en clair sur le réseau.'),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.gavel_outlined),
            title:  Text(T('Vos droits (RGPD)')),
            subtitle:  Text(T('Accès, rectification, effacement, portabilité, opposition — exerçables à tout moment, droit de réclamation auprès de la CNIL')),
            onTap: () => _showLegalDialog(
              context,
              T('Vos droits — RGPD'),
               Text(T('Responsable du traitement : DesertYGL, développeur indépendant de Kdenza.\n\nDonnées traitées : uniquement celles que vous saisissez, stockées localement sur votre appareil. Aucune collecte côté serveur, aucun profilage, aucune publicité ciblée. Si vous activez l’assistant IA, seules les phrases que vous dictez sont envoyées au fournisseur que vous avez choisi (Google Gemini ou Mistral), avec votre propre clé API, via HTTPS.\n\nVos droits, exerçables à tout moment :\n• droit d’accès et de rectification : dans l’app, ou en exportant vos données ;\n• droit à l’effacement : bouton « Tout effacer » ci-dessus ;\n• droit à la portabilité : export JSON / ICS / PDF dans la section Données ;\n• droit d’opposition et de limitation : désactivez l’assistant IA et les rappels à tout moment.\n\nVous pouvez adresser une réclamation à la CNIL (www.cnil.fr) si vous estimez vos droits non respectés.'),
              ),
            ),
          ),
          if (s.aiApiKey.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.key_off_outlined),
              title:  Text(T('Supprimer la clé API enregistrée')),
              subtitle:  Text(T('La clé disparaît de l’appareil ; l’assistant IA repasse en mode 100 % local')),
              onTap: () => store.updateSettings(s.copyWith(aiApiKey: '')),
            ),
          ListTile(
            leading: const Icon(Icons.delete_forever_outlined),
            title:  Text(T('Tout effacer (droit à l’effacement)')),
            subtitle:  Text(T('Supprime définitivement toutes les données de l’app sur cet appareil — pensez à exporter une sauvegarde avant')),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title:  Text(T('Tout effacer ?')),
                  content:  Text(T('Toutes les données de Kdenza sur cet appareil seront supprimées définitivement.')),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child:  Text(T('Annuler'))),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child:  Text(T('Tout effacer'))),
                  ],
                ),
              );
              if (ok == true) {
                await store.resetAll();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text(T('Données effacées ✓'))));
                }
              }
            },
          ),
          _section(context, T('Mentions légales, licence & conformité')),
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title:  Text(T('Licence MIT — texte intégral')),
            subtitle:  Text(T('Kdenza est un logiciel libre : vous pouvez l’utiliser, le copier, le modifier et le redistribuer librement')),
            onTap: () => _showLegalDialog(
              context,
              T('Licence MIT'),
              // ouverture instantanée ; le texte intégral est chargé en tâche de fond
              FutureBuilder<String>(
                future: _licenseText(),
                builder: (ctx, snap) => SingleChildScrollView(
                  child: SelectableText(
                    snap.hasData ? snap.data! : T('Chargement de la licence…'),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                  ),
                ),
              ),
              wide: true,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_outlined),
            title:  Text(T('Mentions légales')),
            subtitle:  Text(T('Éditeur, hébergement, propriété intellectuelle, garantie et responsabilité')),
            onTap: () => _showLegalDialog(
              context,
              T('Mentions légales'),
               Text(T('Éditeur : DesertYGL — application « Kdenza » créée par DesertYGL, distribuée gratuitement.\nDirecteur de la publication : DesertYGL.\n\nHébergement : aucun. Kdenza fonctionne intégralement en local sur votre appareil ; aucune donnée n’est transmise à un serveur de l’éditeur (il n’y en a pas).\n\nPropriété intellectuelle : le code source est distribué sous licence MIT (voir la licence ci-dessus). Le nom « Kdenza », le logo et les visuels de l’app sont © 2026 DesertYGL. Les sons de l’interface proviennent de la licence Sonniss #GameAudioGDC (voir assets/sfx/NOTICE.txt).\n\nGarantie et responsabilité : le logiciel est fourni « tel quel », sans aucune garantie, conformément à la licence MIT. Dans la limite autorisée par la loi applicable, la responsabilité de l’éditeur ne saurait être engagée pour tout dommage direct ou indirect résultant de l’utilisation du logiciel. Pensez à exporter régulièrement une sauvegarde de vos données.\n\nContact / signalement : via le dépôt du projet (bugs, questions légales, droits d’auteur).'),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.accessibility_new_outlined),
            title:  Text(T('Accessibilité (RGAA 4.1)')),
            subtitle:  Text(T('Déclaration d’accessibilité : contrastes, lecteurs d’écran, cibles tactiles, zoom, gestes désactivables')),
            onTap: () => _showLegalDialog(
              context,
              T('Déclaration d’accessibilité — RGAA 4.1'),
               Text(T('Kdenza s’engage à rendre son application accessible, conformément au RGAA 4.1 (niveau AA visé).\n\nMoyens mis en œuvre :\n• contrastes de couleurs élevés (thèmes sombre et clair) ;\n• textes redimensionnables (taille de police + zoom dédié en vue Jour) ;\n• cibles tactiles d’au moins 40 px et boutons de taille uniforme ;\n• compatibilité lecteur d’écran (labels sémantiques, tooltips sur les icônes) ;\n• aucun contenu clignotant ; animations désactivables ;\n• gestes (swipe) désactivables dans les réglages ; navigation clavier possible sur PC.\n\nÉtat de conformité : partiellement conforme, travaux en cours. Si vous rencontrez un obstacle d’accessibilité, merci de le signaler via le dépôt du projet : il sera traité en priorité.'),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title:  Text(T('À propos')),
            subtitle:  Text(T('Kdenza — visual time planner libre (MIT), créé par DesertYGL. 100 % gratuit, sans publicité, sans compte. Données locales uniquement.')),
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
                     Text(T('Kdenza — visual time planner\nCréée par DesertYGL · Version 1.0.0\nLibre (licence MIT) · 100 % gratuit, sans publicité, sans compte.\nToutes les données restent locales.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child:  Text(T('Fermer'))),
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
    final label = TextEditingController(text: T('Midi'));
    var minutes = 12 * 60;
    var color = s.accentColor;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSt) {
        return AlertDialog(
          title:  Text(T('Nouveau marqueur temporel')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: label, decoration:  InputDecoration(labelText: T('Libellé (ex. Midi, Déjeuner…)'))),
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
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child:  Text(T('Annuler'))),
            FilledButton(
              onPressed: () {
                store.updateSettings(s.copyWith(markers: [...s.markers, TimeMarker(label: label.text.trim().isEmpty ? 'Marqueur' : label.text.trim(), minutes: minutes, color: color)]));
                Navigator.of(ctx).pop();
              },
              child:  Text(T('Ajouter')),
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
      return T('MIT License — Copyright (c) 2026 DesertYGL\n\nTexte intégral : fichier LICENSE à la racine du projet.');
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
          TextButton(onPressed: () => Navigator.pop(ctx), child:  Text(T('Fermer'))),
        ],
      ),
    );
  }

  Future<void> _editCategory(BuildContext context, Category? existing) async {
    final name = TextEditingController(text: T(existing?.name ?? ''));
    var color = existing?.color ?? Palette.categoryColors.first;
    final isNew = existing == null;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(isNew ? T('Nouvelle catégorie') : T('Renommer la catégorie')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration:  InputDecoration(labelText: T('Nom')), autofocus: true),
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
                    label:  Text(T('Pipette / hex…')),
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
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child:  Text(T('Annuler'))),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty) return;
                final c = Category(
                  id: existing?.id ?? appNow().millisecondsSinceEpoch.toString(),
                  name: canonicalFr(name.text.trim()), // saisie éventuellement traduite → re-stockée en FR
                  color: color,
                );
                if (isNew) {
                  store.addCategory(c);
                } else {
                  store.updateCategory(c);
                }
                Navigator.of(ctx).pop();
              },
              child:  Text(T('OK')),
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
      title:  Text(T('Préférence culinaire')),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration:  InputDecoration(labelText: T('ex. végan, sans lactose, bio…')),
        onSubmitted: (_) {},
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child:  Text(T('Annuler'))),
        FilledButton(
          onPressed: () {
            final v = ctrl.text.trim();
            if (v.isNotEmpty && !store.settings.culinaryPrefs.contains(v)) {
              store.updateSettings(store.settings.copyWith(culinaryPrefs: [...store.settings.culinaryPrefs, v]));
            }
            Navigator.of(ctx).pop();
          },
          child:  Text(T('Ajouter')),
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
      DateFormat('HH:mm:ss · EEE d MMM yyyy', gLocale).format(appNow()),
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
    log.warn(T('tz database déjà initialisée (ignoré)'), e);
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
            title:  Text(T('🌍 Fuseau horaire')),
            content: SizedBox(
              width: 340,
              height: 420,
              child: Column(children: [
                TextField(
                  decoration:  InputDecoration(labelText: T('Rechercher un fuseau…'), prefixIcon: Icon(Icons.search), isDense: true),
                  onChanged: (v) => setSt(() => query = v),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final z = filtered[i];
                      final label = z.isEmpty ? '${T('Fuseau local du téléphone (')}${localTzName()})' : z;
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
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child:  Text(T('Annuler')))],
          );
        },
      );
    },
  );
  if (picked != null && context.mounted) {
    // le choix d'un fuseau met à jour automatiquement la région proposée
    final zone = picked.isEmpty ? localTzName() : picked;
    store.updateSettings(store.settings.copyWith(
      timeZoneName: picked,
      autoTimezone: picked.isEmpty, // choix manuel d'un fuseau précis -> auto OFF ; '' -> auto ON
      region: defaultRegionForZone(zone),
    ));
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
             Text(T('Non configurée côté développeur (clés Supabase dans lib/sync/sync_key_local.dart). Sans compte, tout reste 100 % local.'),
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          if (svc.configured) ...[
            TextField(
              key: const ValueKey('sync_email'),
              controller: _email,
              decoration:  InputDecoration(labelText: T('E-mail du compte'), isDense: true),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey('sync_pass'),
              controller: _pass,
              decoration:  InputDecoration(labelText: T('Mot de passe'), isDense: true),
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
                  label:  Text(T('Créer un compte')),
                  onPressed: () => _run('sync.signUp', () => svc.signUp(_email.text.trim(), _pass.text)),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('sync_signin'),
                  icon: const Icon(Icons.login, size: 16),
                  label:  Text(T('Se connecter')),
                  onPressed: () => _run('sync.signIn', () => svc.signIn(_email.text.trim(), _pass.text)),
                ),
                FilledButton.icon(
                  key: const ValueKey('sync_now'),
                  icon: const Icon(Icons.sync, size: 16),
                  label:  Text(T('Synchroniser maintenant')),
                  onPressed: () => _run('sync.now', () => svc.syncNow(
                        exportState: () => store.exportBackup(),
                        importState: (raw) => store.importBackup(raw),
                      )),
                ),
                if (svc.enabled)
                  OutlinedButton.icon(
                    key: const ValueKey('sync_signout'),
                    icon: const Icon(Icons.logout, size: 16),
                    label:  Text(T('Se déconnecter')),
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
                ? '${T('Activée pour ')}${svc.email ?? ''}${T(' — dernier échange : ')}${svc.lastSyncAt != null ? DateFormat('d MMM yyyy HH:mm', gLocale).format(svc.lastSyncAt!) : 'jamais'}. $_status'
                : '${T('Désactivée — l’app reste 100 % locale. ')}$_status',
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
  String _role = 'read'; // rôle du code créé : 'read' (lecture seule) ou 'edit' (édition collaborative)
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
        onEvents: (ownerId, events) => store.applySharedEvents(ownerId, events), // fusion latest-wins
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
      return  Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Text(T('Connectez d’abord la synchronisation multi-appareils ci-dessus pour activer le partage. Sans compte, tout reste 100 % local.'),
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
                decoration:  InputDecoration(labelText: T('Libellé (ex. « Famille »)'), isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              key: const ValueKey('share_create'),
              icon: const Icon(Icons.add_link, size: 16),
              label:  Text(T('Créer un code')),
              onPressed: () async {
                final code = await ShareService.instance.createShareCode(_label.text.trim(), role: _role);
                if (code != null && mounted) {
                  await showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title:  Text(T('Code d’invitation créé ✓')),
                      content: SelectableText(code, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2)),
                      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child:  Text(T('OK')))],
                    ),
                  );
                  _refresh();
                }
              },
            ),
          ]),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            key: const ValueKey('share_role'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 'read', label: Text(T('👁 Lecture seule'), style: const TextStyle(fontSize: 11)), icon: const Icon(Icons.visibility, size: 14)),
              ButtonSegment(value: 'edit', label: Text(T('✏️ Édition'), style: const TextStyle(fontSize: 11)), icon: const Icon(Icons.edit, size: 14)),
            ],
            selected: {_role},
            onSelectionChanged: (s) => setState(() => _role = s.first),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              key: const ValueKey('share_dispo'),
              icon: const Icon(Icons.event_available, size: 16),
              label: Text(T('Partager mes dispos (lien + créneaux)')),
              onPressed: () => Safe.runAsync('share.dispo', () async {
                final code = await createAvailabilityShare(label: _label.text.trim());
                if (code != null && mounted) {
                  await showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(T('Lien de disponibilité créé ✓')),
                      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SelectableText(code, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2)),
                        const SizedBox(height: 8),
                        Text(T('Vos invités voient votre planning en lecture seule, avec vos prochains trous libres proposés en commentaire.'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                      ]),
                      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(T('OK')))],
                    ),
                  );
                  _refresh();
                } else if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Hors ligne — réessaie plus tard'))));
                }
              }, context: context),
            ),
            OutlinedButton.icon(
              key: const ValueKey('share_poll'),
              icon: const Icon(Icons.how_to_vote, size: 16),
              label: Text(T('Sonder un créneau (3 dispos)')),
              onPressed: () => Safe.runAsync('share.poll', () async {
                final ok = await postPoll(_label.text.trim().isEmpty ? T('Quel créneau vous convient ?') : _label.text.trim());
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? T('Sondage posté ✓ — les invités votent « +A », « +B »…') : T('Aucun trou libre à proposer'))));
                }
              }, context: context),
            ),
            OutlinedButton.icon(
              key: const ValueKey('share_poll_results'),
              icon: const Icon(Icons.bar_chart, size: 16),
              label: Text(T('Résultats du sondage')),
              onPressed: () => Safe.runAsync('share.pollResults', () async {
                final svc = ShareService.instance;
                final uid = SyncService.instance.uid ?? '';
                final cs = await svc.commentsFor(uid, 'POLL');
                final polls = cs.where((c) => c.body.startsWith('🗳️')).toList();
                final poll = polls.isEmpty ? null : polls.last;
                if (poll == null) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Aucun sondage posté pour l’instant'))));
                  return;
                }
                final question = poll.body.split('\n').first.replaceFirst('🗳️ ', '');
                final votes = parsePollVotes([for (final c in cs) if (!c.body.startsWith('🗳️')) c.body]);
                final options = parsePollOptions(poll.body);
                final recap = buildPollResultText(question, options, votes, locale: gLocale);
                if (mounted) {
                  await showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(T('Résultats du sondage')),
                      content: SelectableText(recap),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(T('OK'))),
                        FilledButton(
                            onPressed: () async {
                              Navigator.pop(ctx);
                              await svc.addComment(uid, 'POLL', recap);
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Récap posté ✓'))));
                            },
                            child: Text(T('Poster le récap'))),
                      ],
                    ),
                  );
                }
              }, context: context),
            ),
          ]),
          const Divider(height: 18),
          Text(T('Mes disponibilités partagées :'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(T('Jours proposés :'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
          Wrap(spacing: 4, runSpacing: 4, children: [
            for (var i = 0; i < 7; i++)
              FilterChip(
                key: ValueKey('dispo_wd_$i'),
                label: Text(['L', 'M', 'M', 'J', 'V', 'S', 'D'][i]),
                selected: (store.settings.dispoWeekdays & (1 << i)) != 0,
                onSelected: (v) => store.updateSettings(store.settings.copyWith(
                      dispoWeekdays: v ? (store.settings.dispoWeekdays | (1 << i)) : (store.settings.dispoWeekdays & ~(1 << i)),
                    )),
              ),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: DropdownButtonFormField<int>(
              key: const ValueKey('dispo_slot'),
              initialValue: store.settings.dispoSlotMinutes,
              decoration: InputDecoration(labelText: T('Durée des créneaux'), isDense: true),
              items: [30, 60, 90, 120].map((v) => DropdownMenuItem(value: v, child: Text('$v min'))).toList(),
              onChanged: (v) => v != null ? store.updateSettings(store.settings.copyWith(dispoSlotMinutes: v)) : null,
            )),
            const SizedBox(width: 8),
            Expanded(child: DropdownButtonFormField<int>(
              key: const ValueKey('dispo_days'),
              initialValue: store.settings.dispoDaysAhead,
              decoration: InputDecoration(labelText: T('Horizon (jours)'), isDense: true),
              items: [7, 14, 30].map((v) => DropdownMenuItem(value: v, child: Text('$v j'))).toList(),
              onChanged: (v) => v != null ? store.updateSettings(store.settings.copyWith(dispoDaysAhead: v)) : null,
            )),
          ]),
          for (final c in _myCodes)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.vpn_key_outlined, size: 20),
              title: Text(c['code']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
              subtitle: Text('${c['label']?.toString() ?? ''}${c['role'] == 'edit' ? ' · ✏️ ${T('édition')}' : ' · 👁 ${T('lecture seule')}'}'),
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
           Text(T('Rejoindre le planning d’un autre avec son code :'), style: TextStyle(fontSize: 12)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: TextField(
                key: const ValueKey('share_join_field'),
                controller: _code,
                decoration:  InputDecoration(labelText: T('Code à 8 caractères'), isDense: true),
                textCapitalization: TextCapitalization.characters,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const ValueKey('share_join'),
              icon: const Icon(Icons.login, size: 16),
              label:  Text(T('Rejoindre')),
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
              title:  Text(T('Planning rejoint')),
              subtitle: Text(o['id'] ?? ''),
              trailing: IconButton(
                icon: const Icon(Icons.logout, size: 20),
                tooltip: T('Quitter ce planning partagé'),
                onPressed: () async {
                  await Safe.runAsync('share.leave', () => ShareService.instance.leaveShare(o['id']!), quiet: true);
                  store.removeSharedOwner(o['id']!);
                  _refresh();
                },
              ),
            ),
          const SizedBox(height: 6),
          Row(children: [
            OutlinedButton.icon(
              key: const ValueKey('share_pull'),
              icon: const Icon(Icons.refresh, size: 16),
              label:  Text(T('Rafraîchir les plannings partagés')),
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
        dialogTitle: T('Enregistrer le calendrier (.ics) — importable dans Google/Outlook/Apple'),
        fileName: name,
        type: FileType.custom,
        allowedExtensions: ['ics'],
        bytes: utf8.encode(ics),
      );
      if (path != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${T('Exporté : ')}$path (${events.length}${T(' événement(s)) ✓')}')));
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
          content: Text(added > 0 ? '$added${T(' événement(s) importé(s) ✓ (')}${parsed.length - added}${T(' déjà connus ignorés)')}' : T('Aucun nouvel événement dans ce fichier')),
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
                label:  Text(T('Exporter la semaine (.ics)')),
                onPressed: () => _export(context, weekStart, weekStart.add(const Duration(days: 6)), 'semaine'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('ics_export_month'),
                icon: const Icon(Icons.upload_file, size: 16),
                label:  Text(T('Exporter le mois (.ics)')),
                onPressed: () => _export(context, monthStart, monthEnd, 'mois'),
              ),
              FilledButton.icon(
                key: const ValueKey('ics_import'),
                icon: const Icon(Icons.file_download, size: 16),
                label:  Text(T('Importer un .ics…')),
                onPressed: () => _import(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            T('Sync live : collez l’URL .ics privée de votre calendrier (Google, Outlook, Apple…) — ses rendez-vous apparaissent dans la grille, en lecture seule, et sont rafraîchis automatiquement.'),
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 2),
          if (store.settings.externalCalendars.isEmpty)
            Text(T('Aucun calendrier externe pour l’instant.'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
          for (final cal in store.settings.externalCalendars)
            ListTile(
              key: ValueKey('extcal_${cal.id}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_month, color: Color(cal.color)),
              title: Text(cal.name, style: const TextStyle(fontSize: 13)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('${cal.provider == 'caldav' ? '🔄 CalDAV (2-way) · ' : '🔗 ICS (live) · '}${cal.url}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                if (store.syncStatuses[cal.id] != null)
                  Text(_syncStatusText(store.syncStatuses[cal.id]!), style: TextStyle(fontSize: 10, color: store.syncStatuses[cal.id]!.ok ? Colors.green : Colors.redAccent)),
              ]),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    key: ValueKey('extcal_switch_${cal.id}'),
                    value: cal.enabled,
                    onChanged: (v) => store.updateSettings(store.settings.copyWith(
                          externalCalendars: [for (final c in store.settings.externalCalendars) c.id == cal.id ? c.copyWith(enabled: v) : c],
                        )),
                  ),
                  IconButton(
                    key: ValueKey('extcal_del_${cal.id}'),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    tooltip: T('Supprimer ce calendrier'),
                    onPressed: () => store.updateSettings(store.settings.copyWith(
                          externalCalendars: [for (final c in store.settings.externalCalendars) if (c.id != cal.id) c],
                        )),
                  ),
                ],
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('extcal_add'),
                icon: const Icon(Icons.add_link, size: 16),
                label: Text(T('Ajouter un calendrier (.ics)')),
                onPressed: () => _addCalendarDialog(context),
              ),
              FilledButton.icon(
                key: const ValueKey('extcal_sync'),
                icon: const Icon(Icons.sync, size: 16),
                label: Text(T('Synchroniser maintenant')),
                onPressed: () async {
                  var n = 0;
                  await Safe.runAsync('extcal.sync', () async {
                    n = await store.syncExternalCalendars();
                    n += await store.syncCalDAVCalendars();
                  }, context: context);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n${T(' événement(s) synchronisé(s) ✓')}')));
                  }
                },
              ),
            ],
          ),
          SwitchListTile(
            key: const ValueKey('extcal_auto'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: store.settings.extSyncAuto,
            title: Text(T('Synchronisation auto (toutes les 15 min)'), style: const TextStyle(fontSize: 13)),
            onChanged: (v) => store.updateSettings(store.settings.copyWith(extSyncAuto: v)),
          ),
        ],
      ),
    );
  }

  /// Boîte de dialogue d'ajout d'un calendrier externe (URL .ics privée).
  Future<void> _addCalendarDialog(BuildContext context) async {
    final name = TextEditingController();
    final url = TextEditingController();
    final caldavUser = TextEditingController();
    final caldavPass = TextEditingController();
    var provider = 'ics';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(T('Ajouter un calendrier (.ics)')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('extcal_name'),
              controller: name,
              decoration: InputDecoration(labelText: T('Nom du calendrier'), hintText: T('ex. Google pro')),
            ),
            TextField(
              key: const ValueKey('extcal_url'),
              controller: url,
              decoration: InputDecoration(labelText: T('URL .ics'), hintText: 'https://…/basic.ics'),
              keyboardType: TextInputType.url,
            ),
            StatefulBuilder(builder: (ctx, setSt) => Column(children: [
              DropdownButtonFormField<String>(
                key: const ValueKey('extcal_provider'),
                initialValue: provider,
                decoration: InputDecoration(labelText: T('Type de synchronisation'), isDense: true),
                items: [
                  DropdownMenuItem(value: 'ics', child: Text(T('ICS — lecture live (Google/Outlook/Apple)'))),
                  DropdownMenuItem(value: 'caldav', child: Text(T('CalDAV — 2-way (Nextcloud/ownCloud/Radicale)'))),
                ],
                onChanged: (v) { if (v != null) setSt(() => provider = v); },
              ),
              if (provider == 'caldav') ...[
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('extcal_caldav_user'),
                  controller: caldavUser,
                  decoration: InputDecoration(labelText: T('Identifiant CalDAV'), isDense: true),
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('extcal_caldav_pass'),
                  controller: caldavPass,
                  obscureText: true,
                  decoration: InputDecoration(labelText: T('Mot de passe / mot de passe d’appli'), isDense: true),
                ),
              ],
            ])),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dctx, false), child: Text(T('Annuler'))),
          FilledButton(
            key: const ValueKey('extcal_ok'),
            onPressed: () => Navigator.pop(dctx, true),
            child: Text(T('Ajouter')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final u = url.text.trim();
    if (!u.startsWith('http')) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('URL .ics invalide'))));
      }
      return;
    }
    final cal = ExternalCalendar(
      id: 'ext-${DateTime.now().millisecondsSinceEpoch}',
      name: name.text.trim().isEmpty ? T('Calendrier externe') : name.text.trim(),
      url: u,
      provider: provider,
    );
    await store.updateSettings(store.settings.copyWith(externalCalendars: [...store.settings.externalCalendars, cal]));
    if (provider == 'caldav') {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('kdanza_caldav_user_${cal.id}', caldavUser.text.trim());
      await prefs.setString('kdanza_caldav_pass_${cal.id}', caldavPass.text.trim());
    }
    // première synchro immédiate pour un retour visuel direct
    await Safe.runAsync('extcal.firstSync', () => store.syncExternalCalendars(), context: context, quiet: true);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Calendrier ajouté ✓'))));
    }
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
  final _td = TextEditingController();
  final _as = TextEditingController();
  final _jrDomain = TextEditingController();
  final _jrEmail = TextEditingController();
  final _jrToken = TextEditingController();
  final _noKey = TextEditingController();
  final _noDb = TextEditingController();
  final _excl = TextEditingController();
  String _status = '';

  @override
  void initState() {
    super.initState();
    () async {
      try {
        final p = await SharedPreferences.getInstance();
        _excl.text = store.settings.devExcludeLabels;
        _gh.text = p.getString(_kGh) ?? effectiveGithubPat(null);
        _lin.text = p.getString(_kLin) ?? effectiveLinearKey(null);
        _td.text = p.getString(DevSyncService.kTodoist) ?? '';
        _as.text = p.getString(DevSyncService.kAsana) ?? '';
        _jrDomain.text = p.getString(DevSyncService.kJiraDomain) ?? '';
        _jrEmail.text = p.getString(DevSyncService.kJiraEmail) ?? '';
        _jrToken.text = p.getString(DevSyncService.kJiraToken) ?? '';
        _noKey.text = p.getString(DevSyncService.kNotionKey) ?? '';
        _noDb.text = p.getString(DevSyncService.kNotionDb) ?? '';
      } catch (_) {}
      if (mounted) setState(() {});
    }();
  }

  @override
  void dispose() {
    _gh.dispose();
    _lin.dispose();
    _td.dispose();
    _as.dispose();
    _jrDomain.dispose();
    _jrEmail.dispose();
    _jrToken.dispose();
    _noKey.dispose();
    _noDb.dispose();
    super.dispose();
  }

  Future<void> _saveTokens() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kGh, _gh.text.trim());
      await p.setString(_kLin, _lin.text.trim());
      await p.setString(DevSyncService.kTodoist, _td.text.trim());
      await p.setString(DevSyncService.kAsana, _as.text.trim());
      await p.setString(DevSyncService.kJiraDomain, _jrDomain.text.trim());
      await p.setString(DevSyncService.kJiraEmail, _jrEmail.text.trim());
      await p.setString(DevSyncService.kJiraToken, _jrToken.text.trim());
      await p.setString(DevSyncService.kNotionKey, _noKey.text.trim());
      await p.setString(DevSyncService.kNotionDb, _noDb.text.trim());
      setState(() => _status = T('Tokens enregistrés localement ✓'));
    } catch (e) {
      log.warn('dev.saveTokens', e);
      setState(() => _status = T('Erreur d’enregistrement'));
    }
  }

  Future<void> _importTickets() async {
    await Safe.runAsync('dev.import', () async {
      final tickets = await fetchAllDevTickets(
        gh: _gh.text,
        lin: _lin.text,
        todoist: _td.text,
        asana: _as.text,
        jiraDomain: _jrDomain.text,
        jiraEmail: _jrEmail.text,
        jiraToken: _jrToken.text,
        notionKey: _noKey.text,
        notionDb: _noDb.text,
      );
      if (!mounted) return;
      if (tickets.isEmpty) {
        setState(() => _status = T('Aucun ticket assigné ouvert trouvé (ou tokens invalides)'));
        ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text(T('Aucun ticket assigné ouvert trouvé'))));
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
              Text('${tickets.length}${T(' ticket(s) assigné(s) — choisir à importer :')}', style: const TextStyle(fontWeight: FontWeight.w700)),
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
                      title: Text('${t.emoji} ${T(t.title)}', style: const TextStyle(fontSize: 13)),
                      subtitle: Text('${t.service[0].toUpperCase()}${t.service.substring(1)} · ${t.state}'),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child:  Text(T('Annuler'))),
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
        setState(() => _status = '$added${T(' tâche(s) ajoutée(s) (')}${selected.length - added}${T(' déjà présentes)')}');
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$added${T(' ticket(s) importé(s) dans les tâches ✓')}')));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
         Text(T('Importez vos tickets assignés (GitHub Issues/PR, Linear, Todoist, Asana, Jira, Notion) directement en tâches, avec le vrai titre. Tokens stockés uniquement sur cet appareil. Le bloc est coché automatiquement quand le ticket est fermé à distance.'),
          style: TextStyle(fontSize: 11, color: Colors.grey),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_exclude_labels'),
          controller: _excl,
          decoration: InputDecoration(labelText: T('Étiquettes exclues de l’import dev (séparées par des virgules)'), isDense: true),
          onSubmitted: (v) => store.updateSettings(store.settings.copyWith(devExcludeLabels: v.trim())),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_github_pat'),
          controller: _gh,
          obscureText: true,
          decoration:  InputDecoration(labelText: T('Token GitHub (PAT, scopes repo)'), isDense: true),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_linear_key'),
          controller: _lin,
          obscureText: true,
          decoration:  InputDecoration(labelText: T('Clé API Linear (lin_api_…)'), isDense: true),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_todoist'),
          controller: _td,
          obscureText: true,
          decoration:  InputDecoration(labelText: T('Token API Todoist'), isDense: true),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_asana'),
          controller: _as,
          obscureText: true,
          decoration:  InputDecoration(labelText: T('Token personnel Asana (PAT)'), isDense: true),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_jira_domain'),
          controller: _jrDomain,
          decoration:  InputDecoration(labelText: T('Domaine Jira (ex. ma-boite.atlassian.net)'), isDense: true),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_jira_email'),
          controller: _jrEmail,
          decoration:  InputDecoration(labelText: T('E-mail Jira'), isDense: true),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_jira_token'),
          controller: _jrToken,
          obscureText: true,
          decoration:  InputDecoration(labelText: T('Token API Jira'), isDense: true),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_notion_key'),
          controller: _noKey,
          obscureText: true,
          decoration:  InputDecoration(labelText: T('Token d’intégration Notion (secret_…)'), isDense: true),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('dev_notion_db'),
          controller: _noDb,
          decoration:  InputDecoration(labelText: T('ID de la base Notion (tâches)'), isDense: true),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            key: const ValueKey('dev_save'),
            icon: const Icon(Icons.save, size: 16),
            label:  Text(T('Enregistrer les tokens')),
            onPressed: _saveTokens,
          ),
          FilledButton.icon(
            key: const ValueKey('dev_import'),
            icon: const Icon(Icons.download, size: 16),
            label:  Text(T('Importer mes tickets assignés')),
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

/// Ligne de statut de synchro d'un calendrier externe : « ✓ Dernière synchro : il y a 5 min · 12 événement(s) ».
String _syncStatusText(SyncStatus st) {
  final mins = appNow().difference(st.at).inMinutes;
  final ago = mins < 1 ? T('à l’instant') : mins < 60 ? '${T('il y a ')}$mins min' : '${T('il y a ')}${(mins / 60).round()} h';
  final head = '${st.ok ? '✓' : '✗'} ${T('Dernière synchro : ')}$ago';
  final tail = st.ok ? (st.events > 0 ? ' · ${st.events} ${T('événement(s)')}' : '') : ' · ${st.detail}';
  return '$head$tail';
}

/// Dialogue « Mon adresse » : enregistre l'adresse + géocodage (coordonnées pour les distances).
Future<void> _homeAddressDialog(BuildContext context) async {
  final ctrl = TextEditingController(text: store.settings.homeAddress);
  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(T('Mon adresse')),
      content: TextField(controller: ctrl, maxLines: 2, decoration: InputDecoration(labelText: T('Adresse postale complète'), isDense: true)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(T('Annuler'))),
        FilledButton(
          onPressed: () async {
            final addr = ctrl.text.trim();
            if (addr.isEmpty) return;
            final g = await geocode(addr); // coordonnées pour les calculs de trajet (best-effort)
            await store.updateSettings(store.settings.copyWith(homeAddress: addr, homeLat: g?.lat, homeLng: g?.lng));
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: Text(T('Enregistrer')),
        ),
      ],
    ),
  );
}
