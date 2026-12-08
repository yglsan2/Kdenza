import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:intl/intl.dart';

import '../emojis.dart';
import '../products_catalog.dart';
import '../product_suggestions.dart';
import '../models.dart';
import '../sounds.dart';
import '../store.dart';
import 'color_picker.dart';

/// Bouton « premium » : à l'appui, la tuile se rétrécit légèrement
/// (scale 0.92) et émet un halo de la couleur d'accent.
/// Utilise [Listener] (événements pointeur bruts) pour ne JAMAIS
/// entrer en compétition avec les gestes des boutons enfants.
/// Switch avec son « toggle » à chaque changement (effet visuel + sonore).
class SoundSwitch extends StatelessWidget {
  const SoundSwitch({super.key, required this.value, required this.onChanged, this.activeColor});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) => Switch(
        value: value,
        activeThumbColor: activeColor,
        onChanged: (v) {
          SoundService.instance.playUi('toggle'); // interrupteur : son dédié
          onChanged?.call(v);
        },
      );
}

/// SwitchListTile avec son « toggle » à chaque changement.
class SoundSwitchListTile extends StatelessWidget {
  const SoundSwitchListTile({super.key, required this.value, required this.onChanged, this.title, this.subtitle, this.secondary, this.activeColor});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget? title;
  final Widget? subtitle;
  final Widget? secondary;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) => SwitchListTile(
        value: value,
        activeThumbColor: activeColor,
        title: title,
        subtitle: subtitle,
        secondary: secondary,
        onChanged: (v) {
          SoundService.instance.playUi('toggle');
          onChanged?.call(v);
        },
      );
}

