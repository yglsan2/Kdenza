// ============================================================================
// Synchronisation LIVE (temps réel) via Supabase Realtime (websocket).
//
// Dès qu'un autre appareil du même compte écrit son état (table kdanza_state),
// le serveur pousse un événement « postgres_changes » → Kdenza retélécharge
// immédiatement (debounce 1,5 s). Zéro polling, conso mini.
//
// SQL à exécuter UNE FOIS dans Supabase (en plus du SQL de sync_service.dart) :
//   alter table public.kdanza_state replica identity full;
//   alter publication supabase_realtime add table public.kdanza_state;
//
// Le parsing des messages est en Dart pur (parseRealtimeMessage, testé).
// Toute erreur réseau est absorbée : la sync périodique (syncNow) reste le
// filet de sécurité, l'app ne bloque jamais.
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../log.dart';
import 'sync_key_local.dart';
import 'sync_service.dart';
import 'share_service.dart';
import '../i18n.dart';

/// Un changement reçu sur la table kdanza_state.
class RealtimeChange {
  const RealtimeChange({required this.eventType, required this.commitTimestamp, required this.record, required this.userId});
  final String eventType; // INSERT | UPDATE | DELETE
  final String commitTimestamp;
  final Map<String, dynamic> record;
  final String userId; // propriétaire de la ligne changée (moi ou un planning rejoint)
}

/// Parse un message brut du canal Realtime (pur, testable). Renvoie null si le
/// message n'est pas un changement pertinent (phx_reply, heartbeat, autre table).
RealtimeChange? parseRealtimeMessage(String msg) {
  try {
    final j = jsonDecode(msg);
    if (j is! Map || j['event'] != 'postgres_changes') return null;
    final data = j['payload']?['data'];
    if (data is! Map || data['table'] != 'kdanza_state') return null;
    final record = data['record'];
    if (record is! Map) return null;
    return RealtimeChange(
      eventType: (data['eventType'] ?? '').toString(),
      commitTimestamp: (data['commit_timestamp'] ?? '').toString(),
      record: record.cast<String, dynamic>(),
      userId: (record['user_id'] ?? '').toString(),
    );
  } catch (_) {
    return null; // message malformé : ignoré
  }
}

class RealtimeService {
  RealtimeService._();
  static final RealtimeService instance = RealtimeService._();

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _debounce;
  bool _started = false;

  /// Appelé (debounced) à chaque changement distant reçu.
  void Function()? onRemoteChange;

  /// Appelé (debounced) avec le user_id du propriétaire changé (moi OU un planning partagé rejoint).
  void Function(String userId)? onRemoteEvent;

  bool get running => _started && _channel != null;

  /// URL websocket déduite de l'URL Supabase : https://x.supabase.co → wss://x.supabase.co
  static String wsUrl() {
    final rest = kSupabaseUrl.replaceAll(RegExp(r'/+$'), '');
    final host = rest.replaceFirst('https://', 'wss://').replaceFirst('http://', 'wss://');
    return '$host/realtime/v1/websocket?apikey=$kSupabaseAnonKey&vsn=1.0.0';
  }

  /// Démarre l'écoute live si la sync est prête. Sans compte → no-op.
  void start() {
    final sync = SyncService.instance;
    if (!sync.ready || _started) return;
    _started = true;
    try {
      _channel = WebSocketChannel.connect(Uri.parse(wsUrl()));
      // phx_join : abonnement aux changements de MA ligne kdanza_state
      final join = jsonEncode({
        'topic': 'realtime:public:kdanza_state',
        'event': 'phx_join',
        'join_ref': '1',
        'ref': '1',
        'payload': {
          'config': {
            'postgres_changes': [
              {'event': '*', 'schema': 'public', 'table': 'kdanza_state', 'filter': _stateFilter(sync.uid ?? '')}
            ],
            'publication': 'supabase_realtime',
          },
        },
      });
      _channel!.sink.add(join);
      _sub = _channel!.stream.listen(_onMessage, onError: (e) {
        log.warn('realtime.stream', e);
        _reconnectLater();
      });
      log.info('realtime: écoute live démarrée');
    } catch (e) {
      log.warn('realtime.start', e);
      _started = false;
    }
  }

  /// Filtre realtime : ma ligne + celles des plannings partagés rejoints (édition collaborative live).
  static String _stateFilter(String ownUid) {
    final ids = <String>[ownUid];
    try {
      ids.addAll(ShareService.instance.cachedOwnerIds());
    } catch (_) {}
    return 'user_id=in.(${ids.where((x) => x.isNotEmpty).join(',')})';
  }

  void _onMessage(dynamic msg) {
    final change = parseRealtimeMessage(msg.toString());
    if (change == null) return; // phx_reply / heartbeat / autre table
    if (change.eventType == 'DELETE') return; // suppression distante = handled par syncNow
    log.info('${T('realtime: changement reçu (')}${change.eventType}${T(') → retéléchargement')}');
    // debounce : plusieurs écritures rapides → un seul retéléchargement
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1500), () {
      final cb = onRemoteChange;
      if (cb != null) {
        try {
          cb();
        } catch (e, st) {
          log.error('realtime.callback', e, st);
        }
      }
      final cb2 = onRemoteEvent;
      if (cb2 != null) {
        try {
          cb2(change.userId);
        } catch (e, st) {
          log.error('realtime.callbackEvent', e, st);
        }
      }
    });
  }

  void _reconnectLater() {
    if (!_started) return;
    Timer(const Duration(seconds: 10), () {
      if (_started && SyncService.instance.ready) {
        stop();
        start();
      }
    });
  }

  /// Arrête l'écoute live (déconnexion / arrêt).
  void stop() {
    _started = false;
    _debounce?.cancel();
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }
}
