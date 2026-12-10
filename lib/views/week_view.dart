import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import 'quick_add_bar.dart';
import '../sounds.dart';
import '../store.dart';
import 'block_week_view.dart';
import 'tasks_sheet.dart';
import 'widgets.dart';
import '../i18n.dart';

/// Clé du RepaintBoundary de la vue semaine (pour l'export PNG).
final weekBoundaryKey = GlobalKey();

/// Vue semaine façon planner papier : toute la semaine (ou 4/2/1 jours) sur
/// un écran, en-têtes pastel, pastilles colorées, objectifs de la semaine,
/// ajout rapide « + » par jour et glisser-déposer d'un jour à l'autre.
class WeekView extends StatefulWidget {
  const WeekView({super.key, required this.onOpenDay, this.onOpenAgenda, this.onModeChanged});

  final void Function(DateTime day) onOpenDay;
  /// Ouvre la vue « Agenda classique » (style calendrier) — fourni par le shell principal.
  final void Function()? onOpenAgenda;
  /// Switch 2 positions (Time Blocking / Calendrier) — fourni par le shell.
  final void Function(int mode)? onModeChanged;

  @override
  State<WeekView> createState() => _WeekViewState();
}

class _WeekViewState extends State<WeekView> {
  /// Page centrale = semaine courante. PageView **infini** : ±5000 semaines
  /// navigables ≈ **±96 ans** (autant que les grands agendas concurrents).
  static const _basePage = 5000;
  late final PageController _controller;
  int _page = _basePage;

  DateTime _weekStartOf(int page) {
    final ws = startOfWeekFor(appNow(), store.settings.startOfWeek);
    return addDays(ws, 7 * (page - _basePage));
  }

  DateTime get _weekStart => _weekStartOf(_page);

