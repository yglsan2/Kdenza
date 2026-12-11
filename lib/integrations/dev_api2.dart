// ============================================================================
// Intégrations DEV supplémentaires (token perso, stocké localement) :
// Todoist, Asana, Jira, Notion — mêmes principes que GitHub/Linear :
//   • parsers JSON en Dart pur (testés unitairement, jamais d'exception) ;
//   • fetchers HTTP via http, enveloppés par Safe.runAsync côté UI ;
//   • les tickets importés deviennent des tâches dédoublonnées (id 'td-…',
//     'as-…', 'jr-…', 'no-…') ; le poll devsync coche le bloc quand le ticket
//     est fermé à distance (voir ticketsClosedRemotely).
// ============================================================================

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../store.dart';

import 'package:http/http.dart' as http;

import '../log.dart';
import 'dev_api.dart';

/// Todoist : tâches ouvertes assignées à l'utilisateur (REST v2).
/// GET https://api.todoist.com/rest/v2/tasks  (Bearer token)
Future<List<DevTicket>> fetchTodoistAssigned(String token) async {
  if (token.trim().isEmpty) return const [];
  try {
    final r = await http.get(
      Uri.parse('https://api.todoist.com/rest/v2/tasks'),
      headers: {'Authorization': 'Bearer ${token.trim()}'},
    ).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      log.warn('todoist: HTTP ${r.statusCode}');
      return const [];
    }
    return parseTodoistTasks(r.body);
  } catch (e, st) {
    log.error('fetchTodoistAssigned', e, st);
    return const [];
  }
}

List<DevTicket> parseTodoistTasks(String body) {
  try {
    final j = jsonDecode(body);
    if (j is! List) return [];
    final out = <DevTicket>[];
    for (final it in j) {
      if (it is! Map<String, dynamic>) continue;
      final id = it['id'];
      final content = it['content']?.toString();
      if (id == null || content == null || content.isEmpty) continue;
      out.add(DevTicket(
        id: 'td-$id',
        service: 'todoist',
        title: content,
        url: 'https://todoist.com/app/task/$id',
        state: 'open',
      ));
    }
    return out;
  } catch (e) {
    log.warn('parseTodoistTasks', e);
    return const [];
  }
}

/// Asana : tâches incomplètes assignées à « me ».
/// GET https://app.asana.com/api/1.0/tasks?assignee=me&completed_since=now&opt_fields=…
Future<List<DevTicket>> fetchAsanaAssigned(String pat) async {
  if (pat.trim().isEmpty) return const [];
  try {
    final q = Uri.encodeComponent('assignee=me&completed_since=now&opt_fields=name,permalink_url,completed,due_on');
    final r = await http.get(
      Uri.parse('https://app.asana.com/api/1.0/tasks?$q'),
      headers: {'Authorization': 'Bearer ${pat.trim()}'},
    ).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      log.warn('asana: HTTP ${r.statusCode}');
      return const [];
    }
    return parseAsanaTasks(r.body);
  } catch (e, st) {
    log.error('fetchAsanaAssigned', e, st);
    return const [];
  }
}

List<DevTicket> parseAsanaTasks(String body) {
  try {
    final j = jsonDecode(body);
    if (j is! Map || j['data'] is! List) return [];
    final out = <DevTicket>[];
    for (final it in j['data'] as List) {
      if (it is! Map<String, dynamic>) continue;
      final id = it['gid'];
      final name = it['name']?.toString();
      if (id == null || name == null || name.isEmpty) continue;
      if (it['completed'] == true) continue;
      out.add(DevTicket(
        id: 'as-$id',
        service: 'asana',
        title: name,
        url: it['permalink_url']?.toString() ?? 'https://app.asana.com/0/$id',
        state: 'open',
      ));
    }
    return out;
  } catch (e) {
    log.warn('parseAsanaTasks', e);
    return const [];
  }
}

/// Jira Cloud : issues assignées à currentUser() et non terminées (JQL).
/// GET https://<domain>.atlassian.net/rest/api/3/search?jql=…  (Basic email:token)
Future<List<DevTicket>> fetchJiraAssigned(String domain, String email, String apiToken) async {
  if (domain.trim().isEmpty || email.trim().isEmpty || apiToken.trim().isEmpty) return const [];
  try {
    final jql = Uri.encodeComponent('assignee=currentUser() AND statusCategory != Done ORDER BY updated DESC');
    final d = domain.trim().replaceAll(RegExp(r'^https?://'), '').replaceAll(RegExp(r'/+$'), '');
    final r = await http.get(
      Uri.parse('https://$d/rest/api/3/search?jql=$jql&maxResults=50&fields=summary,status,updated'),
      headers: {'Authorization': 'Basic ${base64Encode(utf8.encode('${email.trim()}:${apiToken.trim()}'))}'},
    ).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      log.warn('jira: HTTP ${r.statusCode}');
      return const [];
    }
    return parseJiraSearch(r.body, host: d);
  } catch (e, st) {
    log.error('fetchJiraAssigned', e, st);
    return const [];
  }
}

