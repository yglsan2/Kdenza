// ============================================================================
// Auto-cochage dev : si un ticket GitHub/Linear importé en tâche Kdenza passe
// « done » côté outil (il disparaît de la liste des issues ouvertes assignées),
// le bloc Kdenza correspondant est coché automatiquement (done = true).
//
// Poll léger (toutes les 5 min, uniquement si un token est configuré, et
// uniquement quand l'app est au premier plan) — jamais de batterie explosée.
// La décision est en Dart pur (ticketsClosedRemotely, testée).
// ============================================================================

import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../log.dart';
import '../store.dart';
import 'dev_api.dart';
import '../i18n.dart';

/// Parmi les ids de tâches locales, ceux qui sont des tickets dev (gh-…/lin-…)
/// ET qui ne sont PLUS dans la liste des tickets ouverts → fermés à distance.
List<String> ticketsClosedRemotely(Iterable<String> localDevIds, List<DevTicket> openTickets) {
  final open = openTickets.map((t) => t.id).toSet();
  return localDevIds
      .where((id) => id.startsWith('gh-') || id.startsWith('lin-'))
      .where((id) => !open.contains(id))
      .toList();
}

class DevSyncService {
  DevSyncService._();
  static final DevSyncService instance = DevSyncService._();

  static const _kGh = 'kdanza_github_pat';
  static const _kLin = 'kdanza_linear_key';
  static const Duration pollInterval = Duration(minutes: 5);

  Timer? _timer;
  PlannerStore? _store;
  bool _busy = false;

  /// Démarre le poll (no-op si aucun token configuré).
  Future<void> start(PlannerStore store) async {
    _store = store;
    String? gh, lin;
    try {
      final p = await SharedPreferences.getInstance();
      gh = p.getString(_kGh);
      lin = p.getString(_kLin);
    } catch (_) {}
    if (!devConfigured(gh, lin)) {
      log.info('devsync: aucun token → auto-cochage désactivé');
      return;
    }
    _timer?.cancel();
    _timer = Timer.periodic(pollInterval, (_) => _poll());
    log.info('${T('devsync: poll auto-cochage démarré (toutes les ')}${pollInterval.inMinutes} min)');
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Un cycle de poll : récupère les tickets ouverts, coche les blocs fermés.
  Future<int> _poll() async {
    final store = _store;
    if (store == null || _busy) return 0;
    _busy = true;
    try {
      final p = await SharedPreferences.getInstance();
      final gh = effectiveGithubPat(p.getString(_kGh));
      final lin = effectiveLinearKey(p.getString(_kLin));
      final open = [...await fetchGithubAssigned(gh), ...await fetchLinearAssigned(lin)];
      final localIds = store.events.where((e) => !e.done).map((e) => e.id);
      final closed = ticketsClosedRemotely(localIds, open);
      var n = 0;
      for (final id in closed) {
        final e = store.events.where((x) => x.id == id).firstOrNull;
        if (e != null && !e.done) {
          await store.updateEvent(e.copyWith(done: true));
          log.info('devsync: ticket $id${T(' fermé à distance → bloc « ')}${e.title}${T(' » coché ✓')}');
          n++;
        }
      }
      return n;
    } catch (e, st) {
      log.error('devsync.poll', e, st); // panne réseau/API : on réessaiera au prochain cycle
      return 0;
    } finally {
      _busy = false;
    }
  }
}
