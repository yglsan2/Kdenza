import '../palette.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter, HapticFeedback, Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';

import '../emojis.dart';
import '../products_catalog.dart';
import '../product_suggestions.dart';
import '../models.dart';
import '../sounds.dart';
import '../meeting_note.dart';
import '../store.dart';
import '../integrations/links.dart';
import '../safe.dart';
import '../log.dart';
import 'color_picker.dart';
import '../i18n.dart';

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

/// ============================================================================
/// Détecteur de swipe horizontal **robuste sur téléphone**.
///
/// Pourquoi pas [GestureDetector.onHorizontalDragEnd] : sur un vrai écran
/// tactile, les widgets enfants (grille scrollable, cases horaires, blocs
/// draggables verticalement) entrent dans l'arène de gestes et volent les
/// swipes légèrement diagonaux → le swipe "ne marche pas". Ici, le [Listener]
/// reçoit les événements pointeur **bruts**, hors arène : aucun enfant ne peut
/// intercepter. Les taps des enfants continuent de fonctionner normalement
/// (un Listener ne consomme jamais les événements).
///
/// Sémantique (identique dans toutes les vues, façon planner visuel / agenda
/// classique) :
/// - doigt vers la **gauche** (droite→gauche) → onSwipe(+1) = élément **suivant**
/// - doigt vers la **droite** (gauche→droite) → onSwipe(-1) = élément **précédent**
/// ============================================================================
class SwipePager extends StatefulWidget {
  const SwipePager({super.key, required this.child, required this.enabled, required this.onSwipe});

  final Widget child;

  /// true = swipes actifs (réglage « Gestes swipe » des options).
  final bool enabled;

  /// +1 = suivant (swipe droite→gauche), -1 = précédent (gauche→droite).
  final void Function(int direction) onSwipe;

  @override
  State<SwipePager> createState() => _SwipePagerState();
}

class _SwipePagerState extends State<SwipePager> {
  Offset? _start;
  Offset? _last; // dernière position connue (pour estimer la vitesse)
  Duration? _lastTime;

  void _decide(PointerEvent e) {
    final start = _start, last = _last, t0 = _lastTime;
    _start = null;
    _last = null;
    _lastTime = null;
    if (!widget.enabled || start == null) return;
    // Pattern 4 blocs : une erreur du son/haptique/callback est loguée et absorbée,
    // elle ne doit jamais empêcher la navigation au swipe.
    try {
      final dx = e.position.dx - start.dx;
      // vitesse horizontale estimée sur le dernier segment (px/s) — PointerUpEvent
      // n'expose pas toujours `velocity` selon les versions de Flutter
      double vx = 0;
      if (last != null && t0 != null) {
        final dt = e.timeStamp - t0;
        if (dt.inMilliseconds > 0) vx = (e.position.dx - last.dx) / dt.inMilliseconds * 1000;
      }
      // décision sur la vitesse, avec repli sur la distance parcourue (seuil 40 px :
      // un swipe court mais net est validé, plus besoin de « s'y reprendre à plusieurs fois »)
      if (vx < -180 || (vx.abs() <= 180 && dx < -40)) {
        HapticFeedback.lightImpact(); // retour tactile discret
        SoundService.instance.playUi('swipe'); // son de glissé
        widget.onSwipe(1); // droite → gauche = SUIVANT
      } else if (vx > 180 || (vx.abs() <= 180 && dx > 40)) {
        HapticFeedback.lightImpact();
        SoundService.instance.playUi('swipe');
        widget.onSwipe(-1); // gauche → droite = PRÉCÉDENT
      }
    } on Exception catch (e) {
      log.warn('SwipePager._decide: exception ignorée (swipe sans effet)', e);
    } catch (e, st) {
      log.error('SwipePager._decide', e, st);
    } finally {
      // état de drag déjà nettoyé en tête de méthode ; bloc présent pour la symétrie 4 blocs
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        _start = e.position;
        _last = e.position;
        _lastTime = e.timeStamp;
      },
      onPointerMove: (e) {
        _last = e.position;
        _lastTime = e.timeStamp;
      },
      onPointerUp: _decide,
      onPointerCancel: (_) {
        _start = null;
        _last = null;
        _lastTime = null;
      },
      child: widget.child,
    );
  }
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

/// Formatage d'une heure en minutes, testable sans contexte.
/// 12 h : minuit (0 h / 24 h) -> 12:00 AM, midi -> 12:00 PM.
String fmtMinutes(int minutes, bool use24h) {
  final h = (minutes ~/ 60) % 24; // h=24 (minuit) -> 0, sinon "12:00 PM" affiché à minuit
  final m = minutes % 60;
  if (use24h) return '${(minutes ~/ 60).toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  final h12 = ((h + 11) % 12) + 1;
  final suffix = h < 12 ? 'AM' : 'PM';
  return '$h12:${m.toString().padLeft(2, '0')} $suffix';
}

