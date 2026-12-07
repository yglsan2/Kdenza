import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../log.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ai_key_local.dart';
import '../engine.dart';
import '../models.dart';
import '../store.dart';
import 'parser.dart' show normText;

/// ============================================================================
/// COUCHE ASSISTANT — niveau 3 : client API (SECOURS uniquement).
///
/// Rôle strict : transformer un texte flou en JSON structuré. Jamais de
/// décision de planning (ça reste `engine.dart` côté Dart).
///
/// Garde-fous "jamais payant / jamais bloquant" (reco ChatGPT) :
/// - allowlist de modèles GRATUITS uniquement (flash-lite/flash côté Gemini,
///   tiny/small/ministral côté Mistral) : un modèle payant saisi est refusé ;
/// - quota journalier local (kAiDailyQuota appels/jour) ;
/// - rate-limit : au moins kAiMinIntervalMs entre deux appels ;
/// - 429 géré proprement : on lit Retry-After et on bloque jusqu'à cette heure ;
/// - timeout 8 s ; toute erreur → liste vide (l'app continue en 100 % local).
/// ============================================================================

const int kAiDailyQuota = 25; // appels/jour/appareil (sécurité tier gratuit)
const int kAiMinIntervalMs = 3000; // rate-limit entre appels
const Duration kAiTimeout = Duration(seconds: 8);

DateTime? _lastCallAt;

const String _kMistralEndpoint = 'https://api.mistral.ai/v1/chat/completions';
const String _kGeminiEndpoint = 'https://generativelanguage.googleapis.com/v1beta/models';

/// Modèle par défaut (gratuit) selon le fournisseur.
String defaultModelFor(String provider) =>
    provider == 'gemini' ? 'gemini-3.1-flash-lite' : 'mistral-small-latest';

/// Vrai si [model] est connu comme gratuit (tier free) pour [provider].
/// Un modèle payant saisi ici est REFUSÉ : on retombe en local, jamais payant.
bool isFreeModel(String provider, String model) {
  final m = model.toLowerCase();
  if (m.contains('pro') || m.contains('ultra') || m.contains('max')) return false;
  if (provider == 'gemini') return m.contains('flash');
  return m.contains('tiny') || m.contains('small') || m.contains('ministral');
}

/// Quota restant aujourd'hui (quota individuel par appareil).
int aiCallsLeftToday() {
  final s = store.settings;
  final today = _todayKey();
  if (s.aiCallsDate != today) return kAiDailyQuota;
  return (kAiDailyQuota - s.aiCallsToday).clamp(0, kAiDailyQuota);
}

/// L'IA est-elle disponible maintenant (activée, quota restant, pas de 429 actif) ?
bool aiAvailableNow() {
  final s = store.settings;
  if (!s.aiEnabled || kIsWeb) return false;
  final key = s.aiApiKey.trim().isNotEmpty ? s.aiApiKey.trim() : kLocalAiKey;
  if (key.isEmpty) return false;
  if (aiCallsLeftToday() <= 0) return false;
  final until = DateTime.tryParse(s.aiRetryAfterUntil);
  if (until != null && until.isAfter(DateTime.now())) return false;
  return true;
}

/// Message utilisateur quand l'IA est indisponible (avec heure de retour si connue).
String aiUnavailableMessage() {
  final s = store.settings;
  final until = DateTime.tryParse(s.aiRetryAfterUntil);
  if (until != null && until.isAfter(DateTime.now())) {
    final h = until.hour.toString().padLeft(2, '0');
    final m = until.minute.toString().padLeft(2, '0');
    return 'Assistant IA temporairement indisponible (quota gratuit atteint) — de nouveau dispo à $h:$m. Kdenza reste 100 % fonctionnel en local.';
  }
  if (aiCallsLeftToday() <= 0) {
    return 'Quota IA gratuit atteint pour aujourd’hui ($kAiDailyQuota appels). Disponible demain. Kdenza reste 100 % fonctionnel en local.';
  }
  return 'Assistant IA désactivé — Kdenza fonctionne 100 % en local.';
}

