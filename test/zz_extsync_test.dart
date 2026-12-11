import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/ics/ics.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sync live des calendriers externes (.ics) : fetch injectable, fusion dans
/// visibleEvents, dédoublonnage, conservation en cas d'échec, persistance.

const icsA = '''BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
UID:rdv-1@google.com
SUMMARY:Réunion équipe
DTSTART:20261215T090000
DTEND:20261215T100000
END:VEVENT
BEGIN:VEVENT
UID:rdv-2@outlook.com
SUMMARY:Dentiste
DTSTART:20261216T143000
DTEND:20261216T150000
END:VEVENT
END:VCALENDAR
''';

const icsB = '''BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
UID:rdv-1@google.com
SUMMARY:Réunion équipe
DTSTART:20261215T090000
DTEND:20261215T100000
END:VEVENT
BEGIN:VEVENT
UID:rdv-3@apple.com
SUMMARY:Sport
DTSTART:20261217T180000
DTEND:20261217T190000
END:VEVENT
END:VCALENDAR
''';

PlannerSettings _withCals(List<ExternalCalendar> cals) => const PlannerSettings().copyWith(
      externalCalendars: cals,
      extSyncAuto: true,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  test('sync : les événements ICS sont tagués, colorés et visibles dans visibleEvents', () async {
    await store.ready;
    await store.updateSettings(_withCals(const [
      ExternalCalendar(id: 'c1', name: 'Google', url: 'https://x/cal.ics', color: 0xFF112233),
    ]));
    final n = await store.syncExternalCalendars(fetcher: (url) async => icsA);
    expect(n, 2);
    expect(store.externalEvents.length, 2);
    expect(store.externalEvents.every((e) => e.externalSource == 'c1'), isTrue);
    expect(store.externalEvents.every((e) => e.customColor == 0xFF112233), isTrue);
    // fusionnés dans visibleEvents (pour eventsOn / slotFree / auto-plan)
    expect(store.visibleEvents.where((e) => e.externalSource == 'c1').length, 2);
    final day = DateTime(2026, 12, 15);
    expect(store.eventsOn(day).any((e) => e.title == 'Réunion équipe'), isTrue);
    // le créneau 9h-10h est maintenant occupé
    expect(store.slotFree(day, 9 * 60, 10 * 60), isFalse);
    expect(store.slotFree(day, 11 * 60, 12 * 60), isTrue);
  });

  test('re-sync : les événements supprimés côté source disparaissent, les nouveaux apparaissent', () async {
    await store.ready;
    await store.updateSettings(_withCals(const [
      ExternalCalendar(id: 'c1', name: 'Google', url: 'https://x/cal.ics'),
    ]));
    await store.syncExternalCalendars(fetcher: (url) async => icsA);
    expect(store.externalEvents.length, 2);
    final n = await store.syncExternalCalendars(fetcher: (url) async => icsB);
    expect(n, 2);
    expect(store.externalEvents.length, 2);
    expect(store.externalEvents.any((e) => e.title == 'Dentiste'), isFalse);
    expect(store.externalEvents.any((e) => e.title == 'Sport'), isTrue);
  });

  test('calendrier désactivé : plus synchronisé, ses événements retirés', () async {
    await store.ready;
    await store.updateSettings(_withCals(const [
      ExternalCalendar(id: 'c1', name: 'Google', url: 'https://x/cal.ics', enabled: true),
    ]));
    await store.syncExternalCalendars(fetcher: (url) async => icsA);
    expect(store.externalEvents.length, 2);
    await store.updateSettings(_withCals(const [
      ExternalCalendar(id: 'c1', name: 'Google', url: 'https://x/cal.ics', enabled: false),
    ]));
    final n = await store.syncExternalCalendars(fetcher: (url) async => icsA);
    expect(n, 0);
    expect(store.externalEvents, isEmpty);
  });

  test('échec réseau : ancienne synchro conservée, aucune exception', () async {
    await store.ready;
    await store.updateSettings(_withCals(const [
      ExternalCalendar(id: 'c1', name: 'Google', url: 'https://x/cal.ics'),
      ExternalCalendar(id: 'c2', name: 'Outlook', url: 'https://y/cal.ics'),
    ]));
    await store.syncExternalCalendars(fetcher: (url) async => url.contains('y') ? icsB : icsA);
    // rdv-1 a le même UID dans les deux flux → dédoublonné : 3 événements, pas 4
    expect(store.externalEvents.length, 3);
    // c1 échoue au 2e tour : on garde ses 2 événements, c2 rapporte les siens
    final n = await store.syncExternalCalendars(fetcher: (url) async {
      if (url.contains('x')) throw Exception('réseau coupé');
      return icsB;
    });
    expect(n, 2);
    expect(store.externalEvents.where((e) => e.externalSource == 'c1').length, 2);
    // c2 : rdv-1 déjà conservé via c1 → seul rdv-3 est nouveau
    expect(store.externalEvents.where((e) => e.externalSource == 'c2').length, 1);
  });

  test('dédoublonnage : un événement local de même id n’est pas affiché 2 fois', () async {
    await store.ready;
    await store.updateSettings(_withCals(const [
      ExternalCalendar(id: 'c1', name: 'Google', url: 'https://x/cal.ics'),
    ]));
    // import manuel préalable (même UID → même id 'ics-rdv-1googlecom')
    await store.importIcsEvents(parseIcs(icsA));
    await store.syncExternalCalendars(fetcher: (url) async => icsA);
    final ids = store.visibleEvents.map((e) => e.id).toList();
    expect(ids.toSet().length, ids.length); // aucun doublon
  });

  test('persistance : externalEvents survivent à un rechargement', () async {
    await store.ready;
    await store.updateSettings(_withCals(const [
      ExternalCalendar(id: 'c1', name: 'Google', url: 'https://x/cal.ics'),
    ]));
    await store.syncExternalCalendars(fetcher: (url) async => icsA);
    await store.flush();
    final store2 = PlannerStore(notifications: null);
    await store2.ready;
    expect(store2.externalEvents.length, 2);
    expect(store2.externalEvents.every((e) => e.externalSource == 'c1'), isTrue);
    expect(store2.settings.externalCalendars.length, 1);
  });
}