class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.glowColor, this.radius = 12});

  final Widget child;
  final VoidCallback? onTap;
  final Color? glowColor; // halo à l'appui (couleur d'accent du thème)
  final double radius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final glow = widget.glowColor;
    return Listener(
      onPointerDown: (_) {
        setState(() => _down = true);
        SoundService.instance.playUi('click'); // son de tap sur chaque bouton
        widget.onTap?.call();
      },
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: glow == null
                ? null
                : _down
                    ? [BoxShadow(color: glow.withValues(alpha: 0.55), blurRadius: 18, spreadRadius: 1)]
                    : [BoxShadow(color: glow.withValues(alpha: 0.16), blurRadius: 8)],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// En-tête de section « polish » : icône accent + titre gras + filet en
/// dégradé (accent → transparent). Utilisé dans toutes les vues pour un
/// rendu homogène et premium.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final accent = currentAccent();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 2,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                gradient: LinearGradient(colors: [
                  accent.withValues(alpha: dark ? 0.9 : 0.7),
                  accent.withValues(alpha: 0),
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
  const EventTile({super.key, required this.event, required this.store, this.onTap, this.compact = false, this.zoom = 1.0});

  final PlannerEvent event;
  final PlannerStore store;
  final VoidCallback? onTap;
  final bool compact;
  final double zoom; // zoom du texte en vue Jour (réglable +/-)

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
        // ombre colorée sous la tuile en mode sombre (effet premium)
        elevation: dark ? 3 : 0,
        shadowColor: base.withValues(alpha: dark ? 0.35 : 0),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: base.withValues(alpha: dark ? 0.55 : 0.45), width: 0.8),
          ),
          child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap == null
              ? null
              : () {
                  SoundService.instance.playUi('click'); // son de tap
                  onTap!();
                },
          onLongPress: onTap == null
              ? null
              : () {
                  Feedback.forLongPress(context); // retour haptique au début du appui long
                  SoundService.instance.playUi('pickup');
                  _showTileMenu(context, event, store, onTap);
                },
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
                      onChanged: (_) {
                        SoundService.instance.playUi('confirm'); // coche = confirmation douce
                        store.toggleDone(event.id);
                      },
                    ),
                  )
                else
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(top: 5, right: 4),
                    decoration: BoxDecoration(color: base, shape: BoxShape.circle),
                  ),
                // pastille de couleur du magasin (courses)
                if (store.shopOf(event.shopId) != null)
                  Container(
                    width: 9,
                    height: 9,
                    margin: const EdgeInsets.only(top: 5, right: 4),
                    decoration: BoxDecoration(color: Color(store.shopOf(event.shopId)!.color), shape: BoxShape.circle),
                  ),
                // étoile de priorité façon TickTick (★ haute, ☆ basse)
                if (event.priority > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 3, top: 2),
                    child: Icon(
                      event.priority >= 2 ? Icons.star : Icons.star_outline,
                      size: 13,
                      color: event.priority >= 2 ? const Color(0xFFFFB300) : Colors.grey,
                    ),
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
                          fontSize: (compact ? 11 : 12.5) * s.fontScale * zoom,
                          decoration: event.done ? TextDecoration.lineThrough : null,
                          color: event.done ? Colors.grey : null,
                          fontWeight: event.isTask ? FontWeight.w400 : FontWeight.w600,
                        ),
                      ),
                      if (!event.isTask && event.startMinutes != null && !compact)
                        Text(
                          '${fmtTime(context, event.startMinutes!, s.use24h)}${event.endMinutes != null ? ' – ${fmtTime(context, event.endMinutes!, s.use24h)}' : ''}',
                          style: TextStyle(fontSize: 10.5 * s.fontScale * zoom, color: Colors.black54),
                        ),
                      // progression de la checklist : ex. « ☑ 2/4 »
                      if (event.subtasks.isNotEmpty)
                        Text(
                          '☑ ${event.subtaskProgress.$1}/${event.subtaskProgress.$2} sous-tâches',
                          style: TextStyle(fontSize: 10 * s.fontScale * zoom, color: Colors.black54),
                        ),
                    ],
                  ),
                ),
                if (!event.recurrence.isNone)
                  const Icon(Icons.repeat, size: 11, color: Colors.black45),
                if (event.reminderMinutes != null)
                  Tooltip(
                    message: 'Rappel ${formatReminder(event.reminderMinutes)} avant le début',
                    child: const Icon(Icons.notifications_active_outlined, size: 11, color: Colors.black45),
                  ),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }

  /// Menu contextuel (appui long) : éditer, cocher, reporter à demain, supprimer.
  static void _showTileMenu(BuildContext context, PlannerEvent event, PlannerStore store, VoidCallback? onTap) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text('Éditer « ${event.title} »'),
              onTap: () { Navigator.pop(ctx); onTap?.call(); },
            ),
            // découper une grosse tâche en sous-blocs répartis sur la semaine
            ListTile(
              leading: const Icon(Icons.call_split),
              title: const Text('Découper en sous-blocs…'),
              onTap: () async {
                Navigator.pop(ctx);
                final count = TextEditingController(text: '3');
                final mins = TextEditingController(text: '45');
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (dctx) => AlertDialog(
                    title: Text('Découper « ${event.title} »'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(controller: count, decoration: const InputDecoration(labelText: 'Nombre de blocs'), keyboardType: TextInputType.number),
                        TextField(controller: mins, decoration: const InputDecoration(labelText: 'Durée de chaque bloc (min)'), keyboardType: TextInputType.number),
                      ],
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(dctx, false), child: const Text('Annuler')),
                      FilledButton(onPressed: () => Navigator.pop(dctx, true), child: const Text('Découper')),
                    ],
                  ),
                );
                if (ok == true) {
                  final n = int.tryParse(count.text) ?? 3;
                  final m = int.tryParse(mins.text) ?? 45;
                  final created = await store.splitTaskIntoBlocks(event.title, n.clamp(2, 10), m.clamp(15, 240));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${created.length} bloc(s) créé(s) sur les prochains jours ✓'), duration: const Duration(seconds: 2)),
                    );
                  }
                }
              },
            ),
            if (event.isTask) ...[
              ListTile(
                leading: Icon(event.done ? Icons.check_box_outline_blank : Icons.check_box_outlined),
                title: Text(event.done ? 'Marquer non fait' : 'Marquer fait'),
                onTap: () { Navigator.pop(ctx); store.toggleDone(event.id); },
              ),
              ListTile(
                leading: const Icon(Icons.skip_next_outlined),
                title: const Text('Reporter à demain'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await store.deferToTomorrow(event.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Tâche reportée à demain ↷'), duration: Duration(seconds: 2)),
                    );
                  }
                },
              ),
            ],
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
              title: const Text('Supprimer', style: TextStyle(color: Colors.redAccent)),
              onTap: () async {
                Navigator.pop(ctx);
                await store.removeEvent(event.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Supprimé'),
                      duration: const Duration(seconds: 3),
                      action: SnackBarAction(
                        label: 'Annuler',
                        onPressed: () => store.undoRemove(),
                      ),
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// ============================================================================
/// Sélecteur d'emoji en bottom sheet (façon Slack / Telegram) :
/// champ de recherche par mots-clés EN HAUT, puces de catégories, puis une
/// grande grille scrollable. Les emojis récents (persistés) sont en premier.
/// Retourne l'emoji choisi (ou null si fermé sans choix).
/// ============================================================================
Future<String?> showEmojiPicker(BuildContext context, {String? initial}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _EmojiPickerSheet(initial: initial),
  );
}

class _EmojiPickerSheet extends StatefulWidget {
  const _EmojiPickerSheet({this.initial});
  final String? initial;

  @override
  State<_EmojiPickerSheet> createState() => _EmojiPickerSheetState();
}

class _EmojiPickerSheetState extends State<_EmojiPickerSheet> {
  final _search = TextEditingController();
  String _cat = 'Récents';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _pick(String em) {
    // mémorise dans les récents (persisté, max 12)
    store.updateSettings(store.settings.copyWith(
      recentEmojis: pushRecentEmoji(store.settings.recentEmojis, em),
    ));
    Navigator.of(context).pop(em);
  }

  @override
  Widget build(BuildContext context) {
    final recents = store.settings.recentEmojis;
    final query = _search.text.trim();
    final searching = query.isNotEmpty;
    final shown = searching
        ? searchEmojis(query)
        : _cat == 'Récents'
            ? (recents.isNotEmpty ? recents : emojiCategories['Travail & études']!)
            : (emojiCategories[_cat] ?? emojiCategories.values.first);
    final cats = ['Récents', ...emojiCategories.keys];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const Icon(Icons.emoji_emotions_outlined, size: 20),
              const SizedBox(width: 8),
              const Expanded(child: Text('Choisir un emoji', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              IconButton(
                tooltip: 'Fermer le sélecteur d’emoji',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]),
            const SizedBox(height: 8),
            // recherche par mots-clés (ex. « lait », « sport », « cadeau »)
            TextField(
              controller: _search,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Rechercher… (ex. lait, sport, cadeau, anniversaire)',
                prefixIcon: Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            if (!searching)
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final c in cats)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(c, style: const TextStyle(fontSize: 12)),
                          selected: _cat == c,
                          onSelected: (_) => setState(() => _cat = c),
                        ),
                      ),
                  ],
                ),
              ),
            if (searching)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  shown.isEmpty ? 'Aucun emoji pour « $query »' : '${shown.length} résultat(s) pour « $query »',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
            const SizedBox(height: 6),
            // grande grille scrollable (hauteur bornée, le reste défile)
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.42,
              child: shown.isEmpty
                  ? const Center(child: Text('Aucun résultat — essayez un autre mot-clé', style: TextStyle(color: Colors.grey)))
                  : GridView.count(
                      crossAxisCount: 8,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                      children: [
                        for (final em in shown)
                          Pressable(
                            radius: 10,
                            glowColor: currentAccent(),
                            onTap: () => _pick(em),
                            child: Container(
                              decoration: BoxDecoration(
                                color: widget.initial == em ? currentAccent().withValues(alpha: 0.3) : null,
                                borderRadius: BorderRadius.circular(10),
                                border: widget.initial == em ? Border.all(color: currentAccent(), width: 1.5) : null,
                              ),
                              child: Center(child: Text(em, style: const TextStyle(fontSize: 24))),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ============================================================================
/// Sélecteur de délai de rappel : puces de préréglages + saisie personnalisée
/// Jours / Heures / Minutes (avec steppers +/-).
/// Retourne : null = annulé (ne rien changer) ; 0 = « Aucun rappel » ;
/// sinon le délai en minutes. Les appelants font `v == 0 ? null : v`.
/// ============================================================================
Future<int?> showReminderPicker(BuildContext context, {required int? initial}) {
  return showDialog<int?>(
    context: context,
    builder: (ctx) => _ReminderPickerDialog(initial: initial),
  );
}

class _ReminderPickerDialog extends StatefulWidget {
  const _ReminderPickerDialog({required this.initial});
  final int? initial;

  @override
  State<_ReminderPickerDialog> createState() => _ReminderPickerDialogState();
}

class _ReminderPickerDialogState extends State<_ReminderPickerDialog> {
  static const presets = <int?>[null, 5, 15, 30, 60, 120, 1440, 2880];

  late int _j; // jours
  late int _h; // heures
  late int _m; // minutes
  final _totalCtrl = TextEditingController(); // saisie libre du total en minutes
  final _totalFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final t = widget.initial ?? 0;
    _j = t ~/ 1440;
    _h = (t % 1440) ~/ 60;
    _m = t % 60;
    _totalCtrl.text = '$t';
  }

  @override
  void dispose() {
    _totalCtrl.dispose();
    _totalFocus.dispose();
    super.dispose();
  }

  int get _total => _j * 1440 + _h * 60 + _m;

  void _set(int j, int h, int m) => setState(() {
        _j = j.clamp(0, 365);
        _h = h.clamp(0, 23);
        _m = m.clamp(0, 59);
        // on resynchronise le champ « total en minutes » sans écraser la saisie en cours
        if (!_totalFocus.hasFocus) _totalCtrl.text = '$_total';
      });

  Widget _stepper(String label, int value, void Function(int) onChanged) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 2),
        Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: 'Diminuer $label',
            icon: const Icon(Icons.remove_circle_outline, size: 20),
            visualDensity: VisualDensity.compact,
            onPressed: () => onChanged(value - 1),
          ),
          SizedBox(
            width: 44,
            child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          IconButton(
            tooltip: 'Augmenter $label',
            icon: const Icon(Icons.add_circle_outline, size: 20),
            visualDensity: VisualDensity.compact,
            onPressed: () => onChanged(value + 1),
          ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(children: [
        Icon(Icons.notifications_active_outlined, size: 20),
        SizedBox(width: 8),
        Text('Rappel avant le début'),
      ]),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // préréglages rapides
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in presets)
                  ChoiceChip(
                    label: Text(p == null ? 'Aucun' : formatReminder(p)),
                    selected: (p == null && _total == 0) || p == _total,
                    onSelected: (_) => _set(p == null ? 0 : p ~/ 1440, p == null ? 0 : (p % 1440) ~/ 60, p == null ? 0 : p % 60),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Personnalisé :', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _stepper('Jours', _j, (v) => _set(v, _h, _m)),
                _stepper('Heures', _h, (v) => _set(_j, v, _m)),
                _stepper('Minutes', _m, (v) => _set(_j, _h, v)),
              ],
            ),
            const SizedBox(height: 8),
            // saisie libre façon Acalendar : taper directement le délai total en minutes
            TextField(
              controller: _totalCtrl,
              focusNode: _totalFocus,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: '… ou taper le délai total en minutes',
                hintText: 'ex. 95 = 1 h 35',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (v) {
                final n = int.tryParse(v);
                if (n != null && n >= 0) _set(n ~/ 1440, (n % 1440) ~/ 60, n % 60);
              },
            ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                _total == 0 ? 'Aucun rappel' : 'Rappel ${formatReminder(_total)} avant',
                style: TextStyle(fontWeight: FontWeight.w800, color: currentAccent()),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(null), child: const Text('Annuler')),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_total), // 0 = « Aucun rappel »
          child: const Text('OK'),
        ),
      ],
    );
  }
}

