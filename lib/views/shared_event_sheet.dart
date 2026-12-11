// ============================================================================
// Feuille de détail d'un événement PARTAGÉ (lecture seule) : on ne peut pas
// le modifier (il appartient au planning du propriétaire), mais on peut lire
// et écrire des commentaires visibles par tout le monde (proprio + invités).
// Toute panne réseau est absorbée (Safe.runAsync) : la feuille reste utilisable.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../log.dart';
import '../models.dart';
import '../safe.dart';
import '../store.dart';
import '../sync/share_service.dart';
import '../i18n.dart';
import 'widgets.dart' show fmtMinutes;
import 'event_editor.dart';

/// Ouvre la feuille « événement partagé » + commentaires.
Future<void> showSharedEventSheet(BuildContext context, String ownerId, PlannerEvent e) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _SharedEventSheet(ownerId: ownerId, event: e),
  );
}

class _SharedEventSheet extends StatefulWidget {
  const _SharedEventSheet({required this.ownerId, required this.event});
  final String ownerId;
  final PlannerEvent event;

  @override
  State<_SharedEventSheet> createState() => _SharedEventSheetState();
}

class _SharedEventSheetState extends State<_SharedEventSheet> {
  final _comment = TextEditingController();
  List<ShareComment> _comments = [];
  bool _loading = true;
  String _role = 'read'; // rôle du membre sur ce planning partagé

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    // try/catch + finally : même si le réseau tombe, la feuille s'ouvre
    try {
      _comments = await ShareService.instance.commentsFor(widget.ownerId, widget.event.id);
      _role = await ShareService.instance.roleOf(widget.ownerId);
    } catch (err, st) {
      log.error('sharedSheet.load', err, st);
      _comments = [];
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final body = _comment.text.trim();
    if (body.isEmpty) return;
    _comment.clear();
    await Safe.runAsync('share.comment', () => ShareService.instance.addComment(widget.ownerId, widget.event.id, body), quiet: true);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final hm = (int m) => fmtMinutes(m, store.settings.use24hEffective); // AM/PM en EN auto
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.people_outline, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${e.emoji != null && e.emoji!.isNotEmpty ? '${e.emoji} ' : ''}${T(e.title)}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.blue.withValues(alpha: 0.5)),
                  ),
                  child:  Text(_role == 'edit' ? T('partagé · édition ✏️') : T('partagé · lecture seule'), style: TextStyle(fontSize: 10, color: Colors.blue)),
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                '${dayLabel(e.date, 'EEEE d MMMM')}${e.startMinutes != null ? ' · ${hm(e.startMinutes!)}–${e.endMinutes != null ? hm(e.endMinutes!) : ''}' : T(' · toute la journée')}',
                style: TextStyle(fontSize: 13, color: dark ? Colors.white70 : Colors.black54),
              ),
              if (e.note.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(e.note, style: const TextStyle(fontSize: 13)),
              ],
              if (_role == 'edit') ...[
                const SizedBox(height: 8),
                FilledButton.icon(
                  key: const ValueKey('shared_edit'),
                  icon: const Icon(Icons.edit, size: 16),
                  label: Text(T('Modifier ce bloc partagé')),
                  onPressed: () async {
                    Navigator.of(context).pop();
                    await showEventEditor(context, store, event: e, initialDay: e.date, onOpenDay: (_) {}, sharedOwnerId: widget.ownerId);
                  },
                ),
              ],
              const Divider(height: 20),
              Text(T('Commentaires'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: dark ? Colors.white70 : Colors.black54)),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: _loading
                    ? const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 2)))
                    : _comments.isEmpty
                        ? Text(T('Aucun commentaire pour l’instant.'), style: TextStyle(fontSize: 12, color: dark ? Colors.white38 : Colors.black38))
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: _comments.length,
                            itemBuilder: (ctx, i) {
                              final c = _comments[i];
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(c.body, style: const TextStyle(fontSize: 13)),
                                subtitle: Text('${c.author} · ${DateFormat('d MMM HH:mm', gLocale).format(c.createdAt)}', style: const TextStyle(fontSize: 10)),
                              );
                            },
                          ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _comment,
                    decoration:  InputDecoration(hintText: T('Laisser un commentaire…'), isDense: true, border: OutlineInputBorder()),
                    minLines: 1,
                    maxLines: 3,
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(onPressed: _send, icon: const Icon(Icons.send), tooltip: T('Envoyer le commentaire')),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