  @override
  void initState() {
    super.initState();
    _controller = PageController(initialPage: _basePage);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Change de semaine AVEC l'animation de glisser (boutons, menu…).
  void _shift(int weeks) {
    final target = (_page + weeks).clamp(0, 2 * _basePage);
    _controller.animateToPage(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
  }

  /// Fiche des deux plannings locaux : noms + fiche contact de l'invité
  /// (adresse, téléphone, date de naissance → anniversaire 🎂 auto, notes).
  Future<void> _renameProfiles(BuildContext context, PlannerSettings s) async {
    // fiche « Moi »
    final moi = TextEditingController(text: T(s.profileNameMoi));
    final moiAddress = TextEditingController(text: s.moiAddress);
    final moiPhone = TextEditingController(text: s.moiPhone);
    final moiBirth = TextEditingController(text: s.moiBirthdate == null ? '' : _fmtBirthFr(s.moiBirthdate!));
    final moiEmergency = TextEditingController(text: s.moiEmergency);
    final moiNotes = TextEditingController(text: s.moiNotes);
    // fiche « Invité »
    final invite = TextEditingController(text: T(s.profileNameInvite));
    final address = TextEditingController(text: s.inviteAddress);
    final phone = TextEditingController(text: s.invitePhone);
    final birth = TextEditingController(text: s.inviteBirthdate == null ? '' : _fmtBirthFr(s.inviteBirthdate!));
    final notes = TextEditingController(text: s.inviteNotes);

    Widget fiche(String title, Color color, TextEditingController name, TextEditingController addr,
        TextEditingController tel, TextEditingController naiss, TextEditingController? urg, TextEditingController nts) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Align(alignment: Alignment.centerLeft, child: Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: color))),
        TextField(controller: name, decoration:  InputDecoration(labelText: T('Nom / pseudo'), isDense: true)),
        TextField(controller: addr, decoration:  InputDecoration(labelText: T('Adresse'), prefixIcon: Icon(Icons.location_on_outlined, size: 18), isDense: true)),
        TextField(controller: tel, decoration:  InputDecoration(labelText: T('Téléphone'), prefixIcon: Icon(Icons.phone_outlined, size: 18), isDense: true), keyboardType: TextInputType.phone),
        TextField(
          controller: naiss,
          decoration:  InputDecoration(
            labelText: T('Date de naissance (jj/mm/aaaa)'),
            hintText: T('→ anniversaire 🎂 chaque année'),
            prefixIcon: Icon(Icons.cake_outlined, size: 18),
            isDense: true,
          ),
          keyboardType: TextInputType.datetime,
        ),
        if (urg != null)
          TextField(controller: urg, decoration:  InputDecoration(labelText: T('🚨 Personne à appeler en cas de problème'), prefixIcon: Icon(Icons.emergency_outlined, size: 18), isDense: true)),
        TextField(controller: nts, decoration:  InputDecoration(labelText: T('Notes (allergies, préférences…)')), maxLines: 2),
      ]);
    }

    // fenêtre de personnalisation PLEIN ÉCRAN (appui long sur le sélecteur de planning),
    // avec bouton « ← Retour » explicite dans la barre d'application
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (ctx) => Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: T('Retour'),
              onPressed: () => Navigator.pop(ctx, false),
            ),
            title:  Text(T('Personnaliser « Moi » & « Invité »')),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                fiche(T('👤 MA RUBRIQUE « MOI »'), const Color(0xFF8E24AA), moi, moiAddress, moiPhone, moiBirth, moiEmergency, moiNotes),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 8),
                fiche(T('👥 RUBRIQUE « INVITÉ »'), const Color(0xFF1E88E5), invite, address, phone, birth, null, notes),
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.arrow_back), label:  Text(T('Retour')), onPressed: () => Navigator.pop(ctx, false))),
                const SizedBox(width: 10),
                Expanded(child: FilledButton.icon(icon: const Icon(Icons.save_outlined), label:  Text(T('Enregistrer')), onPressed: () => Navigator.pop(ctx, true))),
              ]),
            ),
          ),
        )));
    if (ok == true) {
      final parsedMoi = _parseBirthFr(moiBirth.text);
      final parsedInv = _parseBirthFr(birth.text);
      store.updateSettings(s.copyWith(
        profileNameMoi: canonicalFr(moi.text),
        profileNameInvite: canonicalFr(invite.text),
        moiAddress: moiAddress.text,
        moiPhone: moiPhone.text,
        moiBirthdate: parsedMoi?.toIso8601String().substring(0, 10),
        moiEmergency: moiEmergency.text,
        moiNotes: moiNotes.text,
        inviteAddress: address.text,
        invitePhone: phone.text,
        inviteBirthdate: parsedInv?.toIso8601String().substring(0, 10),
        inviteNotes: notes.text,
      ));
      // « Mon anniversaire » 🎂 (créé/mis à jour, ou supprimé si champ vide)
      final moiName = moi.text.trim().isEmpty ? 'Moi' : moi.text.trim();
      if (parsedMoi != null) {
        await store.setMoiBirthday(moiName, parsedMoi);
      } else {
        await store.clearMoiBirthday();
      }
      // anniversaire 🎂 de l'invité (idem)
      final invName = invite.text.trim().isEmpty ? T('l’invité') : invite.text.trim();
      if (parsedInv != null) {
        await store.setInviteBirthday(invName, parsedInv);
      } else {
        await store.clearInviteBirthday();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final days = visibleDaysFor(_weekStart, s.daySpan.clamp(1, 7), s.startOfWeek);
    final weekNum = isoWeekNumber(addDays(_weekStart, 3));

    return Column(
      children: [
        // barre de navigation semaine
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.chevron_left), tooltip: T('Semaine précédente'), onPressed: () => _shift(-1)),
              Expanded(
                child: InkWell(
                  onTap: () => _controller.animateToPage(_basePage, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic), // retour à aujourd’hui
                  // appui long = saut rapide à une semaine éloignée (raccourcis + mini-calendrier)
                  onLongPress: () => showWeekJumpDialog(context, _weekStart, (ws) {
                    final baseWs = startOfWeekFor(appNow(), s.startOfWeek);
                    final target = (_basePage + (ws.difference(baseWs).inDays / 7).round()).clamp(0, 2 * _basePage);
                    _controller.animateToPage(target, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
                  }),
                  child: Column(
                    children: [
                      Text(
                        s.showWeekNumber
                            ? '${weekOfLabel(weekNum)} · ${DateFormat('d MMM', gLocale).format(days.first)} – ${DateFormat('d MMM', gLocale).format(days.last)}'
                            : '${DateFormat('d MMM', gLocale).format(days.first)} – ${DateFormat('d MMM', gLocale).format(days.last)}',
                        style: Theme.of(context).textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      Text(T('toucher pour aujourd’hui'), style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
                    ],
                  ),
                ),
              ),
              IconButton(icon: const Icon(Icons.chevron_right), tooltip: T('Semaine suivante'), onPressed: () => _shift(1)),
              // switch 2 positions : Time Blocking | Calendrier
              // (visible seulement si la barre tient — évite le débordement à 360 px)
              if (MediaQuery.of(context).size.width >= 430)
                ViewModeSwitch(compact: true, mode: viewModeOf(s, 0), onMode: widget.onModeChanged ?? (_) {}),
              const SizedBox(width: 2),
              // Deux plannings locaux indépendants (ex. « Moi » / « Sarah ») :
              // chaque événement est enregistré dans le planning actif.
              // Tap = basculer de planning · APPUI LONG = fenêtre de personnalisation (fiches complètes).
              Tooltip(
                message: T('Deux plannings locaux : touchez pour basculer · APPUI LONG = personnaliser (fiches Moi/Invité, anniversaires…)'),
                child: GestureDetector(
                  onLongPress: () => _renameProfiles(context, s),
                  child: ActionChip(
                    avatar: Icon(Icons.person_outline, size: 16, color: currentAccent()),
                    label: Text(
                      s.profile == 'moi' ? T(profileMoiLabel(s)) : T(s.profileNameInvite),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                    backgroundColor: currentAccent().withValues(alpha: 0.12),
                    side: BorderSide(color: currentAccent().withValues(alpha: 0.6)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => store.updateSettings(s.copyWith(profile: s.profile == 'moi' ? 'invite' : 'moi')),
                  ),
                ),
              ),
              // menu compact (responsif) : jours affichés, vue, panneau tâches
              PopupMenuButton<String>(
                tooltip: T('Options de la vue semaine'),
                icon: const Icon(Icons.more_vert),
                onSelected: (v) {
                  switch (v) {
                    case 'sheet': showTasksSheet(context, _weekStart, widget.onOpenDay); break;
                    case 'w1': _shift(1); break; // semaine prochaine (+7 j)
                    case 'w2': _shift(2); break; // dans 2 semaines (+14 j)
                  }
                },
                itemBuilder: (_) => [
                  // switch 2 choix (Time Blocking | Calendrier) — remplace l'ancien item « Style Calendrier (vue agenda) »
                  if (widget.onModeChanged != null)
                    PopupMenuItem<String>(
                      enabled: false,
                      value: 'modeswitch',
                      child: ViewModeSwitch(compact: true, mode: viewModeOf(s, 0), onMode: widget.onModeChanged!),
                    ),
                  const PopupMenuDivider(),
                   PopupMenuItem(value: 'w1', child: Text(T('Semaine prochaine (+7 j)'))),
                   PopupMenuItem(value: 'w2', child: Text(T('Dans 2 semaines (+14 j)'))),
                  const PopupMenuDivider(),
                   PopupMenuItem(value: 'sheet', child: Text(T('Répartition · Tâches · Objectifs'))),
                ],
              ),
            ],
          ),
        ),
        // sélecteur 7 j / 5 j / VSD / WE / 1 j déplacé dans le bouton haut
        // (icône calendrier de la barre d'actions) pour gagner de la place
        // bandeau répartition façon Aviniti : temps prévu par catégorie cette semaine
        // (le bandeau de rectangles de jours est supprimé : la grille affiche déjà
        // les 7 jours en pastilles colorées, pas de double affichage)
        CategoryStrip(weekStart: _weekStart, onOpenDay: widget.onOpenDay),
        const Divider(height: 1),
        QuickAddBar(onCreated: (_) {}),
        const Divider(height: 1),
        // PageView horizontal INFINI : le doigt fait glisser la grille avec un
        // vrai mouvement de swipe (droite→gauche = semaine suivante,
        // gauche→droite = précédente) et on navigue sur ±5000 semaines (~±96 ans).
        // La grille de chaque page est dans un RepaintBoundary (export PNG) ;
        // la GlobalKey n'est posée que sur la page visible (pas de doublon de clé).
        Expanded(
          child: PageView.builder(
            controller: _controller,
            onPageChanged: (p) {
              if (s.swipeGestures) SoundService.instance.playUi('swipe'); // son de glissé
              setState(() => _page = p);
            },
            itemBuilder: (context, index) {
              final ws = _weekStartOf(index);
              return RepaintBoundary(
                key: index == _page ? weekBoundaryKey : null,
                // la vue « colonnes » a été supprimée (peu lisible) : toujours la grille time-blocking
                child: BlockWeekGrid(weekStart: ws, onOpenDay: widget.onOpenDay),
              );
            },
          ),
        ),
      ],
    );
  }
}


