import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../log.dart';
import '../store.dart';
import 'realtime.dart';
import 'sync_key_local.dart';
import '../i18n.dart';

/// ============================================================================
/// Synchronisation multi-appareils de Kdenza — **optionnelle**, via Supabase
/// (open source, hébergeable en UE, tier gratuit), jamais activée par défaut.
///
/// Modèle : un SEUL snapshot JSON complet par utilisateur (table PostgREST
/// `kdanza_state`), résolu en « dernier écrivain gagne » (last-write-wins sur
/// `updated_at`). Simple, robuste, suffisant pour un usage perso multi-device.
///
/// SQL à exécuter UNE FOIS dans l'éditeur SQL de Supabase (les données restent
/// chiffrées côté serveur, accessibles UNIQUEMENT au propriétaire via RLS) :
///
///   create table if not exists public.kdanza_state (
///     user_id uuid primary key references auth.users(id) on delete cascade,
///     payload jsonb not null,
///     updated_at timestamptz not null default now()
///   );
///   alter table public.kdanza_state enable row level security;
///   create policy "chacun ne voit que son état"
///     on public.kdanza_state for all
///     using (auth.uid() = user_id) with check (auth.uid() = user_id);
///
/// Aucune donnée ne sort du téléphone si la sync est désactivée (défaut).
/// ============================================================================
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  static const _kEnabled = 'kdanza_sync_enabled';
  static const _kEmail = 'kdanza_sync_email';
  static const _kLocalAt = 'kdanza_sync_local_updated_at'; // ISO 8601
  static const _kLastSync = 'kdanza_sync_last_sync'; // ISO 8601

  bool enabled = false;
  String? email;
  String? _token; // JWT en mémoire uniquement (jamais persisté ni logué)
  String? userId;
  DateTime? lastSyncAt;
  String status = ''; // affiché dans les réglages

  Timer? _autoSyncTimer;

  bool get configured => kSupabaseUrl.contains('TON-PROJET') == false && kSupabaseAnonKey.contains('TA-CLE') == false;

  /// Charge l'état persisté (sans le token). Appelé au démarrage de l'app.
  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      enabled = p.getBool(_kEnabled) ?? false;
      email = p.getString(_kEmail);
      final last = p.getString(_kLastSync);
      lastSyncAt = last == null ? null : DateTime.tryParse(last);
    } catch (e) {
      log.warn('sync.load', e);
    }
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kEnabled, enabled);
      if (email != null) await p.setString(_kEmail, email!);
      if (lastSyncAt != null) await p.setString(_kLastSync, lastSyncAt!.toIso8601String());
    } catch (e) {
      log.warn('sync._save', e);
    }
  }

  /// Enregistre qu'une modification locale a eu lieu (horodatée) et programme
  /// une auto-sync différée (debounce 5 s) si la sync est active.
  void noteLocalChange() {
    if (!enabled) return;
    () async {
      try {
        final p = await SharedPreferences.getInstance();
        await p.setString(_kLocalAt, appNow().toIso8601String());
      } catch (e) {
        log.warn('sync.noteLocalChange', e);
      }
    }();
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer(const Duration(seconds: 5), () {
      if (enabled && configured) syncNow();
    });
  }

  DateTime? localUpdatedAt() {
    return null; // lu à la volée depuis les prefs dans syncNow
  }

  /// Crée un compte (email + mot de passe) puis connecte.
  Future<bool> signUp(String email, String password) async {
    final r = await _auth('${_cfg()}/auth/v1/signup', {'email': email, 'password': password});
    final ok = r != null && r['access_token'] != null;
    if (ok) {
      _token = r['access_token'];
      userId = r['user']?['id'];
      this.email = email;
      enabled = true;
      status = T('Compte créé ✓');
      await _save();
      RealtimeService.instance.start(); // écoute live
    }
    return ok;
  }

  /// Connexion email + mot de passe.
  Future<bool> signIn(String email, String password) async {
    final r = await _auth('${_cfg()}/auth/v1/token?grant_type=password', {'email': email, 'password': password});
    final ok = r != null && r['access_token'] != null;
    if (ok) {
      _token = r['access_token'];
      userId = r['user']?['id'];
      this.email = email;
      enabled = true;
      status = T('Connecté ✓');
      await _save();
      RealtimeService.instance.start(); // écoute live
    }
    return ok;
  }

  void signOut() {
    RealtimeService.instance.stop(); // fin de l'écoute live
    _token = null;
    userId = null;
    enabled = false;
    email = null;
    status = T('Déconnecté');
    _save();
  }

  String _cfg() => kSupabaseUrl.replaceAll(RegExp(r'/+$'), '');

  /// Prêt à parler au serveur (configuré + connecté) ? Utilisé par le partage.
  bool get ready => configured && enabled && _token != null && userId != null;

  /// URL de base REST et en-têtes (token compris) exposés pour ShareService.
  String restBase() => _cfg();
  Map<String, String> restHeaders() => _headers;
  String? get uid => userId;

  Map<String, String> get _headers => {
        'apikey': kSupabaseAnonKey,
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  Future<Map<String, dynamic>?> _auth(String url, Map<String, dynamic> body) async {
    if (!configured) {
      status = T('Non configurée (clés Supabase manquantes)');
      return null;
    }
    try {
      final r = await http.post(Uri.parse(url), headers: _headers, body: jsonEncode(body)).timeout(const Duration(seconds: 20));
      if (r.statusCode >= 400) {
        log.warn('sync.auth HTTP ${r.statusCode}');
        status = '${T('Échec connexion (HTTP ')}${r.statusCode})';
        return null;
      }
      return jsonDecode(r.body) as Map<String, dynamic>;
    } catch (e) {
      log.warn(T('sync.auth réseau'), e);
      status = T('Hors ligne — réessaie plus tard');
      return null;
    }
  }

  /// Synchronise maintenant : compare les horodatages, puis upload OU download.
  /// [exportState] / [importState] sont fournis par l'appelant (le store).
  Future<String> syncNow({String Function()? exportState, Future<bool> Function(String)? importState}) async {
    if (!configured) return status = T('Non configurée (clés Supabase dans lib/sync/sync_key_local.dart)');
    if (!enabled || _token == null || userId == null) return status = T('Non connecté');
    try {
      final p = await SharedPreferences.getInstance();
      final localIso = p.getString(_kLocalAt);
      final localAt = localIso == null ? null : DateTime.tryParse(localIso);
      final remote = await _fetchRemote();
      final remoteAt = remote == null ? null : DateTime.tryParse(remote['updated_at'] as String);
      final winner = chooseWinner(localAt, remoteAt);
      if (winner == 'remote' && remote != null) {
        final payload = remote['payload'];
        final raw = payload is String ? payload : jsonEncode(payload);
        final ok = importState != null ? await importState(raw) : false;
        status = ok ? T('Téléchargé depuis un autre appareil ✓') : T('État distant invalide (ignoré)');
      } else if (winner == 'local' && exportState != null) {
        final up = await _upload(exportState());
        status = up ? T('Envoyé vers les autres appareils ✓') : T('Échec envoi');
      } else {
        status = T('Déjà à jour ✓');
      }
      lastSyncAt = appNow();
      await _save();
      return status;
    } catch (e, st) {
      log.error('sync.syncNow', e, st);
      return status = T('Erreur de synchro — l’app reste 100 % fonctionnelle en local');
    }
  }

  /// Décision pure (testable sans réseau) : qui gagne entre local et distant ?
  /// 'local' = envoyer, 'remote' = télécharger, 'none' = rien à faire.
  static String chooseWinner(DateTime? localAt, DateTime? remoteAt) {
    if (localAt == null && remoteAt == null) return 'none';
    if (remoteAt == null) return 'local';
    if (localAt == null) return 'remote';
    if (remoteAt.isAfter(localAt)) return 'remote';
    if (localAt.isAfter(remoteAt)) return 'local';
    return 'none'; // égal → rien à faire
  }

  Future<Map<String, dynamic>?> _fetchRemote() async {
    final r = await http
        .get(Uri.parse('${_cfg()}/rest/v1/kdanza_state?user_id=eq.$userId&select=payload,updated_at'), headers: _headers)
        .timeout(const Duration(seconds: 20));
    if (r.statusCode >= 400) {
      log.warn('sync.fetch HTTP ${r.statusCode}');
      return null;
    }
    final list = jsonDecode(r.body);
    if (list is List && list.isNotEmpty) return list.first as Map<String, dynamic>;
    return null;
  }

  Future<bool> _upload(String stateJson) async {
    final now = appNow().toIso8601String();
    final body = jsonEncode({
      'user_id': userId,
      'payload': jsonDecode(stateJson), // objet, pas chaîne
      'updated_at': now,
    });
    final r = await http.post(
      Uri.parse('${_cfg()}/rest/v1/kdanza_state'),
      headers: {..._headers, 'Prefer': 'resolution=merge-duplicates,return=minimal'},
      body: body,
    ).timeout(const Duration(seconds: 30));
    if (r.statusCode >= 400) {
      log.warn('sync.upload HTTP ${r.statusCode}');
      return false;
    }
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kLocalAt, now);
    } catch (_) {}
    return true;
  }
}