String _todayKey() {
  final n = DateTime.now();
  return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

/// Incrémente le compteur journalier (persistant).
void _countCall() {
  final s = store.settings;
  final today = _todayKey();
  final calls = s.aiCallsDate == today ? s.aiCallsToday + 1 : 1;
  store.updateSettings(s.copyWith(aiCallsToday: calls, aiCallsDate: today));
}

/// Bloque l'IA jusqu'à [until] (429 avec Retry-After connu).
void _blockUntil(DateTime until) {
  store.updateSettings(store.settings.copyWith(aiRetryAfterUntil: until.toIso8601String()));
}

/// ============================================================================
/// Cache local des réponses IA (économie de quota tier gratuit) :
/// la même question posée deux fois ne consomme AUCUN appel API.
/// LRU de [_kAiCacheMax] entrées, persisté dans SharedPreferences.
/// ============================================================================
const int _kAiCacheMax = 30;
const String _kAiCachePrefsKey = 'kdanz_ai_cache_v1';
final Map<String, List<PlannerEvent>> _aiCache = {};
bool _aiCacheLoaded = false;

String _cacheKey(String input) => normText(input).replaceAll(RegExp(r'\s+'), ' ').trim();

Future<void> _loadAiCache() async {
  if (_aiCacheLoaded) return;
  _aiCacheLoaded = true;
  try {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kAiCachePrefsKey);
    if (raw == null) return;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    for (final e in j.entries) {
      try {
        _aiCache[e.key] = (e.value as List).map((x) => PlannerEvent.fromJson(x as Map<String, dynamic>)).toList();
      } catch (_) {
        // entrée illisible : ignorée
      }
    }
  } catch (_) {
    // cache illisible : on repart à vide, sans jamais bloquer
  }
}

/// Retourne la réponse IA déjà connue pour [input], ou null.
List<PlannerEvent>? aiCacheLookup(String input) {
  final k = _cacheKey(input);
  final hit = _aiCache.remove(k);
  if (hit != null) _aiCache[k] = hit; // on remet en fin (LRU)
  return hit;
}

/// Enregistre [events] comme réponse IA pour [input] (persiste en arrière-plan).
Future<void> aiCacheStore(String input, List<PlannerEvent> events) async {
  if (events.isEmpty) return;
  final k = _cacheKey(input);
  _aiCache.remove(k);
  _aiCache[k] = events;
  while (_aiCache.length > _kAiCacheMax) {
    _aiCache.remove(_aiCache.keys.first);
  }
  try {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kAiCachePrefsKey, jsonEncode(_aiCache.map((k, v) => MapEntry(k, v.map((e) => e.toJson()).toList()))));
  } catch (_) {
    // persistance best-effort : le cache mémoire suffit
  }
}

