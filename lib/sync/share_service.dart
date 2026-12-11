// ============================================================================
// Partage de planning & commentaires — couche au-dessus de [SyncService]
// (même backend Supabase, mêmes identifiants, rien de plus à configurer).
//
// Principe :
//  • le propriétaire génère un CODE d'invitation (8 caractères) ;
//  • un autre utilisateur « rejoint » avec ce code → il voit le planning du
//    propriétaire EN LECTURE SEULE (les événements sont rafraîchis à chaque
//    synchro) et peut laisser des COMMENTAIRES sur chaque événement ;
//  • le propriétaire voit les commentaires et peut révoquer un code.
//
// SQL à exécuter UNE FOIS dans Supabase (en plus du SQL de sync_service.dart) :
//
//   create table if not exists public.kdanza_codes (
//     code text primary key,
//     owner_id uuid not null references auth.users(id) on delete cascade,
//     label text not null default '',
//     created_at timestamptz not null default now()
//   );
//   create table if not exists public.kdanza_members (
//     owner_id uuid not null references auth.users(id) on delete cascade,
//     member_id uuid not null references auth.users(id) on delete cascade,
//     primary key (owner_id, member_id)
//   );
//   create table if not exists public.kdanza_comments (
//     id bigint generated always as identity primary key,
//     owner_id uuid not null references auth.users(id) on delete cascade,
//     event_id text not null,
//     author text not null,
//     body text not null,
//     created_at timestamptz not null default now()
//   );
//   alter table public.kdanza_codes enable row level security;
//   alter table public.kdanza_members enable row level security;
//   alter table public.kdanza_comments enable row level security;
//   -- codes : lecture libre (le code EST le secret), écriture par le proprio
//   create policy "codes lisibles" on public.kdanza_codes for select using (auth.uid() is not null);
//   create policy "codes proprio" on public.kdanza_codes for insert with check (auth.uid() = owner_id);
//   create policy "codes suppr proprio" on public.kdanza_codes for delete using (auth.uid() = owner_id);
//   -- membres : visibles par le proprio et le membre
//   create policy "membres visibles" on public.kdanza_members for select
//     using (auth.uid() = owner_id or auth.uid() = member_id);
//   -- commentaires : proprio + membres peuvent lire et écrire
//   create policy "comm lisibles" on public.kdanza_comments for select using (
//     auth.uid() = owner_id or exists (select 1 from public.kdanza_members m
//       where m.owner_id = kdanza_comments.owner_id and m.member_id = auth.uid()));
//   create policy "comm ecriture" on public.kdanza_comments for insert with check (
//     auth.uid() = owner_id or exists (select 1 from public.kdanza_members m
//       where m.owner_id = kdanza_comments.owner_id and m.member_id = auth.uid()));
//   -- le membre peut LIRE l'état du proprio (planning partagé, lecture seule)
//   create policy "etat lisible par membre" on public.kdanza_state for select using (
//     auth.uid() = user_id or exists (select 1 from public.kdanza_members m
//       where m.owner_id = kdanza_state.user_id and m.member_id = auth.uid()));
//   -- fonction RPC pour rejoindre un planning via son code (évite toute fuite)
//   create or replace function public.kdanza_join(p_code text)
//   returns uuid language sql security definer as $$
//     declare v_owner uuid;
//     begin
//       select owner_id into v_owner from public.kdanza_codes where code = p_code;
//       if v_owner is null then return null; end if;
//       insert into public.kdanza_members (owner_id, member_id) values (v_owner, auth.uid())
//         on conflict do nothing;
//       return v_owner;
//     end $$;
// ============================================================================

import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../log.dart';
import '../models.dart';
import 'sync_service.dart';
import 'merge.dart';
import '../i18n.dart';

/// Un commentaire laissé sur un événement partagé.
class ShareComment {
  const ShareComment({required this.author, required this.body, required this.createdAt});
  final String author;
  final String body;
  final DateTime createdAt;

