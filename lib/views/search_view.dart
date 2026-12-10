import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../store.dart';
import 'event_editor.dart';
import 'widgets.dart';
import '../i18n.dart';

/// Recherche plein texte dans les titres et notes des événements.
class SearchView extends StatefulWidget {
  const SearchView({super.key});

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final results = store.search(_query);
    return Column(
      children: [
         SectionHeader(icon: Icons.search, title: T('RECHERCHE')),
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _controller,
            autofocus: true,
            decoration:  InputDecoration(
              hintText: T('Rechercher un événement, une note…'),
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: results.isEmpty
              ?  Center(child: Text(T('Aucun résultat'), style: TextStyle(color: Colors.grey)))
              : ListView.builder(
                  itemCount: results.length,
                  itemBuilder: (context, i) {
                    final e = results[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Color(store.categoryOf(e)?.color ?? 0xFF90A4AE).withValues(alpha: 0.25),
                        child: Icon(Icons.event, color: Color(store.categoryOf(e)?.color ?? 0xFF90A4AE), size: 18),
                      ),
                      title: Text(T(e.title), style: TextStyle(decoration: e.done ? TextDecoration.lineThrough : null)),
                      subtitle: Text(
                        '${DateFormat('EEE d MMM yyyy', gLocale).format(e.date)}${e.startMinutes != null ? ' · ${fmtTime(context, e.startMinutes!, store.settings.use24hEffective)}' : ''}${e.note.isNotEmpty ? ' — ${e.note}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => showEventEditor(context, store, event: e, initialDay: e.date, onOpenDay: (_) {}),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
