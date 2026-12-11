import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/meeting_note.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await initializeDateFormatting('fr', null);
    await initializeDateFormatting('en', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  PlannerEvent ev({
    String title = 'Daily',
    String note = '',
    String? videoLink,
    int? start,
    int? end,
  }) {
    return PlannerEvent(
      id: 't1',
      title: title,
      date: DateTime(2026, 1, 12), // lundi
      startMinutes: start,
      endMinutes: end,
      note: note,
      videoLink: videoLink,
    );
  }

  test('meetingNoteTemplate : structure, participants, lien visio (fr)', () {
    final e = ev(
      title: 'Daily',
      note: 'avec sarah et avec paul',
      videoLink: 'https://meet.example.com/abc',
      start: 9 * 60,
      end: 9 * 60 + 30,
    );
    final t = meetingNoteTemplate(e, locale: 'fr');
    expect(t, contains('📝'));
    expect(t, contains('Daily'));
    expect(t, contains('Participants : sarah, paul'));
    expect(t, contains('https://meet.example.com/abc'));
    expect(t, contains('Ordre du jour :'));
    expect(t, contains('Décisions / actions :'));
    expect(t, contains('09h00')); // 24h par défaut
  });

  test('meetingNoteTemplate : traduite en anglais', () {
    gLocale = 'en';
    final e = ev(title: 'Daily', note: 'avec sarah', start: 9 * 60, end: 10 * 60);
    final t = meetingNoteTemplate(e, locale: 'en');
    expect(t, contains('Meeting note'));
    expect(t, contains('Attendees: sarah'));
    expect(t, contains('Agenda:'));
    expect(t, contains('Decisions / actions:'));
    expect(t, isNot(contains('Ordre du jour')));
  });

  test('meetingNoteTemplate : sans horaire -> pas de plage', () {
    final e = ev(title: 'Courses');
    final t = meetingNoteTemplate(e, locale: 'fr');
    expect(t, contains('Courses'));
    expect(t, isNot(contains('09h00')));
  });

  test('busyStatusText : occupé jusqu’à HHhMM + titre', () {
    final e = ev(title: 'Réunion équipe', start: 14 * 60, end: 15 * 60 + 30);
    final s = busyStatusText(e);
    expect(s, startsWith('🔴 '));
    expect(s, contains('15h30'));
    expect(s, contains('Réunion équipe'));
  });

  test('busyStatusText : anglais + AM/PM', () {
    gLocale = 'en';
    store.settings = store.settings.copyWith(hourFormat: '12h');
    final e = ev(title: 'Call', start: 14 * 60, end: 15 * 60);
    final s = busyStatusText(e);
    expect(s, contains('Busy until'));
    expect(s, contains('3:00 PM'));
  });

  test('busyStatusText : sans horaire -> juste la date', () {
    final e = ev(title: 'Anniversaire maman');
    expect(busyStatusText(e), '📅 Anniversaire maman');
  });
}