/// Appelle le fournisseur IA (Gemini ou Mistral) pour parser [input] en JSON.
/// Retourne la liste des événements parsés (vide si échec — jamais d'exception).
/// Une réponse déjà en cache est renvoyée sans consommer de quota.
Future<List<PlannerEvent>> aiParse(String input) async {
  try {
    await _loadAiCache();
    final cached = aiCacheLookup(input);
    if (cached != null) {
      log.info('assistant IA : réponse en cache (0 appel API) pour « $input »');
      return cached;
    }
    if (!aiAvailableNow()) return const [];
    // rate-limit : appels trop rapprochés → on ignore silencieusement
    final now = DateTime.now();
    if (_lastCallAt != null && now.difference(_lastCallAt!).inMilliseconds < kAiMinIntervalMs) {
      return const [];
    }
    _lastCallAt = now;
    _countCall();

    final s = store.settings;
    final key = s.aiApiKey.trim().isNotEmpty ? s.aiApiKey.trim() : kLocalAiKey;
    final provider = s.aiProvider == 'mistral' ? 'mistral' : 'gemini';
    final model = s.aiModel.trim().isNotEmpty ? s.aiModel.trim() : defaultModelFor(provider);
    // garde-fou "jamais payant" : modèle non listé gratuit → refusé, local seul
    if (!isFreeModel(provider, model)) {
      log.warn('assistant IA : modèle payant refusé ($model) — 100 % local');
      return const [];
    }

    final cats = store.categories.map((c) => c.name).join(', ');
    final tomorrow = now.add(const Duration(days: 1));
    String fmt(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final prompt = '''Tu es un parseur d'agenda STRICT. Entrée : « $input ».
Référence : aujourd'hui = ${fmt(now)}, demain = ${fmt(tomorrow)} (${now.toIso8601String()}).
Catégories : $cats.
Réponds UNIQUEMENT un JSON strict :
{"events":[{"title":string,"date":"YYYY-MM-DD","startMinutes":number|null,"endMinutes":number|null,"category":string|null,"priority":0|1|2}]}
- matin=540, midi=720, après-midi=900, soir=1140 ; « pendant 2h » = durée
- startMinutes/endMinutes = minutes depuis minuit, null si tâche sans heure
- NE propose PAS de créneau : le moteur local de Kdenza calcule les trous libres
- category = la catégorie la plus proche, sinon null
- si plusieurs actions dans la phrase, mets plusieurs objets dans "events"''';

    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 5);
    try {
      final HttpClientRequest req;
      if (provider == 'gemini') {
        req = await client.postUrl(Uri.parse('$_kGeminiEndpoint/$model:generateContent?key=$key'));
        req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
          'generationConfig': {'temperature': 0, 'maxOutputTokens': 400, 'responseMimeType': 'application/json'},
        }));
      } else {
        req = await client.postUrl(Uri.parse(_kMistralEndpoint));
        req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
        req.write(jsonEncode({
          'model': model,
          'messages': [
            {'role': 'user', 'content': prompt}
          ],
          'temperature': 0,
          'max_tokens': 400,
        }));
      }
      final resp = await req.close().timeout(kAiTimeout);
      // 429 propre : Retry-After si présent, sinon blocage court (1 h)
      if (resp.statusCode == 429) {
        final retry = resp.headers.value(HttpHeaders.retryAfterHeader);
        DateTime until;
        final secs = int.tryParse(retry ?? '');
        if (secs != null) {
          until = DateTime.now().add(Duration(seconds: secs));
        } else {
          final dateH = resp.headers.value(HttpHeaders.dateHeader);
          until = DateTime.now().add(const Duration(hours: 1));
          log.warn('assistant IA : 429, retry-after absent (date=$dateH)');
        }
        _blockUntil(until);
        log.warn('assistant IA : 429 → indisponible jusqu\'à $until');
        return const [];
      }
      if (resp.statusCode != 200) return const [];
      final raw = await resp.transform(utf8.decoder).join().timeout(kAiTimeout);
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final String content;
      if (provider == 'gemini') {
        content = (((j['candidates'] as List).first as Map<String, dynamic>)['content']
                as Map<String, dynamic>)['parts'][0]['text'] as String;
      } else {
        content = (((j['choices'] as List).first as Map<String, dynamic>)['message']
            as Map<String, dynamic>)['content'] as String;
      }
      final m = RegExp(r'\{[\s\S]*\}').firstMatch(content);
      if (m == null) return const [];
      final p = jsonDecode(m.group(0)!) as Map<String, dynamic>;
      final list = (p['events'] as List?) ?? [p];
      final out = <PlannerEvent>[];
      for (final item in list) {
        try {
          final it = item as Map<String, dynamic>;
          final title = (it['title'] as String?)?.trim() ?? input;
          final date = DateTime.tryParse(it['date'] as String? ?? '') ?? DateTime(now.year, now.month, now.day);
          final start = (it['startMinutes'] as num?)?.toInt();
          final end = (it['endMinutes'] as num?)?.toInt();
          String? categoryId;
          final catName = (it['category'] as String?)?.trim().toLowerCase();
          if (catName != null && catName.isNotEmpty) {
            for (final c in store.categories) {
              if (c.name.toLowerCase() == catName) { categoryId = c.id; break; }
            }
          }
          final ev = PlannerEvent(
            id: 'e_${DateTime.now().microsecondsSinceEpoch}_ai_${out.length}',
            title: title,
            date: date,
            startMinutes: start,
            endMinutes: end != null && end > (start ?? 0) ? end : null,
            categoryId: categoryId,
            priority: (it['priority'] as num?)?.toInt().clamp(0, 2) ?? 0,
            owner: store.settings.profile,
          );
          // sanitizer Dart : la sortie de l'IA est toujours re-normalisée localement
          out.add(sanitizeEvent(ev, categories: store.categories));
        } catch (_) {
          // ignore un élément mal formé
        }
      }
      unawaited(aiCacheStore(input, out)); // mémorise pour la prochaine fois (0 quota)
      return out;
    } finally {
      client.close();
    }
  } catch (_) {
    return const []; // l'IA ne doit jamais faire planter ni bloquer l'app
  }
}
