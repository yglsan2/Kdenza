// ============================================================================
import '../i18n.dart';
// Intégrations LÉGÈRES (pas de mini-Jira dans l'agenda) :
//
//  • VISIO : génération de lien en un clic (Google Meet, Zoom, Microsoft
//    Teams) + détection auto des liens visio collés dans le texte + bouton
//    « Rejoindre » sur le bloc. Tampon de 10 min après l'appel (option).
//  • DEV / COLLAB : coller l'URL d'une issue GitHub, d'une MR GitLab, d'un
//    ticket Linear, d'un ticket Jira, d'un message Slack ou d'une page Notion
//    → Kdenza crée la tâche avec le bon emoji, le bon titre extrait de l'URL
//    et le lien en note. (L'API OAuth de chaque outil reste une option later.)
//
// Tout est en Dart pur (testable hors ligne) : detectLink / titleFromUrl.
// ============================================================================

/// Service reconnu à partir d'une URL.
class LinkInfo {
  const LinkInfo({required this.service, required this.url, required this.emoji, required this.label});
  final String service; // 'meet' | 'zoom' | 'teams' | 'github' | 'gitlab' | 'linear' | 'jira' | 'slack' | 'notion' | 'link'
  final String url;
  final String emoji;
  final String label;

  bool get isVideo => service == 'meet' || service == 'zoom' || service == 'teams';
}

/// Extrait la première URL http(s) d'un texte, ou null.
String? extractUrl(String text) {
  final m = RegExp(r'https?://\S+').firstMatch(text);
  if (m == null) return null;
  // tronque les ponctuations finales parasites (.,;:!?)]"')
  return m
      .group(0)!
      .replaceAll(RegExp(r'[.,;:!?)\]]+$'), '')
      .replaceAll('"', '')
      .replaceAll("'", '');
}

/// Classifie une URL : service + emoji + libellé. Inconnu → 'link' 🔗.
LinkInfo classifyUrl(String url) {
  final u = url.toLowerCase();
  String svc;
  String emoji;
  String label;
  if (u.contains('meet.google.com')) {
    svc = 'meet'; emoji = '🎥'; label = T('Google Meet');
  } else if (u.contains('zoom.us')) {
    svc = 'zoom'; emoji = '🎥'; label = 'Zoom';
  } else if (u.contains('teams.microsoft.com') || u.contains('teams.live.com') || u.startsWith('msteams://')) {
    svc = 'teams'; emoji = '🎥'; label = T('Microsoft Teams');
  } else if (u.contains('github.com')) {
    svc = 'github'; emoji = '🐙'; label = 'GitHub';
  } else if (u.contains('gitlab')) {
    svc = 'gitlab'; emoji = '🦊'; label = 'GitLab';
  } else if (u.contains('linear.app')) {
    svc = 'linear'; emoji = '🌀'; label = 'Linear';
  } else if (u.contains('atlassian.net') || u.contains('jira')) {
    svc = 'jira'; emoji = '🎫'; label = 'Jira';
  } else if (u.contains('slack.com')) {
    svc = 'slack'; emoji = '💬'; label = 'Slack';
  } else if (u.contains('notion.so') || u.contains('notion.site')) {
    svc = 'notion'; emoji = '📝'; label = 'Notion';
  } else {
    svc = 'link'; emoji = '🔗'; label = 'Lien';
  }
  return LinkInfo(service: svc, url: url, emoji: emoji, label: label);
}

/// Détecte un lien dans un texte libre (titre + note) et le classifie.
LinkInfo? detectLink(String text) {
  final url = extractUrl(text);
  return url == null ? null : classifyUrl(url);
}

/// Génère un lien de visioconférence « nouveau meeting » en un clic.
/// - Meet : https://meet.google.com/new crée une réunion instantanée.
/// - Zoom : https://zoom.us/start/videomeeting lance une réunion immédiate.
/// - Teams : page publique de création de réunion (compte Microsoft requis).
String newMeetingLink(String service) {
  switch (service) {
    case 'meet':
      return 'https://meet.google.com/new';
    case 'zoom':
      return 'https://zoom.us/start/videomeeting';
    case 'teams':
      return 'https://teams.live.com/meet/';
    default:
      return '';
  }
}

/// Extrait un titre lisible depuis l'URL d'un ticket/issue/page :
///  - GitHub  github.com/owner/repo/issues/42   → « repo #42 »
///            github.com/owner/repo/pull/7       → « repo PR #7 »
///  - GitLab  gitlab.com/grp/repo/-/issues/42   → « repo #42 »
///            gitlab.com/grp/repo/-/merge_requests/7 → « repo MR !7 »
///  - Linear  linear.app/ws/team/issue/ABC-42/… → « ABC-42 »
///  - Jira    …/browse/PROJ-42                 → « PROJ-42 »
///  - Slack   slack.com/archives/C0123         → « Slack #C0123 »
///  - Notion  notion.so/Page-Title-0123…       → « Page Title » (slug nettoyé)
/// Renvoie null si rien d'intéressant (l'URL seule fera le titre).
String? titleFromUrl(String url) {
  final info = classifyUrl(url);
  final path = Uri.tryParse(url)?.path ?? url;
  final seg = path.split('/').where((s) => s.isNotEmpty).toList();
  switch (info.service) {
    case 'github':
      if (seg.length >= 4 && seg[2] == 'issues') return '${seg[0]}/${seg[1]} #${seg[3]}';
      if (seg.length >= 4 && seg[2] == 'pull') return '${seg[0]}/${seg[1]} PR #${seg[3]}';
      if (seg.length >= 2) return '${seg[0]}/${seg[1]}';
      return 'GitHub';
    case 'gitlab':
      final i = seg.indexOf('-');
      final repo = i >= 2 ? seg[i - 1] : (seg.length >= 2 ? seg[1] : 'projet');
      final kindIdx = seg.indexWhere((s) => s == 'issues' || s == 'merge_requests');
      if (kindIdx >= 0 && kindIdx + 1 < seg.length) {
        final n = seg[kindIdx + 1];
        return seg[kindIdx] == 'issues' ? '$repo #$n' : '$repo MR !$n';
      }
      return repo;
    case 'linear':
      final i = seg.indexWhere((s) => s == 'issue' && seg.length > seg.indexOf(s) + 1);
      if (i >= 0) return seg[i + 1]; // ex. ABC-42
      return 'Linear';
    case 'jira':
      final i = seg.indexWhere((s) => s == 'browse');
      if (i >= 0 && i + 1 < seg.length) return seg[i + 1]; // ex. PROJ-42
      return 'Jira';
    case 'slack':
      final i = seg.indexWhere((s) => s == 'archives');
      if (i >= 0 && i + 1 < seg.length) return 'Slack #${seg[i + 1]}';
      return 'Slack';
    case 'notion':
      if (seg.isNotEmpty) {
        var last = seg.last;
        // slug Notion : "Titre-de-la-page-0123456789abcdef" → « Titre de la page »
        last = last.replaceAll(RegExp(r'-[0-9a-f]{32}$'), '');
        last = last.replaceAll('-', ' ');
        if (last.isNotEmpty) return last;
      }
      return 'Notion';
    default:
      return null;
  }
}

/// Renvoie l'URL visio trouvée dans un texte (titre + note), ou null.
String? videoLinkIn(String text) {
  final l = detectLink(text);
  return (l != null && l.isVideo) ? l.url : null;
}
