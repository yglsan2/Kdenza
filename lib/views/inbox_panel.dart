import '../palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';
import 'color_picker.dart';
import '../i18n.dart';
import '../autoplan.dart';
import '../safe.dart';
import '../sounds.dart';
import 'widgets.dart' show fmtMinutes;

/// Boîte de réception rétractable (concept « vide-tête » des planners modernes) :
/// on y vide sa tête, puis on glisse les éléments importants sur l'agenda
/// (colonne d'un jour = tâche ce jour ; créneau horaire = planifié à cette heure).
class InboxPanel extends StatefulWidget {
  const InboxPanel({super.key, this.onClose});

  final VoidCallback? onClose;

  @override
  State<InboxPanel> createState() => _InboxPanelState();
}

class _InboxPanelState extends State<InboxPanel> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  String? _filterShop; // magasin filtré (null = tout)
  String? _newShop; // magasin choisi pour le prochain ajout

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    // coller plusieurs lignes = plusieurs éléments d'un coup (façon la liste de courses maison)
    final lines = _ctrl.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.isEmpty) return;
    for (final l in lines) {
      store.addInboxItem(l, shopId: _newShop);
    }
    _ctrl.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final accent = currentAccent();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 300,
      decoration: BoxDecoration(
        color: dark ? Colors.black.withValues(alpha: 0.55) : Colors.white,
        border: Border(left: BorderSide(color: accent.withValues(alpha: 0.6), width: 1.5)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(-4, 0))],
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // en-tête
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [accent, accent.withValues(alpha: 0.55)]),
              ),
              child: Row(
                children: [
                  const Icon(Icons.inbox_outlined, color: Colors.white),
                  const SizedBox(width: 8),
                   Expanded(
                    child: Text(T('Boîte de réception'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15), overflow: TextOverflow.ellipsis),
                  ),
                  // boutons d'action : FittedBox anti-débordement (petit panneau 300 px)
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (store.inbox.isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title:  Text(T('Vider la boîte ?')),
                            content: Text('${store.inbox.length}${T(' élément(s) seront supprimés.')}'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child:  Text(T('Annuler'))),
                              TextButton(onPressed: () => Navigator.pop(ctx, true), child:  Text(T('Vider'), style: TextStyle(color: Colors.redAccent))),
                            ],
                          ),
                        );
                        if (ok == true) store.clearInbox();
                      },
                      child:  Text(T('Vider'), style: TextStyle(color: Colors.white, fontSize: 11)),
                    ),
                  // ✨ auto-planification : répartit l'inbox dans les trous libres de la grille
                  if (store.inbox.isNotEmpty)
                    TextButton(
                      key: const ValueKey('inbox_auto'),
                      onPressed: () => Safe.run('auto-planification inbox', () async {
                        // 1) PROPOSE (lecture seule) : trous libres calculés, rien n'est modifié
                        final proposals = proposeInboxPlacements();
                        if (proposals.isEmpty) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(T('Aucun trou libre sur les 7 prochains jours')),
                              duration: const Duration(seconds: 3),
                            ));
                          }
                          return;
                        }
                        if (!context.mounted) return;
                        // 2) CONFIRME : fiche avec cases à cocher (annuler = aucune modification)
                        final accepted = await showInboxPlanSheet(context, proposals);
                        if (accepted == null || accepted.isEmpty) return;
                        // 3) APPLIQUE seulement ce qui a été validé
                        final n = await applyInboxPlacements(accepted);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(n > 0
                                ? '$n${T(' élément(s) planifié(s) dans les trous libres ✓')}'
                                : T('Aucune proposition appliquée')),
                            duration: const Duration(seconds: 3),
                          ));
                        }
                      }, context: context),
                      child: Text(T('✨ Auto'), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  // 💾 mémoriser la liste de courses actuelle comme liste nommée (façon la liste de courses maison)
                  if (store.inbox.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.bookmark_add_outlined, color: Colors.white, size: 18),
                      tooltip: T('Mémoriser cette liste de courses…'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () async {
                        final ctrl = TextEditingController(text: '${T('Courses du ')}${DateFormat('d MMM', gLocale).format(appNow())}');
                        final name = await showDialog<String>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title:  Text(T('💾 Mémoriser la liste')),
                            content: TextField(controller: ctrl, autofocus: true, decoration:  InputDecoration(labelText: T('Nom de la liste'))),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx), child:  Text(T('Annuler'))),
                              FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child:  Text(T('Mémoriser'))),
                            ],
                          ),
                        );
                        if (name != null && name.isNotEmpty) {
                          await store.saveInboxAsTemplate(name);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('💾 Liste « $name${T(' » mémorisée (')}${store.inbox.length}${T(' produits)')}'), duration: const Duration(seconds: 2)));
                          }
                        }
                      },
                    ),
                  // 📂 charger une liste mémorisée
                  if (store.listTemplates.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.bookmark_outlined, color: Colors.white, size: 18),
                      tooltip: '${T('Listes de courses mémorisées (')}${store.listTemplates.length})',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        showDragHandle: true,
                        builder: (mctx) => SafeArea(
                          child: ListenableBuilder(
                            listenable: store,
                            builder: (context, _) => Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                 Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Text(T('📂 Listes de courses mémorisées'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                ),
                                Flexible(
                                  child: ListView.builder(
                                    shrinkWrap: true,
                                    itemCount: store.listTemplates.length,
                                    itemBuilder: (context, i) {
                                      final t = store.listTemplates[i];
                                      return ListTile(
                                        leading: const Icon(Icons.shopping_basket_outlined),
                                        title: Text(T(t.name), style: const TextStyle(fontWeight: FontWeight.w700)),
                                        subtitle: Text('${t.items.length}${T(' produit(s)')}'),
                                        onTap: () async {
                                          Navigator.pop(mctx);
                                          final added = await store.loadTemplate(t.id);
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('📂 « ${t.name}${T(' » rechargée : ')}$added${T(' produit(s) ajouté(s)')}'), duration: const Duration(seconds: 2)));
                                          }
                                        },
                                        trailing: IconButton(
                                          icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                                          tooltip: T('Supprimer cette liste mémorisée'),
                                          onPressed: () => store.deleteTemplate(t.id),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (widget.onClose != null)
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white, size: 18),
                      tooltip: T('Fermer'),
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onClose,
                    ),
                      ]))),
                ],
              ),
            ),
            // préférences culinaires (rappel façon liste de courses la liste de courses maison)
            if (s.culinaryPrefs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final p in s.culinaryPrefs)
                      Chip(
                        label: Text('🥗 $p', style: const TextStyle(fontSize: 10)),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: const Color(0xFF22C55E).withValues(alpha: 0.15),
                      ),
                  ],
                ),
              ),
            // champ de saisie + sélecteur de magasin + gros bouton + (façon la liste de courses maison)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      focusNode: _focus,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _add(),
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: T('Ajouter une idée, une tâche, une course… (Entrée)'),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  // magasin choisi pour le prochain élément (pastille de couleur)
                  PopupMenuButton<String?>(
                    tooltip: T('Magasin pour ce nouvel élément'),
                    initialValue: _newShop,
                    onSelected: (v) => setState(() => _newShop = v),
                    itemBuilder: (_) => [
                       PopupMenuItem<String?>(value: null, child: Text(T('Aucun magasin'))),
                      for (final sh in store.shops)
                        PopupMenuItem<String?>(
                          value: sh.id,
                          child: Row(children: [
                            Container(width: 12, height: 12, decoration: BoxDecoration(color: Color(sh.color), shape: BoxShape.circle)),
                            const SizedBox(width: 8),
                            Text(T(sh.name)),
                          ]),
                        ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border.all(color: _newShop != null ? Color(store.shopOf(_newShop)?.color ?? 0xFF607D8B) : Colors.grey),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.storefront_outlined,
                        size: 18,
                        color: _newShop != null ? Color(store.shopOf(_newShop)?.color ?? 0xFF607D8B) : Colors.grey,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    onPressed: _add,
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      shape: const CircleBorder(),
                      padding: const EdgeInsets.all(12),
                    ),
                    child: const Icon(Icons.add, color: Colors.white),
                  ),
                ],
              ),
            ),
            // filtres par magasin (pastilles de couleur)
            if (store.shops.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label:  Text(T('Tout'), style: TextStyle(fontSize: 11)),
                        selected: _filterShop == null,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => _filterShop = null),
                      ),
                      const SizedBox(width: 4),
                      for (final sh in store.shops)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: FilterChip(
                            label: Text(sh.name, style: const TextStyle(fontSize: 11)),
                            selected: _filterShop == sh.id,
                            visualDensity: VisualDensity.compact,
                            avatar: Container(width: 10, height: 10, decoration: BoxDecoration(color: Color(sh.color), shape: BoxShape.circle)),
                            onSelected: (_) => setState(() => _filterShop = _filterShop == sh.id ? null : sh.id),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(T('Ajoutez ici, puis glissez un élément sur l’agenda pour le planifier ⤵'),
                style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
              ),
            ),
            const Divider(height: 12),
            // liste des éléments (glissables), filtrée par magasin si besoin
            Expanded(
              child: Builder(
                builder: (_) {
                  final items = _filterShop == null
                      ? store.inbox
                      : store.inbox.where((x) => x.shopId == _filterShop).toList();
                  if (store.inbox.isEmpty) {
                    return  Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(T('Boîte vide ✨\nAjoutez une idée ici, glissez-la sur la semaine ensuite.'), textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)),
                      ),
                    );
                  }
                  if (items.isEmpty) {
                    return  Center(child: Text(T('Rien pour ce magasin'), style: TextStyle(color: Colors.grey, fontSize: 12)));
                  }
                  return ReorderableListView.builder(
                      itemCount: items.length,
                      onReorder: (oldIndex, newIndex) {
                        // réordonner dans la liste complète (avec filtre, on mappe les index)
                        if (_filterShop == null) {
                          store.reorderInbox(oldIndex, newIndex);
                        } else {
                          final a = store.inbox.indexOf(items[oldIndex]);
                          final b = store.inbox.indexOf(items[newIndex.clamp(0, items.length - 1)]);
                          if (a >= 0 && b >= 0) store.reorderInbox(a, b);
                        }
                      },
                      itemBuilder: (context, i) {
                        final item = items[i];
                        // tâche « fantôme » déplacée sur l'agenda au dépôt
                        final ghost = PlannerEvent(
                          id: 'ghost_${item.id}',
                          title: item.text,
                          date: appNow(),
                          owner: s.profile,
                        );
                        return LongPressDraggable<DragPayload>(
                          key: ValueKey(item.id),
                          data: DragPayload(ghost, inboxId: item.id),
                          feedback: Material(
                            elevation: 6,
                            borderRadius: BorderRadius.circular(10),
                            color: accent.withValues(alpha: 0.9),
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 220),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              child: Text(item.text, style: const TextStyle(color: Colors.white, fontSize: 13)),
                            ),
                          ),
                          childWhenDragging: Opacity(opacity: 0.3, child: _tile(item, accent, index: i)),
                          child: _tile(item, accent, index: i),
                        );
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(InboxItem item, Color accent, {required int index}) {
    return Dismissible(
      key: ValueKey('d_${item.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10)),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 14),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 18),
      ),
      onDismissed: (_) => store.removeInboxItem(item.id),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          border: Border.all(color: (store.shopOf(item.shopId)?.color != null ? Color(store.shopOf(item.shopId)!.color) : accent).withValues(alpha: 0.45)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            // émoji du produit perso
            if (item.emoji != null) ...[
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(item.emoji!, style: const TextStyle(fontSize: 15)),
              ),
            ],
            // pastille : couleur du produit perso, sinon couleur du magasin (façon la liste de courses maison)
            if (item.color != null || store.shopOf(item.shopId) != null) ...[
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: item.color != null ? Color(item.color!) : Color(store.shopOf(item.shopId)!.color),
                  shape: BoxShape.circle,
                ),
              ),
            ],
            // poignée de réordonnancement (la glisser-déposer vers l'agenda se fait au appui long sur la tuile)
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(Icons.drag_indicator, size: 16, color: Colors.grey.shade500),
              ),
            ),
            Expanded(
              child: Text(
                item.text,
                style: const TextStyle(fontSize: 13),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // récurrent hebdo (l'élément revient chaque semaine quand on le traite)
            IconButton(
              icon: Icon(Icons.repeat, size: 14, color: item.recurring ? accent : Colors.grey),
              tooltip: item.recurring ? T('Récurrent (hebdo) — désactiver') : T('Rendre récurrent chaque semaine'),
              visualDensity: VisualDensity.compact,
              onPressed: () => store.toggleInboxRecurring(item.id),
            ),
            if (item.createdAt != null)
              Text(DateFormat('d MMM', gLocale).format(item.createdAt!), style: TextStyle(fontSize: 9, color: Colors.grey.shade500)),
            IconButton(
              icon: const Icon(Icons.close, size: 14, color: Colors.grey),
              tooltip: T('Retirer de la boîte de réception'),
              visualDensity: VisualDensity.compact,
              onPressed: () => store.removeInboxItem(item.id),
            ),
          ],
        ),
      ),
    );
  }
}