String fmtTime(BuildContext context, int minutes, bool use24h) => fmtMinutes(minutes, use24h);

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
                        '${event.carried ? '↷ ' : ''}${event.emoji != null ? '${event.emoji} ' : ''}${T(event.title)}',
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
                          '${fmtTime(context, event.startMinutes!, s.use24hEffective)}${event.endMinutes != null ? ' – ${fmtTime(context, event.endMinutes!, s.use24hEffective)}' : ''}',
                          style: TextStyle(fontSize: 10.5 * s.fontScale * zoom, color: Colors.black54),
                        ),
                      // progression de la checklist : ex. « ☑ 2/4 »
                      if (event.subtasks.isNotEmpty)
                        Text(
                          '☑ ${event.subtaskProgress.$1}/${event.subtaskProgress.$2}${T(' sous-tâches')}',
                          style: TextStyle(fontSize: 10 * s.fontScale * zoom, color: Colors.black54),
                        ),
                    ],
                  ),
                ),
                if (!event.recurrence.isNone)
                  const Icon(Icons.repeat, size: 11, color: Colors.black45),
                // 📎 au moins une pièce jointe (photo / image / fichier)
                if (event.attachments.isNotEmpty)
                  Tooltip(
                    message: '${event.attachments.length}${T(' pièce(s) jointe(s) — voir dans la fiche (tap)')}',
                    child: const Icon(Icons.attach_file, size: 11, color: Colors.black45),
                  ),
                if (event.reminderMinutes != null)
                  Tooltip(
                    message: 'Rappel ${formatReminder(event.reminderMinutes)}${T(' avant le début')}',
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
              title: Text('${T('Éditer « ')}${T(event.title)} »'),
              onTap: () { Navigator.pop(ctx); onTap?.call(); },
            ),
            // découper une grosse tâche en sous-blocs répartis sur la semaine
            ListTile(
              leading: const Icon(Icons.call_split),
              title:  Text(T('Découper en sous-blocs…')),
              onTap: () async {
                Navigator.pop(ctx);
                final count = TextEditingController(text: '3');
                final mins = TextEditingController(text: '45');
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (dctx) => AlertDialog(
                    title: Text('${T('Découper « ')}${T(event.title)} »'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(controller: count, decoration:  InputDecoration(labelText: T('Nombre de blocs')), keyboardType: TextInputType.number),
                        TextField(controller: mins, decoration:  InputDecoration(labelText: T('Durée de chaque bloc (min)')), keyboardType: TextInputType.number),
                      ],
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(dctx, false), child:  Text(T('Annuler'))),
                      FilledButton(onPressed: () => Navigator.pop(dctx, true), child:  Text(T('Découper'))),
                    ],
                  ),
                );
                if (ok == true) {
                  final n = int.tryParse(count.text) ?? 3;
                  final m = int.tryParse(mins.text) ?? 45;
                  final created = await store.splitTaskIntoBlocks(event.title, n.clamp(2, 10), m.clamp(15, 240));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${created.length}${T(' bloc(s) créé(s) sur les prochains jours ✓')}'), duration: const Duration(seconds: 2)),
                    );
                  }
                }
              },
            ),
            if (event.isTask) ...[
              ListTile(
                leading: Icon(event.done ? Icons.check_box_outline_blank : Icons.check_box_outlined),
                title: Text(event.done ? T('Marquer non fait') : T('Marquer fait')),
                onTap: () { Navigator.pop(ctx); store.toggleDone(event.id); },
              ),
              ListTile(
                leading: const Icon(Icons.skip_next_outlined),
                title:  Text(T('Reporter à demain')),
                onTap: () async {
                  Navigator.pop(ctx);
                  await store.deferToTomorrow(event.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                       SnackBar(content: Text(T('Tâche reportée à demain ↷')), duration: Duration(seconds: 2)),
                    );
                  }
                },
              ),
            ],
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
              title:  Text(T('Supprimer'), style: TextStyle(color: Colors.redAccent)),
              onTap: () async {
                Navigator.pop(ctx);
                await store.removeEvent(event.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content:  Text(T('Supprimé')),
                      duration: const Duration(seconds: 3),
                      action: SnackBarAction(
                        label: T('Annuler'),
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
  String _cat = 'Récents'; // sentinelle BRUTE (clé), traduite seulement à l'affichage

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
               Expanded(child: Text(T('Choisir un emoji'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              IconButton(
                tooltip: T('Fermer le sélecteur d’emoji'),
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]),
            const SizedBox(height: 8),
            // recherche par mots-clés (ex. « lait », « sport », « cadeau »)
            TextField(
              controller: _search,
              autofocus: true,
              decoration:  InputDecoration(
                hintText: T('Rechercher… (ex. lait, sport, cadeau, anniversaire)'),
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
                          label: Text(T(c), style: const TextStyle(fontSize: 12)),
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
                  shown.isEmpty ? '${T('Aucun emoji pour « ')}$query »' : '${shown.length}${T(' résultat(s) pour « ')}$query »',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
            const SizedBox(height: 6),
            // grande grille scrollable (hauteur bornée, le reste défile)
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.42,
              child: shown.isEmpty
                  ?  Center(child: Text(T('Aucun résultat — essayez un autre mot-clé'), style: TextStyle(color: Colors.grey)))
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
      title:  Row(children: [
        Icon(Icons.notifications_active_outlined, size: 20),
        SizedBox(width: 8),
        Text(T('Rappel avant le début')),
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
                    label: Text(p == null ? T('Aucun') : formatReminder(p)),
                    selected: (p == null && _total == 0) || p == _total,
                    onSelected: (_) => _set(p == null ? 0 : p ~/ 1440, p == null ? 0 : (p % 1440) ~/ 60, p == null ? 0 : p % 60),
                  ),
              ],
            ),
            const SizedBox(height: 12),
             Text(T('Personnalisé :'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _stepper(T('Jours'), _j, (v) => _set(v, _h, _m)),
                _stepper(T('Heures'), _h, (v) => _set(_j, v, _m)),
                _stepper(T('Minutes'), _m, (v) => _set(_j, _h, v)),
              ],
            ),
            const SizedBox(height: 8),
            // saisie libre façon calendrier classique : taper directement le délai total en minutes
            TextField(
              controller: _totalCtrl,
              focusNode: _totalFocus,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration:  InputDecoration(
                labelText: T('… ou taper le délai total en minutes'),
                hintText: T('ex. 95 = 1 h 35'),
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
                _total == 0 ? T('Aucun rappel') : '${T('Rappel ')}${formatReminder(_total)}${T(' avant')}',
                style: TextStyle(fontWeight: FontWeight.w800, color: currentAccent()),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(null), child:  Text(T('Annuler'))),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_total), // 0 = « Aucun rappel »
          child:  Text(T('OK')),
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
    _manualCtrl.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  /// Magasin relu à jour depuis le store (jamais d’objet périmé).
  ShopStore? get _shop => widget.store.shopOf(widget.shopId);

  /// Métadonnées (émoji/couleur/rubrique) d'un produit personnalisé (magasin ou global).
  CustomProduct? _metaOf(String name) {
    for (final p in widget.store.userProducts) {
      if (p.name == name) return p;
    }
    final shop = _shop;
    if (shop != null) {
      for (final p in shop.customProducts) {
        if (p.name == name) return p;
      }
    }
    return null;
  }

  /// Tous les produits perso visibles ici : globaux (mémorisés) + ceux du magasin.
  List<CustomProduct> get _allPerso => [...widget.store.userProducts, if (_shop != null) ..._shop!.customProducts];

  /// true si le produit perso appartient au magasin (sinon : produit global mémorisé).
  bool _isShopProduct(CustomProduct p) => _shop?.customProducts.any((c) => c.id == p.id) ?? false;

  /// Saisies libres (produits écrits à la main, hors catalogue).
  final _manualCtrl = TextEditingController();
  final Set<String> _manual = {};

  /// Ajoute une saisie libre à la sélection ET la mémorise comme produit perso global
  /// (émoji extrait, rubrique devinée, couleur = celle du magasin si choisi) : elle
  /// réapparaîtra dans « ⭐ Mes produits » et dans sa rubrique aux prochaines fois.
  void _addManual() {
    final t = _manualCtrl.text.trim();
    if (t.isEmpty) return;
    SoundService.instance.playUi('confirm');
    // émoji en tête → champ emoji, le reste = nom du produit
    String? emoji;
    var name = t;
    final em = RegExp(r'^\s*(\p{Emoji}(?:\p{Emoji_Modifier}|\uFE0F|\u200D\p{Emoji})*)', unicode: true).firstMatch(t);
    if (em != null) {
      emoji = em.group(1);
      name = t.substring(em.end).trim();
    }
    if (name.isNotEmpty) {
      _memorize(name, emoji: emoji, color: _shop?.color, category: guessProductCategory(name));
    }
    setState(() {
      _manual.add(t);
      _selected.add(t);
      _manualCtrl.clear();
    });
  }

  Future<void> _memorize(String name, {String? emoji, int? color, String? category}) async {
    final before = widget.store.userProducts.length;
    await widget.store.addUserProduct(name, emoji: emoji, color: color, category: category);
    if (widget.store.userProducts.length > before && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('💾 « $name${T(' » mémorisé dans « ⭐ Mes produits »')}'),
        duration: const Duration(seconds: 2),
      ));
    }
  }

  Future<void> _addSelection(BuildContext ctx) async {
    if (_selected.isEmpty) return;
    SoundService.instance.playUi('confirm');
    final items = _selected.toList()..sort();
    for (final p in items) {
      final meta = _metaOf(p);
      // saisie libre : un émoji en début de texte devient l’emoji de l’élément
      String? emoji = meta?.emoji;
      var text = p;
      if (emoji == null) {
        final em = RegExp(r'^\s*(\p{Emoji}(?:\p{Emoji_Modifier}|\uFE0F|\u200D\p{Emoji})*)', unicode: true).firstMatch(text);
        if (em != null) {
          emoji = em.group(1);
          text = text.substring(em.end).trim();
        }
      }
      await widget.store.addInboxItem(text, shopId: widget.shopId, emoji: emoji, color: meta?.color);
    }
    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
        content: Text('${items.length}${T(' produit(s) ajouté(s) à la boîte de réception')}${_shop != null ? ' (${_shop!.name})' : ''}'),
        duration: const Duration(seconds: 2),
      ));
    }
    setState(() {
      _selected.clear();
      _manual.clear();
    });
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
                    ? (_shop == null ? T('Produits habituels (sans magasin)') : 'Produits habituels — ${_shop!.name}')
                    : '${_open!.emoji} ${_open!.name}',
            style: const TextStyle(fontSize: 16),
          ),
        ),
        if (_showPerso || _open != null)
          IconButton(
            tooltip: T('Retour aux rubriques'),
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
            label:  Text(T('Tout désélectionner')),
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
        TextButton(onPressed: () => Navigator.of(context).pop(), child:  Text(T('Fermer'))),
      ],
    );
  }

  /// Page 1 : saisie libre + liste des rubriques du catalogue + « Mes produits personnalisés ».
  Widget _rubriquesPage(bool dark, Color accent) {
    // la tuile « Mes produits personnalisés » est TOUJOURS là (globaux + magasin)
    final persoCount = _allPerso.length;
    final persoSelected = _selected.where((p) => _allPerso.any((c) => c.name == p)).length;
    return Column(
      children: [
        // ---- saisie libre : écrire son propre produit (émoji facultatif en tête) ----
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _manualCtrl,
                decoration:  InputDecoration(
                  hintText: T('✍️ Écrire un produit… (émoji facultatif en tête)'),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addManual(),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              tooltip: T('Ajouter ce produit à la sélection'),
              icon: const Icon(Icons.add),
              onPressed: _addManual,
            ),
          ]),
        ),
        // les saisies libres en attente, retirables une par une
        if (_manual.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final m in _manual)
                  Chip(
                    label: Text(m, style: const TextStyle(fontSize: 12)),
                    deleteIcon: const Icon(Icons.close, size: 14),
                    onDeleted: () => setState(() {
                      _manual.remove(m);
                      _selected.remove(m);
                    }),
                    backgroundColor: accent.withValues(alpha: 0.15),
                    side: BorderSide(color: accent.withValues(alpha: 0.5)),
                  ),
              ],
            ),
          ),
        Expanded(
          child: ListView.separated(
      // la tuile « Mes produits personnalisés » occupe toujours la première ligne
      itemCount: productCatalog.length + 1,
      separatorBuilder: (_, _) => Divider(height: 1, color: dark ? Colors.white12 : Colors.black12),
      itemBuilder: (context, i) {
        // première tuile : les produits personnalisés (globaux + magasin)
        if (i == 0) {
          return ListTile(
            dense: true,
            tileColor: accent.withValues(alpha: 0.08),
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: const Text('⭐', style: TextStyle(fontSize: 22)),
            title:  Text(T('Mes produits personnalisés'), style: TextStyle(fontWeight: FontWeight.w800)),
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
        final c = productCatalog[i - 1];
        return ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          leading: Text(c.emoji, style: const TextStyle(fontSize: 22)),
          title: Text(T(c.name), style: const TextStyle(fontWeight: FontWeight.w700)),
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
          ),
        ),
      ],
    );
  }

  /// Page « Mes produits personnalisés » : produits perso globaux (mémorisés) + ceux du
  /// magasin, en puces à bascule émoji+couleur + ajout/édition/suppression.
  Widget _persoPage(bool dark, Color accent) {
    final products = _allPerso;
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
                        title: Text('${T('Modifier « ')}${p.name} »'),
                        onTap: () {
                          Navigator.pop(mctx);
                          _showCustomProductForm(existing: p, toShop: _isShopProduct(p));
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                        title:  Text(T('Supprimer'), style: TextStyle(color: Colors.redAccent)),
                        onTap: () async {
                          Navigator.pop(mctx);
                          if (_isShopProduct(p)) {
                            await widget.store.removeCustomProduct(widget.shopId!, p.id);
                          } else {
                            await widget.store.removeUserProduct(p.id);
                          }
                          setState(() => _selected.remove(p.name));
                        },
                      ),
                    ],
                  ),
                ),
              );
              },
              child: FilterChip(
                label: Text('${p.emoji != null ? '${p.emoji} ' : ''}${T(p.name)}', style: const TextStyle(fontSize: 12)),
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
          title: Text(_shop == null ? T('Ajouter un produit personnalisé…') : '${T('Ajouter un produit perso à « ')}${_shop!.name} »…', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle:  Text(T('nom + émoji + pastille de couleur + rubrique au choix')),
          onTap: () {
            SoundService.instance.playUi('click');
            _showCustomProductForm(toShop: _shop != null);
          },
        ),
        if (products.isEmpty)
           Padding(
            padding: EdgeInsets.all(12),
            child: Text(T('Aucun produit perso pour l’instant — ajoutez ici vos produits avec leur émoji et leur couleur.'), style: TextStyle(color: Colors.grey, fontSize: 12)),
          ),
      ],
    );
  }

  /// Formulaire d’ajout/édition d’un produit personnalisé (nom, émoji, couleur, rubrique).
  /// [toShop] = produit rattaché au magasin choisi (sinon : produit global mémorisé).
  Future<void> _showCustomProductForm({CustomProduct? existing, bool toShop = false}) async {
    final name = TextEditingController(text: T(existing?.name ?? ''));
    String? emoji = existing?.emoji;
    int? color = existing?.color;
    String? category = existing?.category ?? (name.text.isNotEmpty ? guessProductCategory(name.text) : null);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? T('Nouveau produit perso') : 'Modifier « ${existing.name} »', style: const TextStyle(fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration:  InputDecoration(labelText: T('Nom du produit'), border: OutlineInputBorder()),
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: Text(emoji ?? '😀', style: const TextStyle(fontSize: 18)),
                    label:  Text(T('Émoji')),
                    onPressed: () async {
                      final em = await showEmojiPicker(ctx, initial: emoji);
                      if (em != null) setState(() => emoji = em);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: Icon(Icons.color_lens, color: color != null ? Color(color!) : null),
                  label:  Text(T('Couleur')),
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
              const SizedBox(height: 10),
              // rubrique du produit (pour le retrouver dans le bon rayon du catalogue)
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration:  InputDecoration(labelText: T('Rubrique'), isDense: true, border: OutlineInputBorder()),
                items: [
                  for (final c in productCatalog)
                    DropdownMenuItem<String>(value: c.name, child: Text('${c.emoji} ${T(c.name)}')),
                ],
                onChanged: (v) => setState(() => category = v),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child:  Text(T('Annuler'))),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(existing == null ? T('Ajouter') : T('Enregistrer')),
            ),
          ],
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      SoundService.instance.playUi('confirm');
      final clean = canonicalFr(name.text.trim()); // nom saisi dans la langue active → clé FR
      // le produit est reconstruit via les appels au store ci-dessous
      // (addCustomProduct / addUserProduct / update*), pas besoin d'objet local
      if (existing == null) {
        if (toShop && widget.shopId != null) {
          await widget.store.addCustomProduct(widget.shopId!, clean, emoji: emoji, color: color);
          // on renseigne aussi la rubrique côté magasin
          final shop = _shop;
          final added = shop?.customProducts.where((p) => p.name == clean).firstOrNull;
          if (added != null && category != null) {
            await widget.store.updateCustomProduct(widget.shopId!, added.copyWith(category: category));
          }
        } else {
          await widget.store.addUserProduct(clean, emoji: emoji, color: color, category: category);
        }
      } else if (toShop && widget.shopId != null) {
        await widget.store.updateCustomProduct(widget.shopId!, existing.copyWith(name: clean, emoji: emoji, color: color, category: category));
      } else {
        await widget.store.updateUserProduct(existing.copyWith(name: clean, emoji: emoji, color: color, category: category));
      }
      setState(() {});
    }
  }

  /// Page 2 : les produits de la rubrique ouverte, en puces à bascule.
  Widget _produitsPage(bool dark, Color accent) {
    final c = _open!;
    // produits perso mémorisés classés dans cette rubrique (en plus du catalogue)
    final perso = [for (final p in _allPerso) if (p.category == c.name) p];
    return SingleChildScrollView(
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final p in c.products)
            FilterChip(
              label: Text(T(p), style: const TextStyle(fontSize: 12)),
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
          // produits perso de cette rubrique : émoji + couleur perso
          for (final p in perso)
            FilterChip(
              label: Text('${p.emoji != null ? '${p.emoji} ' : ''}${T(p.name)}', style: const TextStyle(fontSize: 12)),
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
        ],
      ),
    );
  }
}