  factory ShareComment.fromJson(Map<String, dynamic> j) => ShareComment(
        author: (j['author'] ?? '?').toString(),
        body: (j['body'] ?? '').toString(),
        createdAt: DateTime.tryParse((j['created_at'] ?? '').toString()) ?? DateTime(2000),
      );
}

class ShareService {
  ShareService._();
  static final ShareService instance = ShareService._();

  static const _kOwners = 'kdanza_shared_owners'; // JSON: [{id,email}]

  String status = '';

  bool get ready => SyncService.instance.ready;

  /// Génère un code d'invitation (pur, testable) : 8 caractères non ambigus.
  static String makeCode([Random? rng]) {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // sans I/O/0/1
    final r = rng ?? Random.secure();
    return List.generate(8, (_) => alphabet[r.nextInt(alphabet.length)]).join();
  }

  /// Codes valides : normalise en majuscules sans espaces (pur, testable).
  static String normalizeCode(String raw) => raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');

  bool _ok(http.Response r, String what) {
    if (r.statusCode >= 400) {
      log.warn('share.$what HTTP ${r.statusCode}');
      status = '${T('Échec (HTTP ')}${r.statusCode})';
      return false;
    }
    return true;
  }

  Map<String, String> get _h => SyncService.instance.restHeaders();
  String get _base => SyncService.instance.restBase();

  /// Crée un code d'invitation pour MON planning. Renvoie le code ou null.
  Future<String?> createShareCode(String label, {String role = 'read'}) async {
    if (!ready) return null;
    try {
      final code = makeCode();
      var r = await http
          .post(Uri.parse('$_base/rest/v1/kdanza_codes'),
              headers: _h, body: jsonEncode({'code': code, 'owner_id': SyncService.instance.uid, 'label': label, 'role': role}))
          .timeout(const Duration(seconds: 20));
      if (r.statusCode >= 400) {
        // schéma ancien sans colonne role : repli sans le champ
        r = await http
            .post(Uri.parse('$_base/rest/v1/kdanza_codes'),
                headers: _h, body: jsonEncode({'code': code, 'owner_id': SyncService.instance.uid, 'label': label}))
            .timeout(const Duration(seconds: 20));
      }
      if (!_ok(r, 'createCode')) return null;
      status = T('Code créé ✓');
      return code;
    } catch (e) {
      log.warn('share.createCode', e);
      status = T('Hors ligne — réessaie plus tard');
      return null;
    }
  }

  /// Liste MES codes d'invitation actifs.
  Future<List<Map<String, dynamic>>> myCodes() async {
    if (!ready) return [];
    try {
      final r = await http
          .get(Uri.parse('$_base/rest/v1/kdanza_codes?owner_id=eq.${SyncService.instance.uid}&select=code,label,role,created_at&order=created_at.desc'),
              headers: _h)
          .timeout(const Duration(seconds: 20));
      if (!_ok(r, 'myCodes')) return [];
      final l = jsonDecode(r.body);
      return l is List ? l.cast<Map<String, dynamic>>() : [];
    } catch (e) {
      log.warn('share.myCodes', e);
      return [];
    }
  }

  /// Révoque (supprime) un de mes codes.
  Future<bool> revokeCode(String code) async {
    if (!ready) return false;
    try {
      final r = await http
          .delete(Uri.parse('$_base/rest/v1/kdanza_codes?code=eq.${Uri.encodeComponent(normalizeCode(code))}'), headers: _h)
          .timeout(const Duration(seconds: 20));
      return _ok(r, 'revokeCode');
    } catch (e) {
      log.warn('share.revokeCode', e);
      return false;
    }
  }

  /// Rejoint le planning d'un propriétaire via son code. Renvoie l'owner_id.
  Future<String?> joinWithCode(String code) async {
    if (!ready) return null;
    final c = normalizeCode(code);
    if (c.length < 4) {
      status = T('Code trop court');
      return null;
    }
    try {
      final r = await http
          .post(Uri.parse('$_base/rest/v1/rpc/kdanza_join'),
              headers: _h, body: jsonEncode({'p_code': c}))
          .timeout(const Duration(seconds: 20));
      if (!_ok(r, 'join')) return null;
      final ownerId = r.body.replaceAll('"', '').trim();
      if (ownerId.isEmpty || ownerId == 'null') {
        status = T('Code invalide ✗');
        return null;
      }
      await _addOwner(ownerId);
      status = T('Planning rejoint ✓');
      return ownerId;
    } catch (e) {
      log.warn('share.join', e);
      status = T('Hors ligne — réessaie plus tard');
      return null;
    }
  }

  /// Quitte un planning partagé (me retire de la liste des membres).
  Future<bool> leaveShare(String ownerId) async {
    if (!ready) return false;
    try {
      final r = await http
          .delete(Uri.parse('$_base/rest/v1/kdanza_members?owner_id=eq.$ownerId&member_id=eq.${SyncService.instance.uid}'),
              headers: _h)
          .timeout(const Duration(seconds: 20));
      final ok = _ok(r, 'leave');
      if (ok) await _removeOwner(ownerId);
      return ok;
    } catch (e) {
      log.warn('share.leave', e);
      return false;
    }
  }

  Future<List<Map<String, String>>> sharedOwners() async {
    _ownersCache.clear();
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_kOwners);
      if (raw == null) return [];
      final l = jsonDecode(raw);
      if (l is! List) return [];
      final list = l.whereType<Map<String, dynamic>>().map((m) => m.map((k, v) => MapEntry(k.toString(), v.toString()))).toList();
      _ownersCache.addAll(list);
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<void> _addOwner(String ownerId) async {
    final list = await sharedOwners();
    if (list.any((o) => o['id'] == ownerId)) return;
    list.add({'id': ownerId, 'email': ''});
    final p = await SharedPreferences.getInstance();
    await p.setString(_kOwners, jsonEncode(list));
  }

  Future<void> _removeOwner(String ownerId) async {
    final list = await sharedOwners();
    list.removeWhere((o) => o['id'] == ownerId);
    final p = await SharedPreferences.getInstance();
    await p.setString(_kOwners, jsonEncode(list));
  }

  /// Télécharge les plannings partagés (lecture seule) et rend les événements
  /// via [onEvents]. Renvoie le nombre de plannings rafraîchis.
  Future<int> pullShared({required void Function(String ownerId, List<PlannerEvent>) onEvents, String? onlyOwnerId}) async {
    if (!ready) return 0;
    var n = 0;
    for (final o in await sharedOwners()) {
      if (onlyOwnerId != null && o['id'] != onlyOwnerId) continue;
      try {
        final r = await http
            .get(Uri.parse('$_base/rest/v1/kdanza_state?user_id=eq.${o['id']}&select=payload'), headers: _h)
            .timeout(const Duration(seconds: 20));
        if (!_ok(r, 'pull')) continue;
        final l = jsonDecode(r.body);
        if (l is! List || l.isEmpty) continue;
        final payload = l.first['payload'];
        final raw = payload is String ? payload : jsonEncode(payload);
        final map = jsonDecode(raw);
        if (map is! Map || map['events'] is! List) continue;
        final events = (map['events'] as List)
            .whereType<Map<String, dynamic>>()
            .map((e) {
              try {
                return PlannerEvent.fromJson(e);
              } catch (_) {
                return null;
              }
            })
            .whereType<PlannerEvent>()
            .toList();
        onEvents(o['id']!, events);
        n++;
      } catch (e) {
        log.warn('share.pull', e);
      }
    }
    status = n > 0 ? '$n${T(' planning(s) partagé(s) à jour ✓')}' : T('Rien de neuf');
    return n;
  }

  /// Commentaires d'un événement partagé.
  Future<List<ShareComment>> commentsFor(String ownerId, String eventId) async {
    if (!ready) return [];
    try {
      final r = await http
          .get(Uri.parse('$_base/rest/v1/kdanza_comments?owner_id=eq.$ownerId&event_id=eq.${Uri.encodeComponent(eventId)}&select=author,body,created_at&order=created_at'),
              headers: _h)
          .timeout(const Duration(seconds: 20));
      if (!_ok(r, 'comments')) return [];
      final l = jsonDecode(r.body);
      if (l is! List) return [];
      return l.whereType<Map<String, dynamic>>().map(ShareComment.fromJson).toList();
    } catch (e) {
      log.warn('share.commentsFor', e);
      return [];
    }
  }

  /// Ajoute un commentaire sur un événement partagé.
  Future<bool> addComment(String ownerId, String eventId, String body) async {
    if (!ready || body.trim().isEmpty) return false;
    try {
      final r = await http
          .post(Uri.parse('$_base/rest/v1/kdanza_comments'), headers: _h, body: jsonEncode({
            'owner_id': ownerId,
            'event_id': eventId,
            'author': SyncService.instance.email ?? T('invité'),
            'body': body.trim(),
          }))
          .timeout(const Duration(seconds: 20));
      final ok = _ok(r, 'addComment');
      if (ok) status = T('Commentaire envoyé ✓');
      return ok;
    } catch (e) {
      log.warn('share.addComment', e);
      return false;
    }
  }
  /// Cache en mémoire des propriétaires rejoints (rempli par [sharedOwners]).
  final List<Map<String, String>> _ownersCache = [];

  /// ids des plannings partagés rejoints, en mémoire (pour le filtre realtime). Sync.
  List<String> cachedOwnerIds() => [for (final o in _ownersCache) if (o['id'] != null) o['id']!];

  /// Rôle du membre courant sur le planning de [ownerId] : 'edit' ou 'read' (défaut).
  /// Best-effort : hors ligne ou schéma ancien → 'read'.
  Future<String> roleOf(String ownerId) async {
    if (!ready) return 'read';
    try {
      final r = await http
          .get(Uri.parse('$_base/rest/v1/kdanza_members?owner_id=eq.$ownerId&member_id=eq.${SyncService.instance.uid}&select=role'),
              headers: _h)
          .timeout(const Duration(seconds: 15));
      if (!_ok(r, 'role')) return 'read';
      final l = jsonDecode(r.body);
      if (l is! List || l.isEmpty) return 'read';
      final role = ((l.first as Map)['role'])?.toString();
      return role == 'edit' ? 'edit' : 'read';
    } catch (e) {
      log.warn('share.roleOf', e);
      return 'read';
    }
  }

  /// Pousse UN événement modifié vers le planning du proprio (édition collaborative).
  /// Le proprio fusionne en latest-wins (modifiedAt). Best-effort, jamais d'exception.
  Future<bool> pushEventToOwner(String ownerId, PlannerEvent e) async {
    if (!ready) return false;
    try {
      final r = await http
          .get(Uri.parse('$_base/rest/v1/kdanza_state?user_id=eq.$ownerId&select=payload'), headers: _h)
          .timeout(const Duration(seconds: 20));
      if (!_ok(r, 'pushEvent.get')) return false;
      final l = jsonDecode(r.body);
      if (l is! List || l.isEmpty) return false;
      final payload = l.first['payload'];
      final raw = payload is String ? payload : jsonEncode(payload);
      final map = jsonDecode(raw);
      if (map is! Map) return false;
      final events = (map['events'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((x) {
            try {
              return PlannerEvent.fromJson(x);
            } catch (_) {
              return null;
            }
          })
          .whereType<PlannerEvent>()
          .toList();
      final merged = mergeEventLists(events, [e]);
      map['events'] = [for (final x in merged) x.toJson()];
      final up = await http
          .post(Uri.parse('$_base/rest/v1/kdanza_state'),
              headers: {..._h, 'Prefer': 'resolution=merge-duplicates,return=minimal'},
              body: jsonEncode({'user_id': ownerId, 'payload': map, 'updated_at': DateTime.now().toUtc().toIso8601String()}))
          .timeout(const Duration(seconds: 30));
      return up.statusCode < 400;
    } catch (err) {
      log.warn('share.pushEvent', err);
      return false;
    }
  }
}
