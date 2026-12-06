import 'package:flutter/material.dart';

import '../assistant/assistant.dart';
import '../assistant/ai_client.dart';
import '../models.dart';
import '../store.dart';

/// Champ de saisie rapide affiché au-dessus de la grille semaine.
class QuickAddBar extends StatefulWidget {
  const QuickAddBar({super.key, this.onCreated});
  final void Function(PlannerEvent)? onCreated;

  @override
  State<QuickAddBar> createState() => _QuickAddBarState();
}

class _QuickAddBarState extends State<QuickAddBar> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    // orchestrateur : local d'abord, IA (tier gratuit) en secours si activée
    final created = await parseAndAdd(_ctrl.text);
    if (created.isNotEmpty && mounted) {
      setState(() => _busy = true);
      _ctrl.clear();
      _focus.unfocus();
      for (final ev in created) {
        widget.onCreated?.call(ev);
      }
      final first = created.first;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(created.length > 1
              ? '${created.length} entrées ajoutées ✓'
              : first.startMinutes != null
                  ? 'Ajouté : ${first.title} — ${first.startMinutes! ~/ 60}h${(first.startMinutes! % 60).toString().padLeft(2, '0')}'
                  : 'Ajouté : ${first.title}'),
          duration: const Duration(seconds: 2),
        ),
      );
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) setState(() => _busy = false);
      });
    } else if (mounted) {
      // rien compris : si l'IA est indisponible, on l'dit clairement (l'app continue en local)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(aiAvailableNow() ? 'Entrée non comprise' : aiUnavailableMessage()), duration: const Duration(seconds: 3)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
      child: TextField(
        controller: _ctrl,
        focusNode: _focus,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          isDense: true,
          // ✨ quand l'assistant IA est activé, ⚡ sinon (100 % local)
          prefixIcon: store.settings.aiEnabled
              ? const Icon(Icons.auto_awesome, size: 16, color: Color(0xFFFFB300))
              : const Icon(Icons.bolt, size: 16),
          hintText: store.settings.aiEnabled
              ? 'Ajout rapide (IA activée) : « réviser le dossier demain matin pendant 2h »…'
              : 'Ajout rapide : « dentiste jeu 14h »…',
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Theme.of(context).dividerColor),
          ),
        ),
      ),
    );
  }
}