/// ============================================================================
/// Fiche détail « zoom » d'un bloc, ouverte au TAP simple (par défaut /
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
        final dayLabel = DateFormat('EEEE d MMM', gLocale).format(e.date);
        final timeLabel = e.startMinutes == null
            ? T('Tâche (hors planning)')
            : '${fmtTime(context, e.startMinutes!, s.use24hEffective)}${e.endMinutes != null ? ' – ${fmtTime(context, e.endMinutes!, s.use24hEffective)}' : ''}';
        final recLabel = switch (e.recurrence.freq) {
          RecurrenceFreq.none => null,
          RecurrenceFreq.daily => T('🔁 Tous les jours'),
          RecurrenceFreq.weekly => T('🔁 Chaque semaine'),
          RecurrenceFreq.monthly => T('🔁 Chaque mois'),
          RecurrenceFreq.yearly => T('🔁 Chaque année'),
        };
        final ownerLabel = e.owner == 'invite' ? '👤 ${T(s.profileNameInvite)}' : '👤 ${T(profileMoiLabel(s))}';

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
                            '${e.carried ? '↷ ' : ''}${T(e.title)}',
                            style: TextStyle(
                              fontSize: 24 * s.fontScale,
                              fontWeight: FontWeight.w800,
                              decoration: e.done ? TextDecoration.lineThrough : null,
                              color: e.done ? Colors.grey : null,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: T('Fermer (double-tap sur le titre aussi)'),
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
                          _infoChip(context, Icons.label_outline, T(cat.name), color: Color(cat.color)),
                        if (e.reminderMinutes != null)
                          _infoChip(context, Icons.notifications_active, '${T('Rappel ')}${formatReminder(e.reminderMinutes)}${T(' avant')}'),
                        if (e.priority > 0)
                          _infoChip(context, e.priority >= 2 ? Icons.star : Icons.star_outline,
                              e.priority >= 2 ? T('Priorité haute') : T('Priorité basse'),
                              color: const Color(0xFFFFB300)),
                        if (shop != null) _infoChip(context, Icons.storefront, T(shop.name), color: Color(shop.color)),
                        if (recLabel != null) _infoChip(context, Icons.repeat, recLabel),
                        _infoChip(context, Icons.person_outline, ownerLabel),
                        if (e.isTask)
                          _infoChip(context, e.done ? Icons.check_box : Icons.check_box_outline_blank, e.done ? 'Fait ✓' : T('À faire')),
                      ],
                    ),
                    // ---- visio : bouton « Rejoindre » si un lien Meet/Zoom/Teams est présent ----
                    Builder(builder: (ctx) {
                      final link = e.videoLink ?? videoLinkIn('${T(e.title)} ${e.note}');
                      if (link == null) return const SizedBox.shrink();
                      final info = classifyUrl(link);
                      return Padding(
                        padding: const EdgeInsets.only(top: 12),
                        // Wrap (pas Row) : sur écran étroit les 2 boutons passent à la ligne sans déborder
                        child: Wrap(spacing: 8, runSpacing: 8, children: [
                          FilledButton.icon(
                            key: const ValueKey('join_visio'),
                            icon: const Icon(Icons.videocam, size: 18),
                            label: Text('Rejoindre la visio (${info.label})'),
                            onPressed: () => Safe.runAsync('visio.join', () async {
                              await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
                            }),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('copy_visio_link'),
                            icon: const Icon(Icons.content_copy, size: 16),
                            label: Text(T('Copier le lien')),
                            onPressed: () => Safe.runAsync('visio.copy', () async {
                              await Clipboard.setData(ClipboardData(text: link));
                              if (ctx.mounted) {
                                SoundService.instance.playUi('confirm');
                                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                                  content: Text(T('Lien copié dans le presse-papiers ✓')),
                                  duration: const Duration(seconds: 2),
                                ));
                              }
                            }),
                          ),
                        ]),
                      );
                    }),
                    // ---- chrono (time tracking : temps réel cumulé par bloc) ----
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        OutlinedButton.icon(
                          key: const ValueKey('chrono_toggle'),
                          icon: Icon(store.chronoRunning(e.id) ? Icons.stop_circle_outlined : Icons.play_circle_outline, size: 18),
                          label: Text(store.chronoRunning(e.id) ? T('Arrêter le chrono') : T('Démarrer le chrono')),
                          onPressed: () {
                            SoundService.instance.playUi('click');
                            if (store.chronoRunning(e.id)) {
                              final mins = store.stopChrono(e.id);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                  content: Text('⏱ +$mins${T(' min enregistrée(s) — cumul : ')}${store.actualMinutesOf(e)}${T(' min')}'),
                                  duration: const Duration(seconds: 2),
                                ));
                              }
                            } else {
                              store.startChrono(e.id);
                            }
                          },
                        ),
                        if (store.actualMinutesOf(e) > 0)
                          Chip(
                            avatar: const Icon(Icons.timer_outlined, size: 16),
                            label: Text('${T('Temps réel cumulé : ')}${store.actualMinutesOf(e)}${T(' min')}'),
                          ),
                        // note de réunion auto + statut « occupé » copiable
                        if (store.isMeetingLike(e))
                          OutlinedButton.icon(
                            key: const ValueKey('meeting_note'),
                            icon: const Icon(Icons.note_add_outlined, size: 16),
                            label: Text(T('Note de réunion auto')),
                            onPressed: () async {
                              SoundService.instance.playUi('click');
                              final tpl = meetingNoteTemplate(e, locale: gLocale);
                              final note = e.note.trim().isEmpty ? tpl : '${e.note.trim()}\n\n$tpl';
                              // actions cochables « ☐ … » de la note → sous-tâches du bloc (dédoublonnées)
                              final subs = [...e.subtasks];
                              for (final a in extractActionItems(e.note)) {
                                if (!subs.any((s) => s.text == a)) subs.add(SubTask(id: '${e.id}-act-${subs.length}', text: a));
                              }
                              await store.updateEvent(e.copyWith(note: note, subtasks: subs));
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Note de réunion ajoutée ✓'))));
                              }
                            },
                          ),
                        OutlinedButton.icon(
                          key: const ValueKey('share_note'),
                          icon: const Icon(Icons.share, size: 16),
                          label: Text(T('Copier la note complète')),
                          onPressed: () {
                            SoundService.instance.playUi('confirm');
                            Clipboard.setData(ClipboardData(text: e.note));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Note copiée ✓ — collez-la où vous voulez'))));
                            }
                          },
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('busy_status'),
                          icon: const Icon(Icons.copy, size: 16),
                          label: Text(T('Copier le statut « occupé »')),
                          onPressed: () {
                            SoundService.instance.playUi('confirm');
                            Clipboard.setData(ClipboardData(text: busyStatusText(e)));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Statut copié ✓ — collez-le dans Slack/Teams/WhatsApp'))));
                            }
                          },
                        ),
                      ]),
                    ),
                    // ---- note ----
                    if (e.note.trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(T('Note'), style: TextStyle(fontWeight: FontWeight.w700, color: dark ? Colors.white70 : Colors.black54)),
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
                      Text('${T('☑ Sous-tâches ')}${e.subtaskProgress.$1}/${e.subtaskProgress.$2}',
                          style: TextStyle(fontWeight: FontWeight.w700, color: dark ? Colors.white70 : Colors.black54)),
                      const SizedBox(height: 2),
                      ...e.subtasks.map((st) => CheckboxListTile(
                            value: st.done,
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              T(st.text),
                              style: TextStyle(decoration: st.done ? TextDecoration.lineThrough : null, color: st.done ? Colors.grey : null),
                            ),
                            onChanged: (v) async {
                              SoundService.instance.playUi(v == true ? 'confirm' : 'click');
                              final updated = [for (final x in e.subtasks) x.id == st.id ? x.copyWith(done: v ?? false) : x];
                              await store.updateEvent(e.copyWith(subtasks: updated));
                            },
                          )),
                    ],
                    // ---- pièces jointes (photo / image / fichier) ----
                    if (e.attachments.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('${T('📎 Pièces jointes (')}${e.attachments.length})', style: TextStyle(fontWeight: FontWeight.w700, color: dark ? Colors.white70 : Colors.black54)),
                      const SizedBox(height: 2),
                      for (final a in e.attachments)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Text(_attEmoji(a), style: const TextStyle(fontSize: 20)),
                          title: Text(a.replaceAll('\\', '/').split('/').last, style: const TextStyle(fontSize: 13)),
                          trailing: const Icon(Icons.open_in_new, size: 16, color: Colors.grey),
                          onTap: () {
                            SoundService.instance.playUi('click');
                            if (_attEmoji(a) == '🖼️') {
                              // image : aperçu en grand dans une boîte de dialogue
                              showDialog<void>(
                                context: context,
                                builder: (dctx) => Dialog(
                                  child: InteractiveViewer(
                                    child: Image.file(File(a), errorBuilder: (_, _, _) =>  Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Text(T('Image illisible'), style: TextStyle(color: Colors.redAccent)),
                                    )),
                                  ),
                                ),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(a), duration: const Duration(seconds: 3)));
                            }
                          },
                        ),
                    ],
                    const SizedBox(height: 14),
                    // ---- actions contextuelles (lien, duplication) ----
                    Builder(builder: (ctx) {
                      final link = detectLink('${T(e.title)} ${e.note}');
                      final hasLink = link != null && !link.isVideo; // visio déjà géré plus haut
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (hasLink)
                            OutlinedButton.icon(
                              key: const ValueKey('detail_open_link'),
                              icon: Text(link.emoji, style: const TextStyle(fontSize: 14)),
                              label: Text('Ouvrir sur ${link.label}', style: const TextStyle(fontSize: 12)),
                              onPressed: () => Safe.runAsync('link.open', () async {
                                await launchUrl(Uri.parse(link.url), mode: LaunchMode.externalApplication);
                              }),
                            ),
                          OutlinedButton.icon(
                            key: const ValueKey('detail_duplicate'),
                            icon: const Icon(Icons.content_copy, size: 16),
                            label:  Text(T('Dupliquer (semaine prochaine)'), style: TextStyle(fontSize: 12)),
                            onPressed: () async {
                              SoundService.instance.playUi('confirm');
                              // même heure, même durée, même contenu : J+7 (pratique pour
                              // les récurrences manuelles : stand-up, point hebdo, atelier…)
                              final dup = e.copyWith(
                                id: '${e.id}-dup-${appNow().millisecondsSinceEpoch}',
                                date: e.date.add(const Duration(days: 7)),
                                done: false,
                                carried: false,
                                recurrence: const Recurrence(),
                              );
                              await store.addEvent(dup);
                              if (context.mounted) {
                                Navigator.of(context).pop();
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                  content: Text('« ${T(e.title)}${T(' » dupliqué dans 7 jours ✓')}'),
                                  duration: const Duration(seconds: 3),
                                ));
                              }
                            },
                          ),
                        ],
                      );
                    }),
                    const SizedBox(height: 10),
                    // ---- actions ----
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.edit_outlined),
                            label:  Text(T('Modifier')),
                            onPressed: () {
                              SoundService.instance.playUi('click');
                              Navigator.of(context).pop();
                              onEdit?.call();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          tooltip: T('Supprimer'),
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () async {
                            SoundService.instance.playUi('drop'); // suppression = son de dépose
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (dctx) => AlertDialog(
                                title: Text('${T('Supprimer « ')}${T(e.title)} » ?'),
                                content:  Text(T('Le bloc sera retiré du planning (récurrence comprise).')),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(dctx, false), child:  Text(T('Annuler'))),
                                  FilledButton(onPressed: () => Navigator.pop(dctx, true), child:  Text(T('Supprimer'))),
                                ],
                              ),
                            );
                            if (ok == true) {
                              if (context.mounted) Navigator.of(context).pop();
                              await store.removeEvent(e.id);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content:  Text(T('Supprimé')),
                                    duration: const Duration(seconds: 3),
                                    action: SnackBarAction(label: T('Annuler'), onPressed: () => store.undoRemove()),
                                  ),
                                );
                              }
                            }
                          },
                        ),
                        const SizedBox(width: 4),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child:  Text(T('Fermer')),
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

  /// Émoji d'une pièce jointe selon son extension (image → 🖼️, sinon 📄).
  static String _attEmoji(String path) {
    final n = path.toLowerCase();
    if (n.endsWith('.jpg') || n.endsWith('.jpeg') || n.endsWith('.png') || n.endsWith('.gif') || n.endsWith('.webp') || n.endsWith('.heic')) return '🖼️';
    return '📄';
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

/// Choix proposé quand on tape sur un créneau DÉJÀ PLEIN :
/// éditer l'activité existante, ou en créer une nouvelle (créneau partagé).
enum SlotChoice { editExisting, createNew, deleteExisting }

/// Événement qui occupe ENTIÈREMENT le créneau [minutes, minutes + snapMinutes)
/// du jour [day] (les tâches sans horaire sont ignorées).
/// Retourne null si le créneau est libre ou seulement partiellement occupé.
PlannerEvent? eventFullyCovering(DateTime day, int minutes, int snapMinutes) {
  for (final e in store.eventsOn(day)) {
    if (e.isTask || e.startMinutes == null) continue;
    final st = e.startMinutes!;
    final en = e.endMinutes ?? st;
    if (st <= minutes && en >= minutes + snapMinutes) return e;
  }
  return null;
}

/// Boîte de dialogue « créneau occupé » :
/// OUI = éditer l'activité existante · NON = créer une nouvelle activité
/// dans ce même créneau (partagé) · Annuler = ne rien faire (null).
Future<SlotChoice?> showSlotOccupiedChoice(BuildContext context, PlannerEvent existing) {
  final s = store.settings;
  final st = existing.startMinutes!;
  final en = existing.endMinutes ?? st;
  final label = '${existing.emoji != null ? '${existing.emoji} ' : ''}${T(existing.title)}';
  return showDialog<SlotChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title:  Text(T('🕒 Créneau déjà occupé')),
      content: Text(
        '« $label${T(' » occupe déjà ce créneau (')}${fmtTime(ctx, st, s.use24hEffective)}–${fmtTime(ctx, en, s.use24hEffective)}).\n\n'
        +
        T('Préférez-vous éditer cette activité, ou en créer une nouvelle dans ce même créneau (partagé) ?'),
      ),
      actions: [
        // Wrap : les boutons gardent leur taille normale (plus d'étirement en
        // hauteur sur petit écran) et restent TOUS visibles, sans scroll.
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            Tooltip(
              message: T('Éditer l’activité existante'),
              child: TextButton(
                onPressed: () => Navigator.pop(ctx, SlotChoice.editExisting),
                child: Text('${T('OUI — éditer « ')}$label »', maxLines: 1, softWrap: false),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: T('Créer une nouvelle activité dans ce créneau'),
              child: FilledButton.tonal(
                onPressed: () => Navigator.pop(ctx, SlotChoice.createNew),
                child: Text(T('NON — créer une nouvelle activité ici'), maxLines: 1, softWrap: false),
              ),
            ),
            const SizedBox(width: 8),
            // 🗑 Supprimer : à GAUCHE d'Annuler, avec un écart net pour éviter
            // le tap malencontreux, et une bulle de confirmation avant suppression.
            Tooltip(
              message: T('Supprimer définitivement cette activité'),
              child: SizedBox(
                height: 40,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  label: Text(T('Supprimer'), maxLines: 1, softWrap: false, style: const TextStyle(color: Colors.redAccent)),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: ctx,
                      builder: (c2) => AlertDialog(
                        title: Text(T('🗑️ Supprimer cette activité ?')),
                        content: Text('${T('Voulez-vous vraiment supprimer cette tâche ?')} « $label »'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c2, false), child: Text(T('Annuler'))),
                          FilledButton(onPressed: () => Navigator.pop(c2, true), child: Text(T('Supprimer'))),
                        ],
                      ),
                    );
                    if (ok == true) Navigator.pop(ctx, SlotChoice.deleteExisting);
                  },
                ),
              ),
            ),
            const SizedBox(width: 16), // écart de sécurité avant Annuler
            Tooltip(
              message: T('Ne rien faire'),
              child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text(T('ANNULER'), maxLines: 1, softWrap: false)),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Point d'entrée commun pour le tap sur un créneau (grille / timeline) :
