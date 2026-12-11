import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/sync/caldav.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const multi = '''<?xml version="1.0"?>
<D:multistatus xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
 <D:response><D:href>/dav/calendars/alice/perso/a.ics</D:href>
  <D:propstat><D:prop><C:calendar-data>BEGIN:VCALENDAR&#13;
BEGIN:VEVENT&#13;
UID:evt-1@nextcloud&#13;
SUMMARY:RDV externe&#13;
DTSTART:20261216T100000&#13;
DTEND:20261216T110000&#13;
END:VEVENT&#13;
END:VCALENDAR</C:calendar-data></D:prop></D:propstat></D:response>
 <D:response><D:href>/dav/calendars/alice/perso/b.ics</D:href>
  <D:propstat><D:prop><C:calendar-data>BEGIN:VCALENDAR&#13;
BEGIN:VEVENT&#13;
UID:loc-1@kdenza&#13;
SUMMARY:Notre bloc poussé&#13;
DTSTART:20261217T090000&#13;
END:VEVENT&#13;
END:VCALENDAR</C:calendar-data></D:prop></D:propstat></D:response>
</D:multistatus>''';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  test('parseMultistatusIcs extrait les blocs calendar-data', () {
    final blocks = parseMultistatusIcs(multi);
    expect(blocks.length, 2);
    expect(blocks[0], contains('RDV externe'));
    expect(blocks[1], contains('Notre bloc poussé'));
  });

  test('parseMultistatusHrefs', () {
    expect(parseMultistatusHrefs(multi), ['/dav/calendars/alice/perso/a.ics', '/dav/calendars/alice/perso/b.ics']);
  });

  test('syncCalDAVCalendars : push des blocs locaux + pull distant (les UID @kdenza ignorés au pull)', () async {
    await store.ready;
    await store.updateSettings(store.settings.copyWith(externalCalendars: const [
      ExternalCalendar(id: 'cd1', name: 'Nextcloud', url: 'https://cloud.example.com/remote.php/dav/calendars/alice/perso/', provider: 'caldav'),
    ]));
    await store.addEvent(PlannerEvent(id: 'loc-1', title: 'Mon bloc', date: DateTime(2026, 12, 17), startMinutes: 9 * 60, endMinutes: 10 * 60));

    var pushed = 0;
    final n = await store.syncCalDAVCalendars(clientFor: (cal, user, pass) {
      return CalDAVClient(cal.url, user: user, password: pass, send: (method, url, headers, body) async {
        if (method == 'PUT') {
          pushed++;
          expect(body, contains('UID:loc-1@kdenza'));
          return http.Response('', 201);
        }
        // REPORT
        return http.Response(multi, 207);
      });
    });
    expect(pushed, 1); // le bloc local a été PUSH
    expect(n, 1); // seul « RDV externe » est reçu (l'UID @kdenza est ignoré)
    expect(store.externalEvents.length, 1);
    expect(store.externalEvents.first.title, 'RDV externe');
    expect(store.externalEvents.first.externalSource, 'cd1');
  });
}
