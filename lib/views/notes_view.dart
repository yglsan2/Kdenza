import 'widgets.dart';
import 'package:flutter/material.dart';

import '../store.dart';
import '../i18n.dart';

/// Notes libres « à ne pas oublier », sans date — le bloc-notes du planner.
class NotesView extends StatefulWidget {
  const NotesView({super.key});

  @override
  State<NotesView> createState() => _NotesViewState();
}

class _NotesViewState extends State<NotesView> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final open = store.notes.where((n) => !n.done).toList();
    final done = store.notes.where((n) => n.done).toList();
    return Column(
      children: [
         SectionHeader(icon: Icons.sticky_note_2, title: T('NOTES')),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  decoration:  InputDecoration(
                    hintText: T('À ne pas oublier…'),
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.add),
                  ),
                  onSubmitted: (v) {
                    if (v.trim().isNotEmpty) {
                      store.addNote(v.trim());
                      _controller.clear();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  if (_controller.text.trim().isNotEmpty) {
                    store.addNote(_controller.text.trim());
                    _controller.clear();
                  }
                },
                child: const Text('Ajouter'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final n in open)
                Dismissible(
                  key: ValueKey(n.id),
                  background: Container(color: Colors.redAccent, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: const Icon(Icons.delete, color: Colors.white)),
                  onDismissed: (_) => store.removeNote(n.id),
                  child: CheckboxListTile(
                    value: false,
                    onChanged: (_) => store.toggleNote(n.id),
                    title: Text(n.text, style: TextStyle(fontSize: 14 * s.fontScale)),
                  ),
                ),
              if (done.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: Text('FAIT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey.shade600, letterSpacing: 1.2)),
                ),
                for (final n in done)
                  Dismissible(
                    key: ValueKey(n.id),
                    background: Container(color: Colors.redAccent, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: const Icon(Icons.delete, color: Colors.white)),
                    onDismissed: (_) => store.removeNote(n.id),
                    child: CheckboxListTile(
                      value: true,
                      onChanged: (_) => store.toggleNote(n.id),
                      title: Text(n.text, style: TextStyle(fontSize: 14 * s.fontScale, decoration: TextDecoration.lineThrough, color: Colors.grey)),
                    ),
                  ),
              ],
              if (store.notes.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('Aucune note. Ajoutez ce qui ne doit pas vous échapper.', style: TextStyle(color: Colors.grey))),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