/// si le créneau est entièrement occupé → dialogue OUI / NON / ANNULER ;
/// sinon → [onCreateNew] directement.
Future<void> handleSlotTap(
  BuildContext context, {
  required DateTime day,
  required int minutes,
  required int snapMinutes,
  required void Function(PlannerEvent existing) onEditExisting,
  required void Function() onCreateNew,
}) async {
  // Pattern 4 blocs : aucun plantage visible, tout est logué.
  try {
    final existing = eventFullyCovering(day, minutes, snapMinutes);
    if (existing == null) {
      onCreateNew();
      return;
    }
    final choice = await showSlotOccupiedChoice(context, existing);
    if (choice == SlotChoice.editExisting) {
      onEditExisting(existing);
    } else if (choice == SlotChoice.createNew) {
      onCreateNew();
    } else if (choice == SlotChoice.deleteExisting) {
      // suppression du bloc existant (déjà confirmée par la bulle 🗑️) + undo possible
      await store.removeEvent(existing.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('« ${T(existing.title)}${T(' » supprimé')}'),
          action: SnackBarAction(label: T('Annuler'), onPressed: () => store.undoRemove()),
          duration: const Duration(seconds: 5),
        ));
      }
    }
    // null = ANNULER → on ne fait rien
  } on Exception catch (e) {
    log.warn('handleSlotTap: exception ignorée', e);
  } catch (e, st) {
    log.error('handleSlotTap', e, st);
  } finally {
    // rien à nettoyer : le dialogue est fermé par Navigator.pop dans tous les cas
  }
}

