// ============================================================================
// Intégrations DEV avec token perso (PAT) : import des tickets/issue ASSIGNÉS
// depuis GitHub et Linear, avec le VRAI titre (appel API), l'URL et le statut.
//
//  • GitHub  : GET api.github.com/search/issues?q=assignee:@me is:open
//              (PAT « repo » en en-tête Authorization: Bearer …)
//  • Linear  : POST api.linear.app/graphql, requête GraphQL viewer.assignedIssues
//              (clé lin_api_… en en-tête Authorization directe)
//
// Les parsers (parseGithubIssues / parseLinearIssues / githubRepoName) sont en
// Dart pur et testés unitairement. Les appels réseau passent par Safe.runAsync
// côté UI : une panne réseau ne bloque jamais l'app.
// ============================================================================

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../log.dart';
import '../models.dart';
import 'dev_key_local.dart';
import 'links.dart';

/// Un ticket/issue distant (GitHub ou Linear).
class DevTicket {
  const DevTicket({required this.id, required this.service, required this.title, required this.url, required this.state, this.isPr = false, this.labels = const []});
  final String id;
  final String service; // 'github' | 'linear'
  final String title;
  final String url;
  final String state;
  final bool isPr;
  final List<String> labels; // étiquettes (GitHub/Linear/…) pour filtrer l'import

  String get emoji => switch (service) {
        'github' => isPr ? '🔀' : '🐙',
        'linear' => '🌀',
        'todoist' => '✅',
        'asana' => '🔺',
        'jira' => '🔷',
        'notion' => '📓',
        _ => '🎫',
      };

  /// Convertit en tâche Kdenza (tâche du jour, dédoublonnée par id via le store).
  PlannerEvent toTask(DateTime day, {String owner = 'moi'}) => PlannerEvent(
        id: id, // 'gh-<id>' / 'lin-<identifier>' → dédoublonnage à l'import
        title: title,
        date: day,
        note: url,
        emoji: emoji,
        owner: owner,
      );
}

/// Extrait le nom du dépôt depuis une URL d'API GitHub
/// (https://api.github.com/repos/owner/repo → « owner/repo »).
String githubRepoName(String repositoryUrl) {
  final m = RegExp(r'/repos/([^/]+/[^/]+)').firstMatch(repositoryUrl);
  return m?.group(1) ?? 'repo';
}

/// Parse la réponse de l'API GitHub search/issues (pure, testable).
List<DevTicket> parseGithubIssues(String body) {
  try {
    final j = jsonDecode(body);
    if (j is! Map || j['items'] is! List) return [];
    final out = <DevTicket>[];
    for (final it in j['items'] as List) {
      if (it is! Map<String, dynamic>) continue;
      final id = it['id'];
      final title = it['title']?.toString();
      final url = it['html_url']?.toString();
      if (id == null || title == null || url == null) continue;
      final repo = githubRepoName(it['repository_url']?.toString() ?? '');
      final isPr = it.containsKey('pull_request');
      final number = url.split('/').last; // n° d'issue/PR dans l'URL html
      out.add(DevTicket(
        id: 'gh-$id',
        service: 'github',
        title: isPr ? '$repo PR #$number : $title' : '$repo #$number : $title',
        url: url,
        state: it['state']?.toString() ?? 'open',
        isPr: isPr,
        labels: [for (final l in (it['labels'] as List? ?? const [])) if (l is Map && l['name'] != null) l['name'].toString()],
      ));
    }
    return out;
  } catch (e) {
    log.warn('dev.parseGithub', e);
    return [];
  }
}

/// Parse la réponse GraphQL de Linear (viewer.assignedIssues, pure, testable).
/// Ne garde que les issues ouvertes (state.type nin completed/canceled).
List<DevTicket> parseLinearIssues(String body) {
  try {
    final j = jsonDecode(body);
    // chaîne null-safe en plusieurs étapes (jsonDecode renvoie du dynamic)
    final data = (j is Map) ? j['data'] : null;
    final viewer = (data is Map) ? data['viewer'] : null;
    final assigned = (viewer is Map) ? viewer['assignedIssues'] : null;
    final nodes = (assigned is Map) ? assigned['nodes'] : null;
    if (nodes is! List) return [];
    final out = <DevTicket>[];
    for (final n in nodes) {
      if (n is! Map<String, dynamic>) continue;
      final identifier = n['identifier']?.toString();
      final title = n['title']?.toString();
      final url = n['url']?.toString();
      if (identifier == null || title == null) continue;
      final stateType = ((n['state'] as Map?)?['type'])?.toString() ?? 'started';
      if (stateType == 'completed' || stateType == 'canceled') continue; // fermés = retirés
      out.add(DevTicket(
        id: 'lin-$identifier',
        service: 'linear',
        title: '$identifier : $title',
        url: url ?? 'https://linear.app/issue/$identifier',
        state: ((n['state'] as Map?)?['name'])?.toString() ?? stateType,
        labels: [for (final l in (((n['labels'] as Map?)?['nodes']) as List? ?? const [])) if (l is Map && l['name'] != null) l['name'].toString()],
      ));
    }
    return out;
  } catch (e) {
    log.warn('dev.parseLinear', e);
    return [];
  }
}

