import 'package:agenda_libre/assistant/parser.dart';
import 'package:agenda_libre/engine.dart' show guessCategoryId;
import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tests du parseur de langage naturel LOCAL (FR + EN) — aucune IA, 100 % déterministe.
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  DateTime today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime nextWd(int weekday) {
    var d = (weekday - today().weekday) % 7;
    if (d < 0) d += 7;
    return today().add(Duration(days: d));
  }

  test('FR : « dentiste mardi 15h » -> mardi prochain, 15h00', () {
    final ev = parseLocal('dentiste mardi 15h');
    expect(ev, isNotNull);
    expect(ev!.date, nextWd(2));
    expect(ev.startMinutes, 15 * 60);
  });

  test('FR : « demain 9h30 pendant 45 min » -> durée appliquée', () {
    final ev = parseLocal('demain 9h30 pendant 45 min');
    expect(ev, isNotNull);
    expect(ev!.date, today().add(const Duration(days: 1)));
    expect(ev.startMinutes, 9 * 60 + 30);
    expect(ev.endMinutes, 9 * 60 + 30 + 45);
  });

  test('FR : « sport tous les lundis » -> récurrence hebdo lundi', () {
    final ev = parseLocal('sport tous les lundis');
    expect(ev, isNotNull);
    expect(ev!.recurrence.freq, RecurrenceFreq.weekly);
    expect(ev.recurrence.weekdays, [1]);
  });

  test('FR : « réunion 14h-16h30 » -> plage horaire', () {
    final ev = parseLocal('reunion 14h-16h30');
    expect(ev, isNotNull);
    expect(ev!.startMinutes, 14 * 60);
    expect(ev.endMinutes, 16 * 60 + 30);
  });

  test('FR : « dans 3 jours à 10h »', () {
    final ev = parseLocal('dans 3 jours à 10h');
    expect(ev, isNotNull);
    expect(ev!.date, today().add(const Duration(days: 3)));
    expect(ev.startMinutes, 10 * 60);
  });

  test('EN : « dentist tuesday 3pm » -> mardi prochain 15h', () {
    final ev = parseLocal('dentist tuesday 3pm');
    expect(ev, isNotNull);
    expect(ev!.date, nextWd(2));
    expect(ev.startMinutes, 15 * 60);
    expect(ev.title.toLowerCase(), contains('dentist'));
  });

  test('EN : « gym tomorrow morning for 1 hour » -> 9h-10h demain', () {
    final ev = parseLocal('gym tomorrow morning for 1 hour');
    expect(ev, isNotNull);
    expect(ev!.date, today().add(const Duration(days: 1)));
    expect(ev.startMinutes, 9 * 60);
    expect(ev.endMinutes, 10 * 60);
  });

  test('EN : « team meeting every friday at 10am » -> hebdo vendredi 10h', () {
    final ev = parseLocal('team meeting every friday at 10am');
    expect(ev, isNotNull);
    expect(ev!.recurrence.freq, RecurrenceFreq.weekly);
    expect(ev.recurrence.weekdays, [5]);
    expect(ev.startMinutes, 10 * 60);
  });

  test('EN : « call mom in 2 days at 6:30 pm »', () {
    final ev = parseLocal('call mom in 2 days at 6:30 pm');
    expect(ev, isNotNull);
    expect(ev!.date, today().add(const Duration(days: 2)));
    expect(ev.startMinutes, 18 * 60 + 30);
  });

  test('EN : « 9am » -> 9h ; « 12pm » -> midi (pas minuit) ; « 12am » -> calé à 8h (début de grille)', () {
    expect(parseLocal('9am')!.startMinutes, 9 * 60);
    expect(parseLocal('12pm')!.startMinutes, 12 * 60);
    // 12am = minuit, mais la grille démarre à 8h -> sanitizeEvent cale à 8h00
    expect(parseLocal('12am')!.startMinutes, 8 * 60);
  });

  test('multi : « sport 1h et dentiste jeudi 16h » -> 2 entrées', () {
    final parts = splitMulti('sport 1h et dentiste jeudi 16h');
    expect(parts.length, 2);
    expect(parseLocal(parts[1])!.startMinutes, 16 * 60);
  });

  test('FR : « rapport 2h30 » -> durée combinée 150 min', () {
    final ev = parseLocal('rapport 2h30 demain 9h');
    expect(ev, isNotNull);
    expect(ev!.endMinutes! - ev.startMinutes!, 150);
  });

  test('EN : « report 1h45 tomorrow at 9am » -> 105 min', () {
    final ev = parseLocal('report 1h45 tomorrow at 9am');
    expect(ev, isNotNull);
    expect(ev!.endMinutes! - ev.startMinutes!, 105);
  });

  test('FR : « sport lundi au vendredi 18h » -> hebdo lun-ven', () {
    final ev = parseLocal('sport lundi au vendredi 18h');
    expect(ev, isNotNull);
    expect(ev!.recurrence.freq, RecurrenceFreq.weekly);
    expect(ev.recurrence.weekdays, [1, 2, 3, 4, 5]);
    expect(ev.startMinutes, 18 * 60);
  });

  test('EN : « gym monday to friday at 6pm » -> weekdays 1-5, 18h', () {
    final ev = parseLocal('gym monday to friday at 6pm');
    expect(ev, isNotNull);
    expect(ev!.recurrence.weekdays, [1, 2, 3, 4, 5]);
    expect(ev.startMinutes, 18 * 60);
  });

  test('FR : « tous les 2 jours » -> daily interval 2', () {
    final ev = parseLocal('ménage tous les 2 jours');
    expect(ev, isNotNull);
    expect(ev!.recurrence.freq, RecurrenceFreq.daily);
    expect(ev.recurrence.interval, 2);
  });

  test('EN : « every 3 days » -> daily interval 3', () {
    expect(parseLocal('call every 3 days')!.recurrence.interval, 3);
  });

  test('FR : « dans 2 semaines » -> +14 jours', () {
    final ev = parseLocal('réunion dans 2 semaines');
    expect(ev, isNotNull);
    expect(ev!.date, today().add(const Duration(days: 14)));
  });

  test('EN : « in 2 weeks at 10am »', () {
    final ev = parseLocal('dentist in 2 weeks at 10am');
    expect(ev, isNotNull);
    expect(ev!.date, today().add(const Duration(days: 14)));
    expect(ev.startMinutes, 10 * 60);
  });

  test('FR : « après-demain 8h » / EN « day after tomorrow 8am »', () {
    expect(parseLocal('après-demain 8h')!.date, today().add(const Duration(days: 2)));
    expect(parseLocal('day after tomorrow 8am')!.date, today().add(const Duration(days: 2)));
  });

  test('EN : « meeting next week » -> lundi prochain ; « gym end of week 6pm » -> vendredi 18h', () {
    final n = DateTime.now();
    final mondayNext = today().add(Duration(days: (8 - n.weekday) % 7 == 0 ? 7 : (8 - n.weekday) % 7));
    expect(parseLocal('meeting next week')!.date, mondayNext);
    final friday = nextWd(5);
    final ev = parseLocal('gym end of week 6pm');
    expect(ev!.date, friday);
    expect(ev.startMinutes, 18 * 60);
  });

  test('tag # : « #pro rapport » -> catégorie Pro si elle existe', () {
    final ev = parseLocal('#pro rapport client');
    expect(ev, isNotNull);
    final proMatches = store.categories.where((c2) => normText(c2.name) == 'pro').toList();
    final pro = proMatches.isEmpty ? null : proMatches.first;
    if (pro != null) expect(ev!.categoryId, pro.id);
    expect(ev!.title, isNot(contains('#pro')));
  });

  test('plage EN : « from 9am to 5pm » -> 9h-17h', () {
    final ev = parseLocal('work from 9am to 5pm');
    expect(ev, isNotNull);
    expect(ev!.startMinutes, 9 * 60);
    expect(ev.endMinutes, 17 * 60);
  });

  test('FR : « prévu vendredi » -> tâche SANS heure (isTask)', () {
    final ev = parseLocal('prévu vendredi courses');
    expect(ev, isNotNull);
    expect(ev!.date, nextWd(5));
    expect(ev.startMinutes, isNull, reason: '« prévu » = tâche, pas un bloc horaire');
    expect(ev.isTask, isTrue);
  });

  test('EN : « due tomorrow » -> tâche sans heure demain', () {
    final ev = parseLocal('due tomorrow send report');
    expect(ev, isNotNull);
    expect(ev!.date, today().add(const Duration(days: 1)));
    expect(ev.startMinutes, isNull);
  });

  test('EN : « dentist friday 3pm p1 » -> priorité max', () {
    final ev = parseLocal('dentist friday 3pm p1');
    expect(ev, isNotNull);
    expect(ev!.priority, 2);
    expect(ev.startMinutes, 15 * 60);
  });

  test('FR : « réunion @sarah mardi 10h » -> note « avec sarah »', () {
    final ev = parseLocal('réunion @sarah mardi 10h');
    expect(ev, isNotNull);
    expect(ev!.note, contains('sarah'));
    expect(ev.title, isNot(contains('@sarah')));
  });

  test('date ISO : « 2026-12-25 10h »', () {
    final ev = parseLocal('noël 2026-12-25 10h');
    expect(ev, isNotNull);
    expect(ev!.date, DateTime(2026, 12, 25));
    expect(ev.startMinutes, 10 * 60);
  });

  test('« eom » -> dernier jour du mois ; « lundi+1 » -> lundi dans 1 semaine', () {
    final now = DateTime.now();
    final eom = DateTime(now.year, now.month + 1, 0);
    expect(parseLocal('paye eom')!.date, eom);
    expect(parseLocal('sport lundi+1')!.date, nextWd(1).add(const Duration(days: 7)));
  });

  test('moments : minuit, lunch, dîner, breakfast', () {
    // minuit (0h) est ramené au début de la grille (comportement sanitizeEvent)
    expect(parseLocal('coucher minuit')!.startMinutes, store.settings.gridStartHour * 60);
    expect(parseLocal('midnight snack')!.startMinutes, store.settings.gridStartHour * 60);
    expect(parseLocal('lunch demain')!.startMinutes, 12 * 60);
    expect(parseLocal('dîner')!.startMinutes, 20 * 60);
    expect(parseLocal('breakfast')!.startMinutes, 8 * 60);
  });

  test('relatif : « dans 30 min », « in 2 hours », « dans une heure » (si ça tient dans la journée)', () {
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    final snap = store.settings.snapMinutes;
    // sanitizeEvent aimante sur la grille puis borne à [gridStartHour*60, gridEndHour*60 - snap] :
    // on reproduit ce clamp pour l'attendu (sinon le test dépend de l'heure à laquelle il tourne)
    int expectedStart(int targetMin) {
      var e = snapMinutesOf(targetMin, snap);
      final minStart = store.settings.gridStartHour * 60;
      final maxStart = store.settings.gridEndHour * 60 - snap;
      if (e < minStart) e = minStart;
      if (e > maxStart) e = maxStart;
      return e;
    }
    final a = parseLocal('appel dans 30 min')!;
    expect(a.date, today());
    if (nowMin + 30 < 24 * 60) {
      // ±1 cran : course entre les deux DateTime.now() (test vs parseur)
      expect(a.startMinutes, isNotNull);
      expect((a.startMinutes! - expectedStart(nowMin + 30)).abs(), lessThanOrEqualTo(snap));
    } else {
      expect(a.startMinutes, anyOf(isNull, 24 * 60 - 1)); // après minuit -> pas d'heure (ou clamp fin de journée)
    }
    final b = parseLocal('call in 2 hours')!;
    if (nowMin + 120 < 24 * 60) {
      expect((b.startMinutes! - expectedStart(nowMin + 120)).abs(), lessThanOrEqualTo(snap));
    } else {
      expect(b.startMinutes, isNull);
    }
    final c = parseLocal('réunion dans une heure')!;
    if (nowMin + 60 < 24 * 60) {
      expect((c.startMinutes! - expectedStart(nowMin + 60)).abs(), lessThanOrEqualTo(snap));
    } else {
      expect(c.startMinutes, isNull);
    }
  });

  test('dates relatives : hier, mois prochain, dans 2 mois, dans 1 an', () {
    expect(parseLocal('note hier')!.date, today().add(const Duration(days: -1)));
    expect(parseLocal('note yesterday')!.date, today().add(const Duration(days: -1)));
    final n0 = DateTime.now();
    var ny = n0.year, nm = n0.month + 1;
    if (nm > 12) { nm = 1; ny++; }
    final expMonth = DateTime(ny, nm, today().day.clamp(1, DateTime(ny, nm + 1, 0).day));
    expect(parseLocal('paye mois prochain')!.date, expMonth);
    var ny2 = n0.year; var nm2 = n0.month + 2;
    if (nm2 > 12) { nm2 -= 12; ny2++; }
    final exp2 = DateTime(ny2, nm2, today().day.clamp(1, DateTime(ny2, nm2 + 1, 0).day));
    expect(parseLocal('rdv dans 2 mois')!.date, exp2);
    expect(parseLocal('vacances dans 1 an')!.date.year, today().year + 1);
    expect(parseLocal('trip next year')!.date.year, today().year + 1);
  });

  test('durées en lettres : for two hours, pendant une heure, half an hour, une heure et demie', () {
    final a = parseLocal('revue demain 14h for two hours')!;
    expect(a.startMinutes, 14 * 60);
    expect(a.endMinutes, 16 * 60);
    final b = parseLocal('sport demain 10h pendant une heure')!;
    expect(b.endMinutes, 11 * 60);
    final c = parseLocal('call demain 9h half an hour')!;
    expect(c.endMinutes, 9 * 60 + 30);
    final d = parseLocal('atelier demain 15h une heure et demie')!;
    expect(d.endMinutes, 15 * 60 + 90);
    final e = parseLocal('ménage demain 11h une demi-heure')!;
    expect(e.endMinutes, 11 * 60 + 30);
  });

  test('rappels NL : « rappelle-moi 10 min avant », « remind me 1 hour before »', () {
    final a = parseLocal('dentiste demain 15h rappelle-moi 10 min avant')!;
    expect(a.reminderMinutes, 10);
    expect(a.title, isNot(contains('rappelle')));
    final b = parseLocal('call tomorrow 3pm remind me 1 hour before')!;
    expect(b.reminderMinutes, 60);
    expect(b.startMinutes, 15 * 60);
  });

  test('récurrences avancées : every other week, tous les 2 jours, chaque week-end, annuel, 1er lundi du mois, lundis et vendredis', () {
    var ev = parseLocal('standup every other week monday 9h')!;
    expect(ev.recurrence.freq, RecurrenceFreq.weekly);
    expect(ev.recurrence.interval, 2);
    ev = parseLocal('ménage tous les 2 jours')!;
    expect(ev.recurrence.freq, RecurrenceFreq.daily);
    expect(ev.recurrence.interval, 2);
    ev = parseLocal('brunch chaque week-end')!;
    expect(ev.recurrence.freq, RecurrenceFreq.weekly);
    expect(ev.recurrence.weekdays, [6, 7]);
    ev = parseLocal('bilan annuel')!;
    expect(ev.recurrence.freq, RecurrenceFreq.yearly);
    ev = parseLocal('revue premier lundi du mois 10h')!;
    expect(ev.recurrence.freq, RecurrenceFreq.monthly);
    expect(ev.recurrence.monthlyMode, MonthlyMode.nthWeekday);
    expect(ev.recurrence.nth, 1);
    expect(ev.recurrence.weekdays, [1]);
    ev = parseLocal('sport tous les lundis et vendredis 18h')!;
    expect(ev.recurrence.freq, RecurrenceFreq.weekly);
    expect(ev.recurrence.weekdays, [1, 5]);
    expect(ev.startMinutes, 18 * 60);
  });

  test('lieu en fin de saisie : « dîner à chez Marco », « meeting at HQ » -> note 📍', () {
    final a = parseLocal('dîner à chez Marco')!;
    expect(a.note, contains('📍'));
    expect(a.note, contains('Marco'));
    expect(a.title, isNot(contains('Marco')));
    final b = parseLocal('meeting at HQ tomorrow 2pm')!;
    expect(b.note, contains('📍 HQ'));
    expect(b.startMinutes, 14 * 60);
  });

  test('toute la journée / all day -> tâche sans heure', () {
    expect(parseLocal('démenagement toute la journée samedi')!.startMinutes, isNull);
    expect(parseLocal('conference all day friday')!.startMinutes, isNull);
  });

  test('splitMulti ne coupe pas « lundis et vendredis » (récurrence 2 jours en UNE entrée)', () {
    final parts = splitMulti('standup tous les lundis et vendredis 9h, courses, sport 30 min');
    expect(parts.length, 3);
    expect(parts[0], contains('lundis'));
    expect(parts[0], contains('vendredis'));
    final ev = parseLocal(parts[0])!;
    expect(ev.recurrence.weekdays, [1, 5]);
  });
}