/// Switch de style global : glisse de gauche à droite pour basculer
/// « Style Time Blocking » (grille à blocs) ⇄ « Style Calendrier » (agenda classique).
/// [compact] = icônes seules (en-têtes de vues) ; sinon libellés complets (menu).
class StyleSwitch extends StatelessWidget {
  const StyleSwitch({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final accent = Theme.of(context).colorScheme.primary;
    final on = s.calendarMode; // true = Style Calendrier (à droite)
    final labelOn = on ? T('Style Calendrier') : T('Style Time Blocking');
    return Tooltip(
      message: 'Switcher de style : $labelOn${T(' — glissez le switch pour passer à ')}${on ? 'Style Time Blocking' : T('Style Calendrier')}',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (compact)
          Icon(Icons.view_week, size: 14, color: on ? Colors.grey : accent)
        else
          Flexible(
            child: Text(T('Time Blocking'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(fontSize: 11, fontWeight: on ? FontWeight.w500 : FontWeight.w800, color: on ? Colors.grey : accent)),
          ),
        Switch(
          value: on,
          onChanged: (v) {
            SoundService.instance.playUi('toggle'); // son de switch
            store.updateSettings(s.copyWith(calendarMode: v));
          },
        ),
        if (compact)
          Icon(Icons.calendar_month, size: 14, color: on ? accent : Colors.grey)
        else
          Flexible(
            child: Text(T('Calendrier'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(fontSize: 11, fontWeight: on ? FontWeight.w800 : FontWeight.w500, color: on ? accent : Colors.grey)),
          ),
      ]),
    );
  }
}

/// ============================================================================
/// Switch NORMAL à 2 choix pour la vue : GAUCHE = Time Blocking, DROITE = Calendrier.
/// Chaque choix a son icône et son nom juste en dessous, pour bien voir ce qu'on choisit.
/// ============================================================================
class ViewModeSwitch extends StatefulWidget {
  const ViewModeSwitch({super.key, required this.mode, required this.onMode, this.compact = false, this.stretch = false});

