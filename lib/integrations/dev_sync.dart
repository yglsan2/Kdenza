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
import 'dev_api2.dart';
import '../i18n.dart';

/// Parmi les ids de tâches locales, ceux qui sont des tickets dev (gh-…/lin-…)
/// ET qui ne sont PLUS dans la liste des tickets ouverts → fermés à distance.
List<String> ticketsClosedRemotely(Iterable<String> localDevIds, List<DevTicket> openTickets) {
  final open = openTickets.map((t) => t.id).toSet();
  return localDevIds
      .where((id) => id.startsWith('gh-') || id.startsWith('lin-') || id.startsWith('td-') || id.startsWith('as-') || id.startsWith('jr-') || id.startsWith('no-'))
      .where((id) => !open.contains(id))
      .toList();
}

/// Vrai si au moins un token « extra » (Todoist/Asana/Jira/Notion) est renseigné.
Future<bool> _anyExtraKey() async {
  try {
    final p = await SharedPreferences.getInstance();
    return [DevSyncService.kTodoist, DevSyncService.kAsana, DevSyncService.kJiraToken, DevSyncService.kNotionKey]
        .any((k) => (p.getString(k) ?? '').trim().isNotEmpty);
  } catch (_) {
    return false;
  }
}

class DevSyncService {
  DevSyncService._();
  static final DevSyncService instance = DevSyncService._();

  static const _kGh = 'kdanza_github_pat';
  static const _kLin = 'kdanza_linear_key';
  static const kTodoist = 'kdanza_todoist_token';
  static const kAsana = 'kdanza_asana_pat';
  static const kJiraDomain = 'kdanza_jira_domain';
  static const kJiraEmail = 'kdanza_jira_email';
  static const kJiraToken = 'kdanza_jira_token';
  static const kNotionKey = 'kdanza_notion_key';
  static const kNotionDb = 'kdanza_notion_db';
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
    if (!devConfigured(gh, lin) && !await _anyExtraKey()) {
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
      final open = await fetchAllDevTickets(
        gh: p.getString(_kGh),
        lin: p.getString(_kLin),
        todoist: p.getString(kTodoist),
        asana: p.getString(kAsana),
        jiraDomain: p.getString(kJiraDomain),
        jiraEmail: p.getString(kJiraEmail),
        jiraToken: p.getString(kJiraToken),
        notionKey: p.getString(kNotionKey),
        notionDb: p.getString(kNotionDb),
      );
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
      // synchro inverse : ticket coché « fait » localement → commentaire « fait » côté outil
      try {
        const notifiedKey = 'kdanza_dev_notified';
        final notified = (p.getStringList(notifiedKey) ?? []).toSet();
        for (final e in store.events.where((x) => x.done && (x.id.startsWith('gh-') || x.id.startsWith('lin-')) && !notified.contains(x.id))) {
          final url = e.note.trim();
          var ok = false;
          if (e.id.startsWith('gh-')) {
            ok = await commentOnGithubIssue(p.getString(_kGh) ?? '', url, doneCommentBody(T(e.title)));
          } else {
            ok = await commentOnLinearIssue(p.getString(_kLin) ?? '', e.id.substring(4), doneCommentBody(T(e.title)));
          }
          if (ok) {
            notified.add(e.id);
            log.info('devsync: commentaire « fait » posté pour ${e.id}');
          }
        }
        if (notified.isNotEmpty) await p.setStringList(notifiedKey, notified.toList());
      } catch (e2, st2) {
        log.warn('devsync.notifyDone', e2);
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
