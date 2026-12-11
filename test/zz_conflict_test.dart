import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/ics/ics.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/sync/caldav.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  test('parseIcsStamp : format basic UTC, local, invalide', () {
    expect(parseIcsStamp('20260112T093000Z'), DateTime.utc(2026, 1, 12, 9, 30, 0));
    expect(parseIcsStamp('20260112T093000'), DateTime.utc(2026, 1, 12, 9, 30, 0));
    expect(parseIcsStamp('garbage'), isNull);
  });

  test('chooseSyncWinner : latest-wins, égalité et inconnus → local', () {
    final a = DateTime.utc(2026, 1, 1);
    final b = DateTime.utc(2026, 1, 2);
    expect(chooseSyncWinner(localStamp: a, remoteStamp: b), 'remote');
    expect(chooseSyncWinner(localStamp: b, remoteStamp: a), 'local');
    expect(chooseSyncWinner(localStamp: a, remoteStamp: a), 'local');
    expect(chooseSyncWinner(localStamp: null, remoteStamp: b), 'local');
    expect(chooseSyncWinner(localStamp: a, remoteStamp: null), 'local');
  });

  test('buildIcs : LAST-MODIFIED = modifiedAt de l’événement ; parseIcs le relit', () {
    final mod = DateTime.utc(2026, 3, 4, 5, 6, 7);
    final e = PlannerEvent(id: 'x1', title: 'Test', date: DateTime(2026, 3, 4), startMinutes: 600, endMinutes: 660, modifiedAt: mod);
    final ics = buildIcs([e]);
    expect(ics, contains('LAST-MODIFIED:20260304T050607Z'));
    final back = parseIcs(ics);
    expect(back.length, 1);
    expect(back.first.modifiedAt, mod);
  });

  test('PlannerEvent : modifiedAt persisté (round-trip JSON)', () {
    final mod = DateTime(2026, 5, 6, 7, 8, 9);
    final e = PlannerEvent(id: 'p1', title: 'T', date: DateTime(2026, 5, 6), modifiedAt: mod);
    final back = PlannerEvent.fromJson(e.toJson());
    expect(back.modifiedAt, mod);
    final legacy = PlannerEvent(id: 'p2', title: 'T', date: DateTime(2026, 5, 6)).toJson()..remove('modifiedAt');
    expect(PlannerEvent.fromJson(legacy).modifiedAt, isNull); // tolérance legacy (pas de modifiedAt)
  });

  /// VCALENDAR d'un reflet distant de notre bloc loc-1, avec un stamp donné.
  String remoteIcs(String summary, String lastModified) =>
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//X//FR\r\nBEGIN:VEVENT\r\nUID:loc-1@kdenza\r\nDTSTAMP:$lastModified\r\nLAST-MODIFIED:$lastModified\r\nDTSTART:20261217T140000\r\nDTEND:20261217T150000\r\nSUMMARY:$summary\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';

  Future<void> addCal() async {
    await store.ready;
    await store.updateSettings(store.settings.copyWith(externalCalendars: const [
      ExternalCalendar(id: 'cd1', name: 'Cloud', url: 'https://cloud.example.com/dav/perso/', provider: 'caldav'),
    ]));
    await store.addEvent(PlannerEvent(id: 'loc-1', title: 'Mon bloc', date: DateTime(2026, 12, 17), startMinutes: 9 * 60, endMinutes: 10 * 60));
  }

  test('conflit push 412 + distante plus récente → version distante adoptée localement', () async {
    await addCal();
    final n = await store.syncCalDAVCalendars(clientFor: (cal, user, pass) {
      return CalDAVClient(cal.url, user: user, password: pass, send: (method, url, headers, body) async {
        if (method == 'GET') return http.Response(remoteIcs('Titre distant', '20990101T000000Z'), 200, headers: {'etag': '"v2"'});
        if (method == 'PUT') {
          if (headers.containsKey('If-Match')) return http.Response('', 412); // changé ailleurs
          return http.Response('', 201);
        }
        return http.Response('<?xml version="1.0"?><D:multistatus xmlns:D="DAV:"/>', 207); // REPORT vide
      });
    });
    expect(n, 0); // rien de nouveau reçu
    final local = store.events.firstWhere((e) => e.id == 'loc-1');
    expect(local.title, 'Titre distant', reason: 'la version distante (plus récente) doit être adoptée');
    expect(local.startMinutes, 14 * 60);
    expect(store.syncStatuses['cd1']!.ok, isTrue);
    expect(store.syncStatuses['cd1']!.detail, contains('conflit'));
  });

  test('conflit push 412 + locale plus récente → locale renvoyée en force (PUT sans If-Match)', () async {
    await addCal();
    var forcedPut = 0;
    await store.syncCalDAVCalendars(clientFor: (cal, user, pass) {
      return CalDAVClient(cal.url, user: user, password: pass, send: (method, url, headers, body) async {
        if (method == 'GET') return http.Response(remoteIcs('Vieux titre', '20000101T000000Z'), 200, headers: {'etag': '"v1"'});
        if (method == 'PUT') {
          if (headers.containsKey('If-Match')) return http.Response('', 412);
          forcedPut++;
          return http.Response('', 201);
        }
        return http.Response('<?xml version="1.0"?><D:multistatus xmlns:D="DAV:"/>', 207);
      });
    });
    expect(forcedPut, 1, reason: 'la version locale plus récente doit être re-pushée en force');
    expect(store.events.firstWhere((e) => e.id == 'loc-1').title, 'Mon bloc', reason: 'la locale reste inchangée');
  });

  test('pull : reflet @kdenza plus récent → adopté (convergence 2-way)', () async {
    await addCal();
    final multi = '<?xml version="1.0"?><D:multistatus xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav"><D:response><D:href>/dav/perso/loc-1.ics</D:href><D:propstat><D:prop><C:calendar-data>' +
        remoteIcs('Titre pull', '20990101T000000Z').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('\r\n', '&#13;&#10;') +
        '</C:calendar-data></D:prop></D:propstat></D:response></D:multistatus>';
    await store.syncCalDAVCalendars(clientFor: (cal, user, pass) {
      return CalDAVClient(cal.url, user: user, password: pass, send: (method, url, headers, body) async {
        if (method == 'GET') return http.Response('', 404); // pas de reflet avant push
        if (method == 'PUT') return http.Response('', 201);
        return http.Response(multi, 207);
      });
    });
    expect(store.events.firstWhere((e) => e.id == 'loc-1').title, 'Titre pull');
  });
}