  final int mode; // 0 = Time Blocking, 1 = Calendrier
  final void Function(int mode) onMode;
  final bool compact;
  /// true = le track occupe toute la largeur disponible (menu options) :
  /// le toggle est étiré, plus de « vide à droite ».
  final bool stretch;

  @override
  State<ViewModeSwitch> createState() => _ViewModeSwitchState();
}

class _ViewModeSwitchState extends State<ViewModeSwitch> with SingleTickerProviderStateMixin {
  // AnimationController dédié : le pouce glisse VRAIMENT (AnimatedBuilder),
  // même si le parent se reconstruit dans la même frame que le tap.
  late final AnimationController _anim;

  static const _trackW = 52.0;
  static const _trackH = 30.0;
  static const _thumb = 24.0;
  static const _pad = 3.0;
  static const _dur = Duration(milliseconds: 150); // snap rapide : plus de sensation de « retard »
  final GlobalKey _trackKey = GlobalKey(); // largeur réelle du track pour le drag
  double? _dragX; // x du pointer down (drag en cours)
  double _dragStart = 0; // valeur de _anim au début du drag

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: _dur)
      ..value = widget.mode == 1 ? 1.0 : 0.0;
  }

  @override
  void didUpdateWidget(covariant ViewModeSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      _anim.animateTo(widget.mode == 1 ? 1.0 : 0.0, duration: _dur, curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _go(int m) {
    // Le pouce démarre son glissement IMMÉDIATEMENT : on n'attend pas le rebuild
    // du parent (qui peut être lent sur téléphone avec la grosse grille à rebuild).
    try {
      if (!mounted) return;
      _anim.animateTo(m == 1 ? 1.0 : 0.0, duration: _dur, curve: Curves.easeOutCubic);
    } on Exception catch (e) {
      log.warn('ViewModeSwitch._go: animation ignorée', e);
    } catch (e, st) {
      log.error('ViewModeSwitch._go animateTo', e, st);
    } finally {
      // rien à nettoyer : le controller est dispose() proprement
    }
    if (m == widget.mode) return; // déjà actif : aucun son, aucun changement
    // Pattern 4 blocs : une erreur du son ou du callback est loguée et absorbée,
    // elle ne bloque jamais le geste de l'utilisateur.
    Safe.run('toggle vue mode=$m', () {
      try {
        SoundService.instance.playUi('toggle'); // son AVANT le changement d'état
        HapticFeedback.selectionClick(); // retour haptique au snap (ergonomie)
      } catch (e, st) {
        log.error('playUi/haptic toggle', e, st); // ne doit jamais bloquer la bascule
      } finally {
        // rien à nettoyer, bloc présent pour la symétrie du pattern
      }
      widget.onMode(m);
    });
  }

  // --- drag du pouce via Listener BRUT : même dans un scrollable/popup, le
  // glisser n'est jamais volé par l'arène de gestes (le pouce suit le doigt). ---
  void _onPointerDown(PointerDownEvent e) {
    _dragX = e.position.dx;
    _dragStart = _anim.value;
  }

  void _onPointerMove(PointerMoveEvent e) {
    try {
      final x0 = _dragX;
      if (x0 == null) return;
      final total = e.position.dx - x0;
      if (total.abs() <= 4) return; // simple tap : onTap gérera
      final w = _trackKey.currentContext?.size?.width ?? _trackW;
      _anim.value = (_dragStart + total / w).clamp(0.0, 1.0); // le pouce suit le doigt
    } on Exception catch (e) {
      log.warn('ViewModeSwitch._onPointerMove: ignoré', e);
    } catch (e, st) {
      log.error('ViewModeSwitch._onPointerMove', e, st);
    } finally {
      // le drag continue même si une frame a planté : _dragX reste cohérent
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    final x0 = _dragX;
    _dragX = null;
    if (x0 == null) return;
    try {
      if ((e.position.dx - x0).abs() <= 4) return; // c'était un tap, pas un drag
      final target = _anim.value > 0.5 ? 1 : 0; // snap au côté le plus proche
      if (target != widget.mode) {
        _go(target); // son + haptique + onMode (le pouce a déjà glissé)
      } else if (mounted) {
        _anim.animateTo(target == 1 ? 1.0 : 0.0, duration: _dur, curve: Curves.easeOutCubic); // retour en place
      }
    } on Exception catch (e) {
      log.warn('ViewModeSwitch._onPointerUp: snap ignoré', e);
    } catch (e, st) {
      log.error('ViewModeSwitch._onPointerUp', e, st);
    } finally {
      // _dragX remis à null en tête : pas de drag fantôme au geste suivant
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? Colors.white54 : Colors.black45;
    final on = widget.mode == 1; // position du pouce : droite = Calendrier
    // Time Blocking = système PRINCIPAL (par défaut) -> c'est LUI qui est coloré ;
    // Calendrier = décoloré (gris neutre).
    final curColor = widget.mode == 0 ? accent : muted;
    Widget side(int m, IconData icon, String label) => GestureDetector(
          key: ValueKey('viewmode_$m'),
          onTap: () => _go(m),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: on == (m == 1) ? curColor : muted),
            // en mode compact (menu) : icône seule, pour gagner de la place
            if (!widget.compact)
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5,
                      fontWeight: on == (m == 1) ? FontWeight.w800 : FontWeight.w500,
                      color: on == (m == 1) ? curColor : muted)),
          ]),
        );
    // track du toggle : tap = bascule, le pouce glisse via AnimatedBuilder.
    // LayoutBuilder : la largeur réelle (étirée ou non) pilote la course du pouce.
    // PAS de LayoutBuilder ici : il plante les mesures intrinsèques du menu popup
    // (« LayoutBuilder does not support returning intrinsic dimensions »).
    // Le pouce est centré par Align animé (Alignment.lerp) : aucune largeur à mesurer.
    Widget track() => Listener(
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: (_) => _dragX = null,
          child: GestureDetector(
          key: const ValueKey('switch_track'),
          onTap: () => _go(on ? 0 : 1), // tap = bascule directe (pouce animé instantanément)
          child: AnimatedBuilder(
            animation: _anim,
            builder: (context, _) {
              final t = _anim.value; // 0 = gauche (TB), 1 = droite (Calendrier)
              return Container(
                key: _trackKey,
                width: widget.stretch ? double.infinity : _trackW,
                height: _trackH,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_trackH / 2),
                  color: Color.lerp(accent.withValues(alpha: 0.5), muted.withValues(alpha: 0.3), t),
                  border: Border.all(
                      color: Color.lerp(accent, muted, t)!.withValues(alpha: 0.9), width: 1.2),
                  boxShadow: [BoxShadow(color: Color.lerp(accent, muted, t)!.withValues(alpha: 0.35), blurRadius: 8, spreadRadius: 1)],
                ),
                child: Align(
                  alignment: Alignment.lerp(Alignment.centerLeft, Alignment.centerRight, t)!,
                  child: Container(
                    width: _thumb,
                    height: _thumb,
                    margin: const EdgeInsets.symmetric(horizontal: _pad),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color.lerp(accent, muted, t),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 4, offset: const Offset(0, 2))],
                    ),
                    child: Icon(Icons.drag_handle, size: 14, color: Colors.white.withValues(alpha: 0.85)),
                  ),
                ),
              );
            },
          ),
          ),
        );
    final row = Row(
      mainAxisSize: widget.stretch ? MainAxisSize.max : MainAxisSize.min,
      children: [
        side(0, Icons.grid_view, T('Time Blocking')),
        const SizedBox(width: 6),
        if (widget.stretch) Expanded(child: track()) else track(),
        const SizedBox(width: 6),
        side(1, Icons.calendar_month, T('Calendrier')),
      ],
    );
    // stretch = le track occupe presque toute la largeur du menu (marge de 8 px de chaque côté) ;
    // sinon FittedBox anti-débordement
    return widget.stretch
        ? SizedBox(width: double.infinity, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: row))
        : FittedBox(fit: BoxFit.scaleDown, child: row);
  }
}