/// Bandeau façon Aviniti : une pastille colorée par catégorie avec le temps
/// prévu cette semaine (« Pro · 6 h »). Un tap ouvre l'onglet RÉPARTITION
/// du panneau bas ; la petite icône drapeau ouvre l'onglet OBJECTIFS.
class CategoryStrip extends StatelessWidget {
  const CategoryStrip({super.key, required this.weekStart, required this.onOpenDay});

  final DateTime weekStart;
  final void Function(DateTime) onOpenDay;

  @override
  Widget build(BuildContext context) {
    final totals = categoryMinutesOfWeek(store, weekStart);
    final entries = totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        children: [
          if (entries.isEmpty)
            Text(T('Aucune activité cette semaine — touchez un créneau de la grille pour planifier'),
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontStyle: FontStyle.italic),
            )
          else
            for (final e in entries)
              Builder(builder: (context) {
                final cat = store.categories.where((c) => c.id == e.key).firstOrNull;
                final color = cat != null ? Color(cat.color) : const Color(0xFF90A4AE);
                final target = store.weekCatGoalsFor(weekStart)[e.key] ?? 0;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    // tap sur la pastille = jauge circulaire façon Aviniti, sinon panneau Répartition
                    onTap: target > 0
                        ? () => showCategoryRing(context, e.key, weekStart)
                        : () => showTasksSheet(context, weekStart, onOpenDay, initialTab: 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: dark ? 0.9 : 0.85),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '${cat != null ? T(cat.name) : T('Sans catégorie')} · ${fmtDur(e.value)}${target > 0 ? ' / ${fmtDur(target)}' : ''}',
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                );
              }),
          IconButton(
            tooltip: T('Objectifs de la semaine'),
            iconSize: 17,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.flag_outlined, color: currentAccent()),
            onPressed: () => showTasksSheet(context, weekStart, onOpenDay, initialTab: 2),
          ),
        ],
      ),
    );
  }
}

/// Parse une date de naissance saisie en « jj/mm/aaaa » (tolérant : « 14/7/90 » aussi).
DateTime? _parseBirthFr(String v) {
  final m = RegExp(r'^(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{2,4})$').firstMatch(v.trim());
  if (m == null) return null;
  var y = int.parse(m.group(3)!);
  if (y < 100) y += y >= 30 ? 1900 : 2000; // 90 → 1990, 05 → 2005
  try {
    return DateTime(y, int.parse(m.group(2)!), int.parse(m.group(1)!));
  } catch (_) {
    return null;
  }
}

/// Formate une date ISO 'aaaa-mm-jj' en « jj/mm/aaaa » pour le champ de saisie.
String _fmtBirthFr(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}