/// Boîte de dialogue « Nouveau magasin » (nom + pastille de couleur prédéfinie
/// ou perso via pipette/hex) — partagée entre Réglages et l'éditeur d'événement.
Future<void> showEditShopDialog(BuildContext context) async {
  final name = TextEditingController();
  var color = 0xFF2563EB;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title:  Text(T('Nouveau magasin')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration:  InputDecoration(labelText: T('Nom du magasin (ex. Lidl, marché…)')), autofocus: true),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final c in const [0xFF2563EB, 0xFF16A34A, 0xFFEA580C, 0xFF9F1239, 0xFF7C3AED, 0xFF0D9488, 0xFFDB2777, 0xFF90A4AE])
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
                    final picked = await showColorPickerDialog(ctx, initial: color, title: T('Couleur du magasin'));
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
              if (name.text.trim().isNotEmpty) store.addShop(canonicalFr(name.text.trim()), color);
              Navigator.of(ctx).pop();
            },
            child:  Text(T('Ajouter')),
          ),
        ],
      ),
    ),
  );
}


/// ============================================================================
/// Fiche de CONFIRMATION avant action (style « elicitation » des serveurs MCP) :
/// chaque placement proposé est listé avec sa case à cocher (tout coché par
/// défaut). « Annuler » ne modifie RIEN ; « Tout appliquer » n'applique que les
/// propositions cochées.
/// ============================================================================
Future<List<InboxPlacement>?> showInboxPlanSheet(BuildContext context, List<InboxPlacement> proposals) {
  SoundService.instance.playUi('pickup');
  return showModalBottomSheet<List<InboxPlacement>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => _InboxPlanSheet(proposals: proposals),
  );
}