/// ============================================================================
/// Saut rapide à une semaine éloignée (avant/après aujourd'hui), façon
/// concurrents mais avec raccourcis : chips « Aujourd’hui / +7 j / ±1 mois /
/// ±1 an » + mini-calendrier du mois (42 cellules, navigation mois ET année).
/// [onJump] reçoit le lundi (startOfWeek) de la semaine choisie.
/// ============================================================================
Future<void> showWeekJumpDialog(BuildContext context, DateTime currentWeekStart, void Function(DateTime weekStart) onJump) async {
  final startOfWeek = store.settings.startOfWeek;
  final now = appNow();
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      var month = DateTime(now.year, now.month, 1);
      return StatefulBuilder(
        builder: (ctx, setSt) {
          final grid = fullMonthGrid(month, startOfWeek);
          final today = DateTime(now.year, now.month, now.day);
          final weekEnd = addDays(currentWeekStart, 7);
          return AlertDialog(
            title:  Text(T('⏭ Aller à une semaine')),
            content: SizedBox(
              width: 340,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final c in [
                          (T('Aujourd’hui'), now),
                          ('+7 j', addDays(now, 7)),
                          (T('+1 mois'), DateTime(now.year, now.month + 1, now.day)),
                          ('+1 an', DateTime(now.year + 1, now.month, now.day)),
                          (T('−1 mois'), DateTime(now.year, now.month - 1, now.day)),
                          ('−1 an', DateTime(now.year - 1, now.month, now.day)),
                        ])
                          ActionChip(
                            key: ValueKey('jump_${c.$1}'),
                            label: Text(c.$1),
                            onPressed: () {
                              Navigator.pop(ctx);
                              onJump(startOfWeekFor(c.$2, startOfWeek));
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(children: [
                      IconButton(tooltip: T('Année précédente'), icon: const Icon(Icons.fast_rewind), onPressed: () => setSt(() => month = DateTime(month.year - 1, month.month, 1))),
                      IconButton(tooltip: T('Mois précédent'), icon: const Icon(Icons.chevron_left), onPressed: () => setSt(() => month = DateTime(month.year, month.month - 1, 1))),
                      Expanded(child: Text(DateFormat('MMMM yyyy', gLocale).format(month), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
                      IconButton(tooltip: T('Mois suivant'), icon: const Icon(Icons.chevron_right), onPressed: () => setSt(() => month = DateTime(month.year, month.month + 1, 1))),
                      IconButton(tooltip: T('Année suivante'), icon: const Icon(Icons.fast_forward), onPressed: () => setSt(() => month = DateTime(month.year + 1, month.month, 1))),
                    ]),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 2, crossAxisSpacing: 2),
                      itemCount: grid.length,
                      itemBuilder: (_, i) {
                        final d = grid[i];
                        final inMonth = d.month == month.month;
                        final isToday = d == today;
                        final inCurrentWeek = !d.isBefore(currentWeekStart) && d.isBefore(weekEnd);
                        return InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            onJump(startOfWeekFor(d, startOfWeek));
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: inCurrentWeek ? currentAccent().withValues(alpha: 0.30) : (isToday ? currentAccent().withValues(alpha: 0.12) : null),
                              borderRadius: BorderRadius.circular(6),
                              border: isToday ? Border.all(color: currentAccent()) : null,
                            ),
                            child: Center(
                              child: Text('${d.day}', style: TextStyle(fontSize: 11, color: inMonth ? null : Colors.grey, fontWeight: isToday ? FontWeight.w900 : FontWeight.normal)),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child:  Text(T('Fermer')))],
          );
        },
      );
    },
  );
}

/// Drapeau d'une locale : image PNG (assets/flags/) avec repli sur l'emoji drapeau
/// (Windows affiche les emoji 🇫🇷 comme les lettres « FR », d'où l'image).
/// <code> = 'fr' | 'en' ; image gb.png pour l'anglais. Toute nouvelle langue :
/// déposer assets/flags/<code>.png + entrée dans supportedLocales.
Widget flagFor(String code, {double size = 19}) {
  final file = code == 'en' ? 'gb' : code;
  return Image.asset(
    'assets/flags/$file.png',
    width: size * 4 / 3,
    height: size,
    fit: BoxFit.cover,
    errorBuilder: (_, _, _) => Text(supportedLocales[code] ?? '🏳️', style: TextStyle(fontSize: size)),
  );
}
