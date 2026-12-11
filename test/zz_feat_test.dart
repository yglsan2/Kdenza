import 'package:agenda_libre/autosched.dart';
import 'package:agenda_libre/engine.dart' as engine;
import 'package:agenda_libre/geo/travel.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/sync/merge.dart';
import 'package:agenda_libre/sync/realtime.dart';
import 'package:agenda_libre/taskauto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
  });

  PlannerEvent ev(String id, DateTime day, int? start, int? end, {String title = '', int priority = 0, String? cat, String? emoji, String note = '', String? place}) =>
      PlannerEvent(id: id, title: title.isEmpty ? id : title, date: day, startMinutes: start, endMinutes: end, priority: priority, categoryId: cat, emoji: emoji, note: note, place: place);

  group('auto-scheduling continu', () {
    test('learnPreferredHours : médiane par catégorie', () {
      final day = DateTime(2026, 1, 12);
      final past = [
        ev('a', day, 9 * 60, 10 * 60, cat: 'c1'),
        ev('b', day, 9 * 60 + 30, 10 * 60, cat: 'c1'),
        ev('c', day, 14 * 60, 15 * 60, cat: 'c2'),
        ev('t', day, null, null), // tâche ignorée
      ];
      final prefs = learnPreferredHours(past);
      expect(prefs['c1'], 9 * 60 + 30);
      expect(prefs['c2'], 14 * 60);
    });

    test('scoreSlot : priorité haute = tôt, préférence = proche', () {
      final day = DateTime(2026, 1, 12);
      final s = engine.FreeSlot(day, 8 * 60, 8 * 60 + 30);
      final s2 = engine.FreeSlot(day, 18 * 60, 18 * 60 + 30);
      expect(scoreSlot(s, priority: 2), greaterThan(scoreSlot(s2, priority: 2)));
      expect(scoreSlot(s, categoryId: 'c', prefs: {'c': 8 * 60}), greaterThan(scoreSlot(s2, categoryId: 'c', prefs: {'c': 8 * 60})));
    });

    test('planUnscheduledTasks : place sans chevauchement, focus protégé, max/jour', () {
      final day = DateTime(2026, 1, 12);
      final busy = ev('b', day, 9 * 60, 10 * 60);
      final focus = ev('f', day, 14 * 60, 15 * 60, emoji: '🎯');
      final cats = [Category(id: 'cf', name: 'Focus', color: 0xFF0000FF)];
      final t1 = ev('t1', day, null, null, title: 'T1');
      final t2 = ev('t2', day, null, null, title: 'T2', priority: 2);
      final out = planUnscheduledTasks(
        tasks: [t1, t2],
        events: [busy, focus],
        categories: cats,
        from: DateTime(2026, 1, 12, 8, 0),
        horizonDays: 1,
        slotMinutes: 30,
        maxPerDay: 4,
        protectFocus: true,
        startHour: 8,
        endHour: 20,
        snapMinutes: 30,
      );
      expect(out.length, 2);
      // jamais deux tâches sur le même créneau
      expect(out[0].startMinutes == out[1].startMinutes && out[0].day == out[1].day, isFalse);
      // jamais sur le bloc occupé 9h-10h ni sur le focus 14h-15h
      for (final p in out) {
        expect(p.startMinutes < 9 * 60 || p.startMinutes >= 10 * 60, isTrue);
        expect(p.startMinutes < 14 * 60 || p.startMinutes >= 15 * 60, isTrue);
      }
      // priorité haute placée en premier (t2 a le meilleur score)
      expect(out.first.task.id, 't2');
    });

    test('store.autoScheduleTick place puis undoLastAutoSchedule remet à plat', () async {
      final day = DateTime(2026, 1, 12);
      await store.addEvent(ev('task1', day, null, null, title: 'Courses'));
      store.settings = store.settings.copyWith(autoSchedule: true, autoScheduleHorizon: 3);
      final n = await store.autoScheduleTick();
      expect(n, 1);
      final e = store.events.firstWhere((x) => x.id == 'task1');
      expect(e.startMinutes, isNotNull);
      expect(store.hasUndoableAutoSchedule, isTrue);
      final m = await store.undoLastAutoSchedule();
      expect(m, 1);
      expect(store.events.firstWhere((x) => x.id == 'task1').startMinutes, isNull);
    });
  });

  group('tâches auto (suggestions)', () {
    test('suggestPriority / suggestEmoji / suggestCategory', () {
      expect(suggestPriority('appel urgent !!'), 2);
      expect(suggestPriority('rapport important'), 1);
      expect(suggestPriority('acheter du pain'), 0);
      expect(suggestEmoji('dentiste jeudi'), '🦷');
      expect(suggestEmoji('réunion avec l’équipe'), '👥');
      expect(suggestEmoji('zzz rien'), isNull);
      final cats = [Category(id: 'c1', name: 'Santé', color: 1), Category(id: 'c2', name: 'Courses', color: 2)];
      expect(suggestCategory('aller chez le dentiste', cats)?.id, 'c1');
      expect(suggestCategory('faire les courses au magasin', cats)?.id, 'c2');
      expect(suggestCategory('zzz', cats), isNull);
    });
  });

  group('trajets & rappels géolocalisés', () {
    test('travelMinutes par mode + marge 2 min', () {
      expect(travelMinutes(10, 'walk'), 10 / 5 * 60 + 2); // 122
      expect(travelMinutes(10, 'bike'), 10 / 15 * 60 + 2); // 42
      expect(travelMinutes(10, 'car'), (10 / 35 * 60).ceil() + 2); // 20
      expect(travelMinutes(10, 'edpm'), 10 / 20 * 60 + 2); // 32
      expect(travelMinutes(0, 'car'), 0);
      expect(travelMinutes(10, 'inconnu'), travelMinutes(10, 'other'));
    });

    test('departureMinutes = début − trajet, borné à 0', () {
      expect(departureMinutes(14 * 60, 10, 'car'), 14 * 60 - travelMinutes(10, 'car'));
      expect(departureMinutes(0, 100, 'walk'), 0);
    });

    test('haversineKm : Paris→Lyon ≈ 392 km', () {
      final d = haversineKm(48.8566, 2.3522, 45.7640, 4.8357);
      expect(d, greaterThan(380));
      expect(d, lessThan(410));
    });

    test('parsePlaceFromNote + placeEffective (repli note 📍)', () {
      expect(parsePlaceFromNote('📍 12 rue de la Paix, Paris\nnotes'), '12 rue de la Paix, Paris');
      expect(parsePlaceFromNote('sans lieu'), isNull);
      final e = ev('x', DateTime(2026, 1, 1), 600, 660, note: '📍 Gare de Lyon');
      expect(e.placeEffective, 'Gare de Lyon');
      final e2 = ev('y', DateTime(2026, 1, 1), 600, 660, place: 'Bureau');
      expect(e2.placeEffective, 'Bureau');
    });
  });

  group('édition collaborative (merge + realtime)', () {
    test('mergeEventLists : latest-wins par modifiedAt', () {
      final day = DateTime(2026, 1, 12);
      final local = ev('a', day, 600, 660, title: 'Local');
      final remoteOld = local.copyWith(title: 'Vieux', modifiedAt: DateTime(2026, 1, 1));
      final remoteNew = local.copyWith(title: 'Récent', modifiedAt: DateTime(2026, 2, 1));
      final localStamped = local.copyWith(modifiedAt: DateTime(2026, 1, 15));
      var m = mergeEventLists([localStamped], [remoteOld]);
      expect(m.single.title, 'Local');
      m = mergeEventLists([localStamped], [remoteNew]);
      expect(m.single.title, 'Récent');
      // id inconnu côté local → ajouté
      m = mergeEventLists([], [remoteNew]);
      expect(m.single.title, 'Récent');
    });

    test('parseRealtimeMessage : userId extrait', () {
      const msg = '{"event":"postgres_changes","payload":{"data":{"table":"kdanza_state","eventType":"UPDATE","commit_timestamp":"t","record":{"user_id":"u123","payload":{}}}}}';
      final ch = parseRealtimeMessage(msg);
      expect(ch, isNotNull);
      expect(ch!.userId, 'u123');
      expect(ch.eventType, 'UPDATE');
      expect(parseRealtimeMessage('{"event":"phx_reply"}'), isNull);
    });

    test('store.applySharedEvents fusionne sans écraser la version la plus récente', () {
      final day = DateTime(2026, 1, 12);
      final local = ev('s1', day, 600, 660, title: 'Local newer');
      store.setSharedEvents('owner1', [local.copyWith(modifiedAt: DateTime(2026, 2, 1))]);
      store.applySharedEvents('owner1', [local.copyWith(title: 'Remote older', modifiedAt: DateTime(2026, 1, 1))]);
      expect(store.sharedByOwner['owner1']!.single.title, 'Local newer');
      store.applySharedEvents('owner1', [local.copyWith(title: 'Remote newer', modifiedAt: DateTime(2026, 3, 1))]);
      expect(store.sharedByOwner['owner1']!.single.title, 'Remote newer');
    });
  });
}