/// Appelle l'API GitHub « issues assignées à moi, ouvertes ». PAT requis.
Future<List<DevTicket>> fetchGithubAssigned(String pat) async {
  if (pat.trim().isEmpty) return [];
  final r = await http
      .get(
        Uri.parse('https://api.github.com/search/issues?q=${Uri.encodeComponent('assignee:@me is:open')}&per_page=50&sort=updated'),
        headers: {
          'Authorization': 'Bearer ${pat.trim()}',
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      )
      .timeout(const Duration(seconds: 20));
  if (r.statusCode >= 400) {
    log.warn('dev.github HTTP ${r.statusCode}');
    return [];
  }
  return parseGithubIssues(r.body);
}

/// Appelle l'API Linear (GraphQL) « issues assignées au viewer ». Clé lin_api_ requise.
Future<List<DevTicket>> fetchLinearAssigned(String apiKey) async {
  if (apiKey.trim().isEmpty) return [];
  const query = r'''{ viewer { assignedIssues(first: 50, orderBy: updatedAt) { nodes {
    identifier title url state { name type } } } } }''';
  final r = await http
      .post(Uri.parse('https://api.linear.app/graphql'),
          headers: {'Authorization': apiKey.trim(), 'Content-Type': 'application/json'},
          body: jsonEncode({'query': query}))
      .timeout(const Duration(seconds: 20));
  if (r.statusCode >= 400) {
    log.warn('dev.linear HTTP ${r.statusCode}');
    return [];
  }
  return parseLinearIssues(r.body);
}

/// Token effectif : préférence utilisateur (réglages) > constante locale compilée.
String effectiveGithubPat(String? pref) => (pref != null && pref.trim().isNotEmpty) ? pref.trim() : kLocalGithubPat.trim();
String effectiveLinearKey(String? pref) => (pref != null && pref.trim().isNotEmpty) ? pref.trim() : kLocalLinearKey.trim();

/// Les deux services sont-ils configurés (au moins un token) ?
bool devConfigured(String? ghPref, String? linPref) =>
    effectiveGithubPat(ghPref).isNotEmpty || effectiveLinearKey(linPref).isNotEmpty;

/// Emoji du service pour l'affichage (réexport de links.dart pour widge pratique).
String serviceEmoji(String service) => classifyUrl(service == 'github' ? 'https://github.com/x' : 'https://linear.app/x').emoji;


/// Référence « owner/repo + n° » extraite d'une URL GitHub d'issue/PR. Pure.
({String repo, String number})? parseGithubIssueRef(String url) {
  final m = RegExp(r'github\.com/([^/]+/[^/]+)/(?:issues|pull)/(\d+)').firstMatch(url);
  if (m == null) return null;
  return (repo: m.group(1)!, number: m.group(2)!);
}

/// Corps du commentaire posté quand un ticket est coché « fait » dans Kdenza. Pure.
String doneCommentBody(String title) => '✅ Terminé depuis Kdenza : $title';

/// Poste un commentaire sur une issue/PR GitHub (token PAT). Best-effort, jamais d'exception.
Future<bool> commentOnGithubIssue(String pat, String issueUrl, String body) async {
  try {
    final ref = parseGithubIssueRef(issueUrl);
    if (ref == null || pat.trim().isEmpty) return false;
    final r = await http
        .post(
          Uri.parse('https://api.github.com/repos/${ref.repo}/issues/${ref.number}/comments'),
          headers: {'Authorization': 'Bearer ${pat.trim()}', 'Accept': 'application/vnd.github+json'},
          body: jsonEncode({'body': body}),
        )
        .timeout(const Duration(seconds: 20));
    return r.statusCode == 201;
  } catch (e) {
    log.warn('dev.commentGithub', e);
    return false;
  }
}

/// Poste un commentaire sur une issue Linear (clé API). Best-effort, jamais d'exception.
Future<bool> commentOnLinearIssue(String apiKey, String identifier, String body) async {
  try {
    if (apiKey.trim().isEmpty || identifier.isEmpty) return false;
    final q = await http
        .post(Uri.parse('https://api.linear.app/graphql'),
            headers: {'Authorization': apiKey.trim(), 'Content-Type': 'application/json'},
            body: jsonEncode({'query': '{ issue(id: "$identifier") { id } }'}))
        .timeout(const Duration(seconds: 20));
    final qj = jsonDecode(q.body);
    final data = (qj is Map) ? qj['data'] : null;
    final issue = (data is Map) ? data['issue'] : null;
    final issueId = (issue is Map) ? issue['id']?.toString() : null;
    if (issueId == null) return false;
    final m = await http
        .post(Uri.parse('https://api.linear.app/graphql'),
            headers: {'Authorization': apiKey.trim(), 'Content-Type': 'application/json'},
            body: jsonEncode({
              'query': 'mutation(\$id: String!, \$body: String!) { commentCreate(input: { issueId: \$id, body: \$body }) { success } }',
              'variables': {'id': issueId, 'body': body},
            }))
        .timeout(const Duration(seconds: 20));
    return m.statusCode == 200;
  } catch (e) {
    log.warn('dev.commentLinear', e);
    return false;
  }
}

