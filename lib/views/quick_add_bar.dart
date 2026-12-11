import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../assistant/assistant.dart';
import '../assistant/parser.dart';
import '../assistant/ai_client.dart';
import '../models.dart';
import '../store.dart';
import 'widgets.dart' show fmtMinutes;
import '../i18n.dart';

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
  bool _listening = false;
  String _preview = ''; // aperçu du parsing local en direct
  final stt.SpeechToText _stt = stt.SpeechToText();

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_updatePreview);
  }

  /// Aperçu en direct : ce que le parseur LOCAL a compris (jour, heure, durée, catégorie).
  void _updatePreview() {
    final t = _ctrl.text.trim();
    if (t.length < 3) {
      if (_preview.isNotEmpty) setState(() => _preview = '');
      return;
    }
    final ev = parseLocal(t);
    if (ev == null) {
      if (_preview.isNotEmpty) setState(() => _preview = '');
      return;
    }
    final parts = <String>[];
    parts.add(DateFormat('E d MMM', gLocale).format(ev.date));
    if (ev.startMinutes != null) {
      parts.add(fmtMinutes(ev.startMinutes!, store.settings.use24hEffective) +
          (ev.endMinutes != null ? '–${fmtMinutes(ev.endMinutes!, store.settings.use24hEffective)}' : ''));
    }
    if (ev.recurrence.freq != RecurrenceFreq.none) parts.add(T('récurrent'));
    if (ev.priority > 0) parts.add(T('prioritaire'));
    final cat = store.categories.where((c2) => c2.id == ev.categoryId).firstOrNull;
    if (cat != null) parts.add(T(cat.name));
    final p = parts.join(' · ');
    if (p != _preview) setState(() => _preview = p);
  }

  @override
  void dispose() {
    _ctrl.removeListener(_updatePreview);
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Dictée vocale → texte → parseur DART LOCAL (aucun appel à l'IA :
  /// on économise le crédit IA, seule la reconnaissance vocale est utilisée).
  Future<void> _voiceInput() async {
    if (_listening) return;
    try {
      final available = await _stt.initialize(
        onStatus: (s) {
          if (s == 'done' || s == 'notListening') {
            if (mounted) setState(() => _listening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _listening = false);
        },
      );
      if (!available) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
             SnackBar(content: Text(T('Dictée vocale indisponible sur cet appareil — tapez plutôt : « mardi entretien 14h »'))),
          );
        }
        return;
      }
      setState(() => _listening = true);
      await _stt.listen(
        localeId: 'fr_FR',
        onResult: (result) async {
          if (result.finalResult) {
            final text = result.recognizedWords;
            setState(() {
              _listening = false;
              _ctrl.text = text;
            });
            if (text.trim().isNotEmpty) await _submit(); // parse 100 % local
          }
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() => _listening = false);
        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text(T('Micro indisponible — saisie texte toujours possible'))),
        );
      }
    }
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
              ? '${created.length}${T(' entrées ajoutées ✓')}'
              : first.startMinutes != null
                  ? '${T('Ajouté : ')}${T(first.title)} — ${fmtMinutes(first.startMinutes!, store.settings.use24hEffective)}'
                  : '${T('Ajouté : ')}${T(first.title)}'),
          duration: const Duration(seconds: 2),
        ),
      );
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted) setState(() => _busy = false);
      });
    } else if (mounted) {
      // rien compris : si l'IA est indisponible, on l'dit clairement (l'app continue en local)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(aiAvailableNow() ? T('Entrée non comprise') : aiUnavailableMessage()), duration: const Duration(seconds: 3)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
        Row(
        children: [
          Expanded(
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
                    ? T('Ajout rapide (IA activée) : « réviser le dossier demain matin pendant 2h »…')
                    : T('Ajout rapide : « dentiste jeu 14h »…'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
            ),
          ),
          // 🎙️ micro stylisé : dictée vocale → parseur Dart LOCAL (0 appel à l'IA)
          IconButton(
            tooltip: T('Dictée vocale (« mardi entretien 14h » → bloc créé, 100 % local)'),
            icon: Icon(_listening ? Icons.mic : Icons.mic_none, color: _listening ? Colors.redAccent : null),
            onPressed: _voiceInput,
          ),
        ],
      ),
        // ✨ aperçu en direct du parsing local (ce que l'app a compris)
        if (_preview.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 10, top: 1),
            child: Text('✨ $_preview', style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
