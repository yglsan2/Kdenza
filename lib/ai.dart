import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'ai_key_local.dart';
import 'models.dart';
import 'store.dart';

/// Assistant IA **optionnel et désactivé par défaut**.
///
/// Approche hybride (recommandation Gemini) : le parseur local de
/// `quick_add.dart` (façon chrono.js) gère l'instantané hors ligne ;
/// l'API n'est appelée que si la saisie locale n'a rien compris
/// (ni jour, ni heure, ni catégorie).
///
/// Deux fournisseurs au choix (Réglages) :
/// - **gemini** (Google AI Studio, tier gratuit) : `gemini-3.1-flash-lite` par défaut
/// - **mistral** (Paris, UE — plus protecteur RGPD, tier gratuit aussi) : `mistral-small-latest`
///
/// La clé est lue dans les réglages locaux, ou à défaut dans
/// `lib/ai_key_local.dart` (fichier NON versionné, voir .gitignore).
/// Aucune donnée n'est envoyée tant que l'option est désactivée.

const String _kMistralEndpoint = 'https://api.mistral.ai/v1/chat/completions';
const String _kGeminiEndpoint = 'https://generativelanguage.googleapis.com/v1beta/models';

/// Modèle utilisé si le réglage modèle est vide.
String defaultModelFor(String provider) =>
    provider == 'gemini' ? 'gemini-3.1-flash-lite' : 'mistral-small-latest';

/// Appelle le fournisseur IA choisi pour parser une saisie en JSON.
/// Retourne un PlannerEvent prêt à être ajouté, ou null en cas d'échec.
/// Ne plante jamais : toute erreur → null (le parseur local reste le socle).
Future<PlannerEvent?> aiQuickAdd(String input) async {
  try {
    final s = store.settings;
    final key = s.aiApiKey.trim().isNotEmpty ? s.aiApiKey.trim() : kLocalAiKey;
    if (!s.aiEnabled || key.isEmpty || kIsWeb) return null;
    final provider = s.aiProvider == 'mistral' ? 'mistral' : 'gemini';
    final model = s.aiModel.trim().isNotEmpty ? s.aiModel.trim() : defaultModelFor(provider);

    final now = DateTime.now();
    final cats = store.categories.map((c) => c.name).join(', ');
    final tomorrow = now.add(const Duration(days: 1));
    String fmt(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final prompt = '''Tu es un parseur d'agenda STRICT. Entrée utilisateur : « $input ».
Date/heure de référence : ${now.toIso8601String()} (aujourd'hui = ${fmt(now)}, demain = ${fmt(tomorrow)}).
Catégories disponibles : $cats.
Réponds UNIQUEMENT un JSON strict, sans texte autour :
{"title": string, "date": "YYYY-MM-DD", "startMinutes": number|null, "endMinutes": number|null, "category": string|null, "priority": 0|1|2}
- matin=540, midi=720, après-midi=900, soir=1140 ; « pendant 2h » = durée
- NE propose PAS de créneau : le moteur local de Kdanz calcule les trous libres
- startMinutes/endMinutes = minutes depuis minuit ; null si tâche sans heure
- category = la catégorie la plus proche parmi la liste, sinon null''';

    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 5);
    try {
      final String body;
      final HttpClientRequest req;
      if (provider == 'gemini') {
        req = await client
            .postUrl(Uri.parse('$_kGeminiEndpoint/$model:generateContent?key=$key'));
        req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
          'generationConfig': {'temperature': 0, 'maxOutputTokens': 220, 'responseMimeType': 'application/json'},
        }));
      } else {
        req = await client.postUrl(Uri.parse(_kMistralEndpoint));
        req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
        req.write(jsonEncode({
          'model': model,
          'messages': [
            {'role': 'user', 'content': prompt},
          ],
          'temperature': 0,
          'max_tokens': 220,
        }));
      }
      // timeout global 8 s : l'assistant ne doit jamais faire attendre l'app
      final resp = await req.close().timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      final raw = await resp.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final String content;
      if (provider == 'gemini') {
        content = (((j['candidates'] as List).first as Map<String, dynamic>)['content']
                as Map<String, dynamic>)['parts'][0]['text'] as String;
      } else {
        content = (((j['choices'] as List).first as Map<String, dynamic>)['message']
            as Map<String, dynamic>)['content'] as String;
      }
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