/// ============================================================================
/// Catalogue de produits habituels d'un magasin, en DEUX NIVEAUX :
/// 1. la liste des rubriques (emoji + nom + nombre de produits) ;
/// 2. au tap sur une rubrique, la grille de ses produits en puces
///    sélectionnables / désélectionnables (tap = toggle) ;
/// la barre du bas ajoute toute la sélection à la boîte de réception
/// avec le magasin choisi.
/// ============================================================================
/// [shopId] est facultatif : sans magasin choisi, le catalogue s’ouvre quand même
/// « sans magasin » (les produits partent dans l’inbox sans shopId).
Future<void> showProductCatalogDialog(BuildContext context, PlannerStore store, String? shopId) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => _ProductCatalogDialog(store: store, shopId: shopId),
  );
}

class _ProductCatalogDialog extends StatefulWidget {
  const _ProductCatalogDialog({required this.store, this.shopId});
  final PlannerStore store;
  final String? shopId;

  @override
  State<_ProductCatalogDialog> createState() => _ProductCatalogDialogState();
}

class _ProductCatalogDialogState extends State<_ProductCatalogDialog> {
  /// Produits sélectionnés (toutes rubriques confondues), persistés entre les pages.
  final Set<String> _selected = {};
  /// Rubrique ouverte (null = page des rubriques).
  ProductCategory? _open;
  /// Page « Mes produits personnalisés » ouverte.
  bool _showPerso = false;