List<DevTicket> parseJiraSearch(String body, {required String host}) {
  try {
    final j = jsonDecode(body);
    if (j is! Map || j['issues'] is! List) return [];
    final out = <DevTicket>[];
    for (final it in j['issues'] as List) {
      if (it is! Map<String, dynamic>) continue;
      final key = it['key']?.toString();
      final fields = it['fields'];
      final summary = fields is Map ? fields['summary']?.toString() : null;
      if (key == null || summary == null || summary.isEmpty) continue;
      final status = fields is Map && fields['status'] is Map ? (fields['status']['name']?.toString() ?? 'open') : 'open';
      out.add(DevTicket(
        id: 'jr-$key',
        service: 'jira',
        title: '$key : $summary',
        url: 'https://$host/browse/$key',
        state: status,
      ));
    }
    return out;
  } catch (e) {
    log.warn('parseJiraSearch', e);
    return const [];
  }
}

/// Notion : pages d'une base de données dont le statut n'est pas « Done ».
/// POST https://api.notion.com/v1/databases/<db>/query  (Bearer integration token)
Future<List<DevTicket>> fetchNotionDb(String token, String databaseId) async {
  if (token.trim().isEmpty || databaseId.trim().isEmpty) return const [];
  try {
    final r = await http.post(
      Uri.parse('https://api.notion.com/v1/databases/${databaseId.trim()}/query'),
      headers: {
        'Authorization': 'Bearer ${token.trim()}',
        'Notion-Version': '2022-06-28',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'filter': {
          'property': 'Status',
          'status': { 'does_not_equal': 'Done' },
        },
        'page_size': 50,
      }),
    ).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      log.warn('notion: HTTP ${r.statusCode}');
      return const [];
    }
    return parseNotionQuery(r.body);
  } catch (e, st) {
    log.error('fetchNotionDb', e, st);
    return const [];
  }
}

/// Extrait le titre d'une page Notion (propriété title, quel que soit son nom).
String? notionPageTitle(Map<String, dynamic> page) {
  final props = page['properties'];
  if (props is! Map<String, dynamic>) return null;
  for (final v in props.values) {
    if (v is Map<String, dynamic> && v['type'] == 'title' && v['title'] is List) {
      final parts = (v['title'] as List).map((t) => t is Map ? (t['plain_text']?.toString() ?? '') : '').join();
      if (parts.isNotEmpty) return parts;
    }
  }
  return null;
}

List<DevTicket> parseNotionQuery(String body) {
  try {
    final j = jsonDecode(body);
    if (j is! Map || j['results'] is! List) return [];
    final out = <DevTicket>[];
    for (final p in j['results'] as List) {
      if (p is! Map<String, dynamic>) continue;
      final id = p['id']?.toString();
      final title = notionPageTitle(p);
      if (id == null || title == null || title.isEmpty) continue;
      out.add(DevTicket(
        id: 'no-$id',
        service: 'notion',
        title: title,
        url: p['url']?.toString() ?? 'https://notion.so/$id',
        state: 'open',
      ));
    }
    return out;
  } catch (e) {
    log.warn('parseNotionQuery', e);
    return const [];
  }
}

/// Tous les tickets ouverts de tous les services configurés (une seule passe).
Future<List<DevTicket>> fetchAllDevTickets({
  String? gh,
  String? lin,
  String? todoist,
  String? asana,
  String? jiraDomain,
  String? jiraEmail,
  String? jiraToken,
  String? notionKey,
  String? notionDb,
}) async {
  final out = <DevTicket>[];
  out.addAll(await fetchGithubAssigned(effectiveGithubPat(gh)));
  out.addAll(await fetchLinearAssigned(effectiveLinearKey(lin)));
  out.addAll(await fetchTodoistAssigned(todoist ?? ''));
  out.addAll(await fetchAsanaAssigned(asana ?? ''));
  out.addAll(await fetchJiraAssigned(jiraDomain ?? '', jiraEmail ?? '', jiraToken ?? ''));
  out.addAll(await fetchNotionDb(notionKey ?? '', notionDb ?? ''));
  // filtre « étiquettes exclues » (réglage) + tri d'import (PR en dernier, puis service, puis titre)
  try {
    final p = await SharedPreferences.getInstance();
    final excluded = splitExcludeLabels(p.getString('kdanza_dev_exclude_labels') ?? store.settings.devExcludeLabels);
    return sortTicketsForImport(filterExcludedLabels(out, excluded));
  } catch (_) {
    return sortTicketsForImport(out);
  }
}


/// Découpe une liste d'étiquettes séparées par des virgules (trim + minuscules). Pure.
List<String> splitExcludeLabels(String s) =>
    [for (final x in s.split(',').map((e) => e.trim().toLowerCase()).where((e) => e.isNotEmpty)) x];

/// Retire les tickets portant une étiquette exclue (comparaison insensible à la casse). Pure.
List<DevTicket> filterExcludedLabels(List<DevTicket> tickets, List<String> excluded) {
  if (excluded.isEmpty) return tickets;
  final ex = excluded.toSet();
  return tickets.where((t) => !t.labels.any((l) => ex.contains(l.toLowerCase()))).toList();
}

/// Tri d'import : issues avant PR, puis service, puis titre. Pure (copie triée).
List<DevTicket> sortTicketsForImport(List<DevTicket> tickets) {
  final out = [...tickets];
  out.sort((a, b) {
    final p = (a.isPr ? 1 : 0).compareTo(b.isPr ? 1 : 0);
    if (p != 0) return p;
    final s = a.service.compareTo(b.service);
    if (s != 0) return s;
    return a.title.compareTo(b.title);
  });
  return out;
}

