import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'models.dart';
import 'store.dart';

/// Assistant IA **optionnel et désactivé par défaut**.
///
/// Hybride (recommandation Gemini) : le parseur local de `quick_add.dart`
/// (façon chrono.js) gère l'instantané hors ligne ; cette API n'est appelée
/// que si la saisie locale n'a rien compris (ni jour, ni heure, ni catégorie).
///
/// Fournisseur : **Mistral AI (Paris, Europe)** — `mistral-small-latest`,
/// rapide et léger. Aucune donnée n'est envoyée tant que l'option est
/// désactivée ou que la clé API est vide. Clé saisie localement, jamais
/// transmise ailleurs qu'à api.mistral.ai.

const String _kMistralEndpoint = 'https://api.mistral.ai/v1/chat/completions';
const String _kMistralModel = 'mistral-small-latest';

/// Appelle Mistral pour parser une saisie en langage naturel en JSON.
/// Retourne un PlannerEvent prêt à être ajouté, ou null en cas d'échec.
/// Ne plante jamais : toute erreur → null (le parseur local reste le socle).
Future<PlannerEvent?> aiQuickAdd(String input) async {
  try {
    final s = store.settings;
    final key = s.aiApiKey.trim();
    if (!s.aiEnabled || key.isEmpty || kIsWeb) return null;

    final now = DateTime.now();
    final cats = store.categories.map((c) => c.name).join(', ');
    final prompt = '''Tu es un parseur d'agenda STRICT. Entrée utilisateur : « $input ».
Date/heure de référence : ${now.toIso8601String()} (${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}).
Catégories disponibles : $cats.
Réponds UNIQUEMENT un JSON strict, sans texte autour :
{"title": string, "date": "YYYY-MM-DD", "startMinutes": number|null, "endMinutes": number|null, "category": string|null, "priority": 0|1|2}
- "demain" = ${now.add(const Duration(days: 1)).year}-${(now.month).toString().padLeft(2, '0')}-${(now.day + 1).toString().padLeft(2, '0')} (gère le mois suivant si besoin)
- matin=540, midi=720, après-midi=900, soir=1140 ; « pendant 2h » = durée
- startMinutes/endMinutes = minutes depuis minuit ; null si tâche sans heure
- category = une des catégories ci-dessus la plus proche, sinon null''';

    final client = HttpClient();
    try {
      final req = await client.postUrl(Uri.parse(_kMistralEndpoint));
      req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
      req.write(jsonEncode({
        'model': _kMistralModel,
        'messages': [
          {'role': 'user', 'content': prompt},
        ],
        'temperature': 0,
        'max_tokens': 220,
      }));
      final resp = await req.close();
      if (resp.statusCode != 200) return null;
      final body = await resp.transform(utf8.decoder).join();
      final j = jsonDecode(body) as Map<String, dynamic>;
      final content = ((j['choices'] as List).first as Map<String, dynamic>)['message']['content'] as String;
      // extraire le JSON même s'il y a du texte autour
      final m = RegExp(r'\{[\s\S]*\}').firstMatch(content);
      if (m == null) return null;
      final p = jsonDecode(m.group(0)!) as Map<String, dynamic>;
      final title = (p['title'] as String?)?.trim() ?? input;
      final date = DateTime.tryParse(p['date'] as String? ?? '') ?? DateTime(now.year, now.month, now.day);
      final start = (p['startMinutes'] as num?)?.toInt();
      final end = (p['endMinutes'] as num?)?.toInt();
      String? categoryId;
      final catName = (p['category'] as String?)?.trim().toLowerCase();
      if (catName != null && catName.isNotEmpty) {
        for (final c in store.categories) {
          if (c.name.toLowerCase() == catName) { categoryId = c.id; break; }
        }
      }
      final ev = PlannerEvent(
        id: 'e_${DateTime.now().microsecondsSinceEpoch}_ai',
        title: title,
        date: date,
        startMinutes: start,
        endMinutes: end != null && end > (start ?? 0) ? end : null,
        categoryId: categoryId,
        priority: (p['priority'] as num?)?.toInt().clamp(0, 2) ?? 0,
        owner: store.settings.profile,
      );
      store.addEvent(ev);
      return ev;
    } finally {
      client.close();
    }
  } catch (_) {
    return null; // l'IA ne doit jamais faire planter l'app
  }
}