  @override
  void initState() {
    super.initState();
    // le magasin est remplacé (copyWith) à chaque ajout de produit perso :
    // on écoute le store pour rafraîchir la page « Mes produits personnalisés ».
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  /// Magasin relu à jour depuis le store (jamais d’objet périmé).
  ShopStore? get _shop => widget.store.shopOf(widget.shopId);

  /// Métadonnées (émoji/couleur) d'un produit personnalisé du magasin.
  CustomProduct? _metaOf(String name) {
    final shop = _shop;
    if (shop == null) return null;
    for (final p in shop.customProducts) {
      if (p.name == name) return p;
    }
    return null;
  }

  Future<void> _addSelection(BuildContext ctx) async {
    if (_selected.isEmpty) return;
    SoundService.instance.playUi('confirm');
    final items = _selected.toList()..sort();
    for (final p in items) {
      final meta = _metaOf(p);
      await widget.store.addInboxItem(p, shopId: widget.shopId, emoji: meta?.emoji, color: meta?.color);
    }
    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
        content: Text('${items.length} produit(s) ajouté(s) à la boîte de réception (${_shop?.name ?? 'magasin'})'),
        duration: const Duration(seconds: 2),
      ));
    }
    setState(() => _selected.clear());
    // couche de suggestion : « Chocolat » → proposer « Pain » dans le magasin habituel…
    if (ctx.mounted && items.isNotEmpty) {
      await maybeSuggestPairing(ctx, widget.store, items.first, shopId: widget.shopId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = _shop != null ? Color(_shop!.color) : Theme.of(context).colorScheme.primary;
    return AlertDialog(
      title: Row(children: [
        if (_shop != null)
          Container(width: 14, height: 14, margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: Color(_shop!.color), shape: BoxShape.circle)),
        Expanded(
          child: Text(
            _showPerso
                ? '⭐ Mes produits — ${_shop?.name ?? ''}'
                : _open == null
                    ? (_shop == null ? 'Produits habituels (sans magasin)' : 'Produits habituels — ${_shop!.name}')
                    : '${_open!.emoji} ${_open!.name}',
            style: const TextStyle(fontSize: 16),
          ),
        ),
        if (_showPerso || _open != null)
          IconButton(
            tooltip: 'Retour aux rubriques',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => setState(() {
              _open = null;
              _showPerso = false;
            }),
          ),
      ]),
      content: SizedBox(
        width: 420,
        height: 380,
        child: _showPerso
            ? _persoPage(dark, accent)
            : _open == null
                ? _rubriquesPage(dark, accent)
                : _produitsPage(dark, accent),
      ),
      actions: [
        if (_selected.isNotEmpty) ...[
          TextButton.icon(
            icon: const Icon(Icons.clear_all),
            label: const Text('Tout désélectionner'),
            onPressed: () => setState(() => _selected.clear()),
          ),
          const SizedBox(width: 4),
          FilledButton.icon(
            icon: const Icon(Icons.add_shopping_cart),
            label: Text('Ajouter ${_selected.length} produit(s)'),
            onPressed: () => _addSelection(context),
          ),
          const SizedBox(width: 4),
        ],
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer')),
      ],
    );
  }

  /// Page 1 : la liste des rubriques du catalogue + l'entrée « Mes produits personnalisés ».
  Widget _rubriquesPage(bool dark, Color accent) {
    final persoCount = _shop?.customProducts.length ?? 0;
    final persoSelected = _shop == null
        ? 0
        : _selected.where((p) => _shop!.customProducts.any((c) => c.name == p)).length;
    final hasShop = _shop != null;
    return ListView.separated(
      // la tuile « Mes produits personnalisés » n’a de sens que rattachée à un magasin
      itemCount: productCatalog.length + (hasShop ? 1 : 0),
      separatorBuilder: (_, __) => Divider(height: 1, color: dark ? Colors.white12 : Colors.black12),
      itemBuilder: (context, i) {
        // première tuile : les produits personnalisés du magasin
        if (hasShop && i == 0) {
          return ListTile(
            dense: true,
            tileColor: accent.withValues(alpha: 0.08),
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: const Text('⭐', style: TextStyle(fontSize: 22)),
            title: const Text('Mes produits personnalisés', style: TextStyle(fontWeight: FontWeight.w800)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (persoSelected > 0)
                Chip(
                  label: Text('$persoSelected ✓', style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: accent.withValues(alpha: 0.18),
                  side: BorderSide(color: accent.withValues(alpha: 0.5)),
                ),
              const SizedBox(width: 4),
              Text('$persoCount', style: const TextStyle(color: Colors.grey, fontSize: 12)),
              const Icon(Icons.chevron_right),
            ]),
            onTap: () {
              SoundService.instance.playUi('click');
              setState(() {
                _open = null;
                _showPerso = true;
              });
            },
          );
        }
        final c = productCatalog[hasShop ? i - 1 : i];
        return ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          leading: Text(c.emoji, style: const TextStyle(fontSize: 22)),
          title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (_selected.any((p) => c.products.contains(p)))
              Chip(
                label: Text('${_selected.where((p) => c.products.contains(p)).length} ✓', style: const TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
                backgroundColor: accent.withValues(alpha: 0.18),
                side: BorderSide(color: accent.withValues(alpha: 0.5)),
              ),
            const SizedBox(width: 4),
            Text('${c.products.length}', style: TextStyle(color: Colors.grey, fontSize: 12)),
            const Icon(Icons.chevron_right),
          ]),
          onTap: () {
            SoundService.instance.playUi('click');
            setState(() {
              _showPerso = false;
              _open = c;
            });
          },
        );
      },
    );
  }

  /// Page « Mes produits personnalisés » : puces à bascule émoji+couleur + ajout/édition/suppression.
  Widget _persoPage(bool dark, Color accent) {
    final shop = _shop;
    // sans magasin choisi, pas de produits perso possibles
    if (shop == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Choisissez d’abord un magasin dans l’éditeur pour créer des produits personnalisés ⭐', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
        ),
      );
    }
    final products = shop.customProducts;
    return ListView(
      children: [
        for (final p in products)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: GestureDetector(
              // appui long = menu Modifier / Supprimer du produit perso
              onLongPress: () {
                SoundService.instance.playUi('pickup');
                showModalBottomSheet<void>(
                  context: context,
                  builder: (mctx) => SafeArea(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      ListTile(
                        leading: const Icon(Icons.edit_outlined),
                        title: Text('Modifier « ${p.name} »'),
                        onTap: () {
                          Navigator.pop(mctx);
                          _showCustomProductForm(existing: p);
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                        title: const Text('Supprimer', style: TextStyle(color: Colors.redAccent)),
                        onTap: () async {
                          Navigator.pop(mctx);
                          await widget.store.removeCustomProduct(widget.shopId!, p.id); // page perso = magasin renseigné
                          setState(() => _selected.remove(p.name));
                        },
                      ),
                    ],
                  ),
                ),
              );
              },
              child: FilterChip(
                label: Text('${p.emoji != null ? '${p.emoji} ' : ''}${p.name}', style: const TextStyle(fontSize: 12)),
                selected: _selected.contains(p.name),
                selectedColor: (p.color != null ? Color(p.color!) : accent).withValues(alpha: 0.30),
                checkmarkColor: p.color != null ? Color(p.color!) : accent,
                side: BorderSide(color: _selected.contains(p.name)
                    ? (p.color != null ? Color(p.color!) : accent)
                    : (dark ? Colors.white24 : Colors.black26)),
                onSelected: (v) {
                  SoundService.instance.playUi(v ? 'confirm' : 'click');
                  setState(() {
                    if (v) {
                      _selected.add(p.name);
                    } else {
                      _selected.remove(p.name);
                    }
                  });
                },
              ),
            ),
          ),
        ListTile(
          dense: true,
          leading: const Icon(Icons.add_circle_outline),
          title: const Text('Ajouter un produit personnalisé…', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('nom + émoji + pastille de couleur au choix'),
          onTap: () {
            SoundService.instance.playUi('click');
            _showCustomProductForm();
          },
        ),
        if (products.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Aucun produit perso pour l’instant — ajoutez ici vos produits avec leur émoji et leur couleur.', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ),
      ],
    );
  }

  /// Formulaire d’ajout/édition d’un produit personnalisé (nom, émoji, couleur).
  Future<void> _showCustomProductForm({CustomProduct? existing}) async {
    final name = TextEditingController(text: existing?.name ?? '');
    String? emoji = existing?.emoji;
    int? color = existing?.color;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Nouveau produit perso' : 'Modifier « ${existing.name} »', style: const TextStyle(fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nom du produit', border: OutlineInputBorder()),
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: Text(emoji ?? '😀', style: const TextStyle(fontSize: 18)),
                    label: const Text('Émoji'),
                    onPressed: () async {
                      final em = await showEmojiPicker(ctx, initial: emoji);
                      if (em != null) setState(() => emoji = em);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: Icon(Icons.color_lens, color: color != null ? Color(color!) : null),
                  label: const Text('Couleur'),
                  onPressed: () async {
                    final c = await showColorPickerDialog(ctx, initial: color ?? 0xFF607D8B);
                    if (c != null) setState(() => color = c);
                  },
                ),
              ]),
              const SizedBox(height: 6),
              Wrap(spacing: 6, children: [
                for (final c in const [0xFFE53935, 0xFFFB8C00, 0xFFFDD835, 0xFF43A047, 0xFF1E88E5, 0xFF8E24AA, 0xFF6D4C41, 0xFF90A4AE])
                  GestureDetector(
                    onTap: () => setState(() => color = c),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: color == c ? Border.all(color: Colors.black, width: 2) : null,
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(existing == null ? 'Ajouter' : 'Enregistrer'),
            ),
          ],
        ),
      ),
    );
    // le formulaire n’est atteignable que depuis la page perso, donc shopId est renseigné ici
    final shopId = widget.shopId;
    if (ok == true && name.text.trim().isNotEmpty && shopId != null) {
      SoundService.instance.playUi('confirm');
      if (existing == null) {
        await widget.store.addCustomProduct(shopId, name.text, emoji: emoji, color: color);
      } else {
        await widget.store.updateCustomProduct(
          shopId,
          existing.copyWith(name: name.text.trim(), emoji: emoji, color: color),
        );
      }
      setState(() {});
    }
  }

  /// Page 2 : les produits de la rubrique ouverte, en puces à bascule.
  Widget _produitsPage(bool dark, Color accent) {
    final c = _open!;
    return SingleChildScrollView(
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final p in c.products)
            FilterChip(
              label: Text(p, style: const TextStyle(fontSize: 12)),
              selected: _selected.contains(p),
              selectedColor: accent.withValues(alpha: 0.30),
              checkmarkColor: accent,
              side: BorderSide(color: _selected.contains(p) ? accent : (dark ? Colors.white24 : Colors.black26)),
              onSelected: (v) {
                SoundService.instance.playUi(v ? 'confirm' : 'click');
                setState(() {
                  if (v) {
                    _selected.add(p);
                  } else {
                    _selected.remove(p);
                  }
                });
              },
            ),
        ],
      ),
    );
  }
}

