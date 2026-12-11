// ============================================================================
// Sync 2-way CalDAV (Nextcloud, ownCloud, Radicale…) — Basic auth, sans OAuth :
//   • PULL  : REPORT calendar-query → parse le multistatus → .ics → événements ;
//   • PUSH  : PUT d'un VEVENT par événement local (UID <id>@kdenza) ;
// C'est le vrai « 2-way » possible client-side sans serveur ni compte tiers
// (Google/Outlook en 2-way demanderaient un OAuth + backend : hors scope ici,
// ils restent en lecture live via leur URL .ics privée).
// Les parsers XML sont en Dart pur (testés, jamais d'exception).
// ============================================================================

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../ics/ics.dart';
import '../log.dart';
import '../models.dart';

/// Extrait les contenus <calendar-data> d'une réponse multistatus REPORT.
/// Retourne une liste de blocs .ics (un par ressource). Pure et tolérante.
List<String> parseMultistatusIcs(String xml) {
  try {
    final out = <String>[];
    final re = RegExp(r'<(?:\w+:)?calendar-data[^>]*>(.*?)</(?:\w+:)?calendar-data>', dotAll: true, caseSensitive: false);
    for (final m in re.allMatches(xml)) {
      final data = m.group(1) ?? '';
      // entités XML de base
      var decoded = data
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&apos;', "'")
          .replaceAll('&amp;', '&');
      // entités numériques (&#13; &#10; …) -> caractères réels
      decoded = decoded.replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)));
      if (decoded.contains('BEGIN:VEVENT')) out.add(decoded);
    }
    return out;
  } catch (e) {
    log.warn('caldav.parseMultistatus', e);
    return const [];
  }
}

/// Extrait les href des ressources d'un multistatus (pour DELETE/PUT ciblés).
List<String> parseMultistatusHrefs(String xml) {
  try {
    final out = <String>[];
    final re = RegExp(r'<(?:\w+:)?href[^>]*>(.*?)</(?:\w+:)?href>', dotAll: true, caseSensitive: false);
    for (final m in re.allMatches(xml)) {
      final h = (m.group(1) ?? '').trim();
      if (h.isNotEmpty) out.add(h);
    }
    return out;
  } catch (e) {
    return const [];
  }
}

/// Client CalDAV minimal. [send] injectable pour les tests.
class CalDAVClient {
  CalDAVClient(this.baseUrl, {this.user = '', this.password = '', http.Client? httpClient, this.send})
      : _http = httpClient ?? http.Client();

  final String baseUrl; // ex. https://cloud.example.com/remote.php/dav/calendars/alice/perso/
  final String user;
  final String password;
  final http.Client _http;
  final Future<http.Response> Function(String method, Uri url, Map<String, String> headers, String? body)? send;

  Map<String, String> get _auth => {
        'Authorization': 'Basic ${base64Encode(utf8.encode('$user:$password'))}',
        'Content-Type': 'application/xml; charset=utf-8',
        'Depth': '1',
      };

  String _url(String href) => href.startsWith('http') ? href : '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/$href';

  Future<http.Response> _req(String method, Uri url, Map<String, String> headers, String? body) {
    if (send != null) return send!(method, url, headers, body);
    switch (method) {
      case 'GET':
        return _http.get(url, headers: headers).timeout(const Duration(seconds: 20));
      case 'PUT':
        return _http.put(url, headers: headers, body: body).timeout(const Duration(seconds: 20));
      case 'DELETE':
        return _http.delete(url, headers: headers).timeout(const Duration(seconds: 20));
      default:
        return _http.post(url, headers: headers, body: body).timeout(const Duration(seconds: 20));
    }
  }

  /// PULL : tous les événements du calendrier (REPORT calendar-query).
  /// Retourne les événements parsés (jamais d'exception).
  Future<List<PlannerEvent>> fetchAll({String owner = 'moi'}) async {
    try {
      const body = '''<?xml version="1.0" encoding="utf-8"?>
<C:calendar-query xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
  <D:prop><C:calendar-data/></D:prop>
  <C:filter><C:comp-filter name="VCALENDAR"><C:comp-filter name="VEVENT"/></C:comp-filter></C:filter>
</C:calendar-query>''';
      final r = await _req('REPORT', Uri.parse(baseUrl), _auth, body);
      if (r.statusCode != 207 && r.statusCode != 200) {
        log.warn('caldav REPORT: HTTP ${r.statusCode}');
        return const [];
      }
      final out = <PlannerEvent>[];
      for (final ics in parseMultistatusIcs(r.body)) {
        out.addAll(parseIcs(ics, owner: owner));
      }
      return out;
    } catch (e, st) {
      log.error('caldav.fetchAll', e, st);
      return const [];
    }
  }

  /// GET d'une ressource (href relatif) : renvoie la réponse complète (etag en headers).
  Future<http.Response?> getHref(String href) async {
    try {
      return await _req('GET', Uri.parse(_url(href)), {'Authorization': _auth['Authorization']!}, null);
    } catch (e, st) {
      log.error('caldav.getHref', e, st);
      return null;
    }
  }

  /// PUSH : envoie un événement local (VEVENT avec UID <id>@kdenza).
  /// Sans [force], la PUT est conditionnée à l'etag courant (If-Match) → 412 si la
  /// ressource a changé entre-temps (conflit géré par l'appelant en latest-wins).
  Future<bool> pushEvent(PlannerEvent e, {bool force = false}) async {
    try {
      final ics = buildIcs([e]);
      final href = '${e.id}.ics';
      final headers = <String, String>{
        'Authorization': _auth['Authorization']!,
        'Content-Type': 'text/calendar; charset=utf-8',
      };
      if (!force) {
        final cur = await getHref(href);
        final etag = cur?.headers['etag'];
        if (cur != null && cur.statusCode == 200 && etag != null && etag.isNotEmpty) {
          headers['If-Match'] = etag; // précondition : échec 412 si modifié ailleurs
        }
      }
      final r = await _req('PUT', Uri.parse(_url(href)), headers, ics);
      if (r.statusCode == 412) {
        log.info('caldav PUT $href: 412 Precondition Failed (conflit, résolution latest-wins)');
        return false;
      }
      if (r.statusCode != 201 && r.statusCode != 204 && r.statusCode != 200) {
        log.warn('caldav PUT $href: HTTP ${r.statusCode}');
        return false;
      }
      return true;
    } catch (e, st) {
      log.error('caldav.pushEvent', e, st);
      return false;
    }
  }

  /// DELETE d'une ressource distante.
  Future<bool> deleteHref(String href) async {
    try {
      final r = await _req('DELETE', Uri.parse(_url(href)), {'Authorization': _auth['Authorization']!}, null);
      return r.statusCode == 204 || r.statusCode == 200 || r.statusCode == 404;
    } catch (e, st) {
      log.error('caldav.deleteHref', e, st);
      return false;
    }
  }
}


/// Choix « latest-wins » entre deux horodatages de modification.
/// Retourne 'remote' si la version distante est strictement plus récente, sinon 'local'
/// (égalité ou stamp local inconnu → on garde la locale, on n'écrase jamais à l'aveugle).
/// Pure et testée.
String chooseSyncWinner({required DateTime? localStamp, required DateTime? remoteStamp}) {
  if (localStamp == null) return 'local';
  if (remoteStamp == null) return 'local';
  return remoteStamp.isAfter(localStamp) ? 'remote' : 'local';
}