class _InboxPlanSheet extends StatefulWidget {
  const _InboxPlanSheet({required this.proposals});
  final List<InboxPlacement> proposals;

  @override
  State<_InboxPlanSheet> createState() => _InboxPlanSheetState();
}

class _InboxPlanSheetState extends State<_InboxPlanSheet> {
  late final Set<String> _sel = {for (final p in widget.proposals) p.item.id};

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 10),
            Text('✨ ${T('Auto-planification')} (${widget.proposals.length}${T(' proposition(s)')})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(T('Vérifiez les placements proposés avant de les appliquer à la grille.'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 8),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: widget.proposals.length,
                itemBuilder: (ctx, i) {
                  final p = widget.proposals[i];
                  final e = p.event;
                  final day = DateFormat('EEE d MMM', gLocale).format(e.date);
                  final time = '${fmtMinutes(e.startMinutes!, s.use24hEffective)}–${fmtMinutes(e.endMinutes ?? e.startMinutes! + 30, s.use24hEffective)}';
                  return CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _sel.contains(p.item.id),
                    title: Text('${p.item.emoji != null ? '${p.item.emoji} ' : ''}${T(p.item.text)}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('$day · $time'),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _sel.add(p.item.id);
                        SoundService.instance.playUi('confirm');
                      } else {
                        _sel.remove(p.item.id);
                        SoundService.instance.playUi('click');
                      }
                    }),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => Navigator.pop(context, null), child: Text(T('Annuler'))),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const ValueKey('inbox_plan_apply'),
                  icon: const Icon(Icons.check, size: 16),
                  label: Text(T('Tout appliquer')),
                  onPressed: () => Navigator.pop(context, [for (final p in widget.proposals) if (_sel.contains(p.item.id)) p]),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