/// ============================================================================
/// Fiche détail « zoom » d'un bloc, ouverte au TAP simple (façon Aviniti /
/// Structured) : grand emoji + titre, pastilles d'infos (catégorie, horaires,
/// rappel, priorité, magasin, récurrence…), note, checklist de sous-tâches
/// interactive, et boutons Modifier / Supprimer / Fermer.
/// DOUBLE-TAP sur la fiche = dézoom (ferme la fiche).
/// L'appui long, lui, ouvre directement l'éditeur (voir _EventBlock / tuiles).
/// ============================================================================
Future<void> showEventDetailSheet(
  BuildContext context,
  PlannerStore store,
  PlannerEvent event, {
  void Function()? onEdit,
}) {
  SoundService.instance.playUi('pickup'); // son d'ouverture du zoom
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _EventDetailSheet(store: store, eventId: event.id, onEdit: onEdit),
  );
}

class _EventDetailSheet extends StatelessWidget {
  const _EventDetailSheet({required this.store, required this.eventId, this.onEdit});
  final PlannerStore store;
  final String eventId;
  final void Function()? onEdit;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final e = store.events.where((x) => x.id == eventId).firstOrNull;
        if (e == null) {
          // événement supprimé entre-temps : on ferme la fiche proprement
          WidgetsBinding.instance.addPostFrameCallback((_) { if (context.mounted) Navigator.of(context).pop(); });
          return const SizedBox.shrink();
        }
        final s = store.settings;
        final cat = store.categoryOf(e);
        final shop = store.shopOf(e.shopId);
        final color = e.customColor != null ? Color(e.customColor!) : (cat != null ? Color(cat.color) : const Color(0xFF90A4AE));
        final dark = Theme.of(context).brightness == Brightness.dark;
        final dayLabel = DateFormat('EEEE d MMM', 'fr').format(e.date);
        final timeLabel = e.startMinutes == null
            ? 'Tâche (hors planning)'
            : '${fmtTime(context, e.startMinutes!, s.use24h)}${e.endMinutes != null ? ' – ${fmtTime(context, e.endMinutes!, s.use24h)}' : ''}';
        final recLabel = switch (e.recurrence.freq) {
          RecurrenceFreq.none => null,
          RecurrenceFreq.daily => '🔁 Tous les jours',
          RecurrenceFreq.weekly => '🔁 Chaque semaine',
          RecurrenceFreq.monthly => '🔁 Chaque mois',
          RecurrenceFreq.yearly => '🔁 Chaque année',
        };
        final ownerLabel = e.owner == 'invite' ? '👤 ${s.profileNameInvite}' : '👤 ${profileMoiLabel(s)}';

