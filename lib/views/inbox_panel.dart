import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../store.dart';

/// Boîte de réception rétractable (façon Sunsama / Akiflow / Morgen) :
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

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    // coller plusieurs lignes = plusieurs éléments d'un coup (façon Noublipo)
    final lines = _ctrl.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.isEmpty) return;
    for (final l in lines) {
      store.addInboxItem(l);
    }
    _ctrl.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final accent = Color(s.accentColor);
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
                  const Expanded(
                    child: Text('Boîte de réception', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                  ),
                  if (store.inbox.isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Vider la boîte ?'),
                            content: Text('${store.inbox.length} élément(s) seront supprimés.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Vider', style: TextStyle(color: Colors.redAccent))),
                            ],
                          ),
                        );
                        if (ok == true) store.clearInbox();
                      },
                      child: const Text('Vider', style: TextStyle(color: Colors.white, fontSize: 11)),
                    ),
                  if (widget.onClose != null)
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white, size: 18),
                      tooltip: 'Fermer',
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onClose,
                    ),
                ],
              ),
            ),
            // champ de saisie « vider ma tête » + gros bouton + bien visible (façon Noublipo)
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
                        hintText: 'Vider ma tête… (Entrée)',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Glissez un élément sur l’agenda pour le planifier ⤵',
                style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
              ),
            ),
            const Divider(height: 12),
            // liste des éléments (glissables)
            Expanded(
              child: store.inbox.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Boîte vide ✨\nAjoutez une idée, glissez-la sur la semaine.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)),
                      ),
                    )
                  : ReorderableListView.builder(
                      itemCount: store.inbox.length,
                      onReorder: (oldIndex, newIndex) => store.reorderInbox(oldIndex, newIndex),
                      itemBuilder: (context, i) {
                        final item = store.inbox[i];
                        // tâche « fantôme » déplacée sur l'agenda au dépôt
                        final ghost = PlannerEvent(
                          id: 'ghost_${item.id}',
                          title: item.text,
                          date: DateTime.now(),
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
          border: Border.all(color: accent.withValues(alpha: 0.45)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            // poignée de réordonnancement (la glisser-déposer vers l'agenda se fait au appui long sur la tuile)
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(Icons.drag_indicator, size: 16, color: Colors.grey.shade500),
              ),
            ),
            Expanded(child: Text(item.text, style: const TextStyle(fontSize: 13))),
            if (item.createdAt != null)
              Text(DateFormat('d MMM', 'fr').format(item.createdAt!), style: TextStyle(fontSize: 9, color: Colors.grey.shade500)),
            IconButton(
              icon: const Icon(Icons.close, size: 14, color: Colors.grey),
              visualDensity: VisualDensity.compact,
              onPressed: () => store.removeInboxItem(item.id),
            ),
          ],
        ),
      ),
    );
  }
}
