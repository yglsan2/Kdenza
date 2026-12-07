import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../emojis.dart';
import '../models.dart';
import '../sounds.dart';
import '../store.dart';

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
                  const Icon(Icons.notifications_active_outlined, size: 11, color: Colors.black45),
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