        return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ---- grand titre + emoji (la partie « zoom ») ----
                    // double-tap sur l'en-tête = dézoom (ferme la fiche), sans
                    // avaler les taps des cases à cocher en dessous
                    GestureDetector(
                      onDoubleTap: () {
                        SoundService.instance.playUi('drop'); // dézoom = son de dépose
                        Navigator.of(context).pop();
                      },
                      child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (e.emoji != null)
                          Text(e.emoji!, style: const TextStyle(fontSize: 40)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${e.carried ? '↷ ' : ''}${e.title}',
                            style: TextStyle(
                              fontSize: 24 * s.fontScale,
                              fontWeight: FontWeight.w800,
                              decoration: e.done ? TextDecoration.lineThrough : null,
                              color: e.done ? Colors.grey : null,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Fermer (double-tap sur le titre aussi)',
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    // ---- pastilles d'infos ----
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _infoChip(context, Icons.calendar_today, dayLabel, color: color),
                        _infoChip(context, Icons.schedule, timeLabel),
                        if (cat != null)
                          _infoChip(context, Icons.label_outline, cat.name, color: Color(cat.color)),
                        if (e.reminderMinutes != null)
                          _infoChip(context, Icons.notifications_active, 'Rappel ${formatReminder(e.reminderMinutes)} avant'),
                        if (e.priority > 0)
                          _infoChip(context, e.priority >= 2 ? Icons.star : Icons.star_outline,
                              e.priority >= 2 ? 'Priorité haute' : 'Priorité basse',
                              color: const Color(0xFFFFB300)),
                        if (shop != null) _infoChip(context, Icons.storefront, shop.name, color: Color(shop.color)),
                        if (recLabel != null) _infoChip(context, Icons.repeat, recLabel),
                        _infoChip(context, Icons.person_outline, ownerLabel),
                        if (e.isTask)
                          _infoChip(context, e.done ? Icons.check_box : Icons.check_box_outline_blank, e.done ? 'Fait ✓' : 'À faire'),
                      ],
                    ),
                    // ---- note ----
                    if (e.note.trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Note', style: TextStyle(fontWeight: FontWeight.w700, color: dark ? Colors.white70 : Colors.black54)),
                      const SizedBox(height: 4),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: dark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(e.note, style: const TextStyle(fontSize: 14)),
                      ),
                    ],
                    // ---- checklist interactive des sous-tâches ----
                    if (e.subtasks.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('☑ Sous-tâches ${e.subtaskProgress.$1}/${e.subtaskProgress.$2}',
                          style: TextStyle(fontWeight: FontWeight.w700, color: dark ? Colors.white70 : Colors.black54)),
                      const SizedBox(height: 2),
                      ...e.subtasks.map((st) => CheckboxListTile(
                            value: st.done,
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              st.text,
                              style: TextStyle(decoration: st.done ? TextDecoration.lineThrough : null, color: st.done ? Colors.grey : null),
                            ),
                            onChanged: (v) async {
                              SoundService.instance.playUi(v == true ? 'confirm' : 'click');
                              final updated = [for (final x in e.subtasks) x.id == st.id ? x.copyWith(done: v ?? false) : x];
                              await store.updateEvent(e.copyWith(subtasks: updated));
                            },
                          )),
                    ],
                    const SizedBox(height: 14),
                    // ---- actions ----
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Modifier'),
                            onPressed: () {
                              SoundService.instance.playUi('click');
                              Navigator.of(context).pop();
                              onEdit?.call();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          tooltip: 'Supprimer',
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () async {
                            SoundService.instance.playUi('drop'); // suppression = son de dépose
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (dctx) => AlertDialog(
                                title: Text('Supprimer « ${e.title} » ?'),
                                content: const Text('Le bloc sera retiré du planning (récurrence comprise).'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(dctx, false), child: const Text('Annuler')),
                                  FilledButton(onPressed: () => Navigator.pop(dctx, true), child: const Text('Supprimer')),
                                ],
                              ),
                            );
                            if (ok == true) {
                              if (context.mounted) Navigator.of(context).pop();
                              await store.removeEvent(e.id);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: const Text('Supprimé'),
                                    duration: const Duration(seconds: 3),
                                    action: SnackBarAction(label: 'Annuler', onPressed: () => store.undoRemove()),
                                  ),
                                );
                              }
                            }
                          },
                        ),
                        const SizedBox(width: 4),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Fermer'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        );
      },
    );
  }

  Widget _infoChip(BuildContext context, IconData icon, String label, {Color? color}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Chip(
      avatar: Icon(icon, size: 15, color: color ?? (dark ? Colors.white70 : Colors.black54)),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      visualDensity: VisualDensity.compact,
      backgroundColor: color?.withValues(alpha: 0.12) ?? (dark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06)),
      side: BorderSide(color: color?.withValues(alpha: 0.4) ?? Colors.transparent),
    );
  }
}
