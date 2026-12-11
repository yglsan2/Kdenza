import 'package:agenda_libre/engine.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/integrations/dev_api.dart';
import 'package:agenda_libre/integrations/dev_api2.dart';
import 'package:agenda_libre/meeting_note.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/reports.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/sync/dispo.dart';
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

  PlannerEvent ev(String id, DateTime day, int start, int end, {String note = '', String? videoLink}) =>
      PlannerEvent(id: id, title: 'Bloc $id', date: day, startMinutes: start, endMinutes: end, note: note, videoLink: videoLink);

  group('P2 tampons avant réunion', () {
    test('bufferBeforeFor : prepBuffer sur réunion, 0 sinon', () {
      store.settings = store.settings.copyWith(prepBufferMinutes: 15);
      final meeting = ev('m', DateTime(2026, 1, 12), 600, 660, videoLink: 'https://meet/x');
      final focus = ev('f', DateTime(2026, 1, 12), 600, 660);
      expect(store.bufferBeforeFor(meeting), 15);
      expect(store.bufferBeforeFor(focus), 0);
      expect(store.effectiveStartOf(meeting), 585);
    });

    test('conflictsFor inclut le tampon de prépa', () {
      store.settings = store.settings.copyWith(prepBufferMinutes: 15);
      final day = DateTime(2026, 1, 12);
      final meeting = ev('m', day, 600, 660, videoLink: 'https://meet/x');
      final other = ev('o', day, 590, 600); // 9h50–10h00 : chevauche seulement avec le tampon de prépa
      store.events.addAll([meeting, other]);
      expect(store.conflictsFor(meeting), isNotEmpty);
      expect(store.hasConflict(meeting), isTrue);
      store.settings = store.settings.copyWith(prepBufferMinutes: 0);
      expect(store.conflictsFor(meeting), isEmpty);
    });

    test('findFreeSlots : masque de jours + bufferBefore', () {
      final day = DateTime(2026, 1, 12); // lundi
      final busy = ev('b', day, 600, 660, videoLink: 'https://meet/x');
      final slots = findFreeSlots(
        events: [busy],
        from: DateTime(2026, 1, 12, 8, 0),
        durationMinutes: 60,
        daysAhead: 7,
        maxResults: 10,
        bufferBefore: store.bufferBeforeFor,
        weekdaysMask: 0x01, // lundi uniquement
      );
      // tous les créneaux sont un lundi
      expect(slots, isNotEmpty);
      expect(slots.every((s) => s.day.weekday == 1), isTrue);
      // le créneau 9h00 (600) est exclu à cause du tampon de prépa (0 par défaut ici)
      store.settings = store.settings.copyWith(prepBufferMinutes: 15);
      final slots2 = findFreeSlots(
        events: [busy],
        from: DateTime(2026, 1, 12, 8, 0),
        durationMinutes: 60,
        daysAhead: 7,
        maxResults: 10,
        bufferBefore: store.bufferBeforeFor,
        weekdaysMask: 0x01,
      );
      expect(slots2.any((s) => s.startMinutes == 600), isFalse, reason: '9h00-10h00 doit être occupé (tampon prépa 15 min avant 10h00)');
      expect(slots2.any((s) => s.startMinutes == 660), isTrue);
    });
  });

  group('P3 replan : undo + débordement inter-jours', () {
    test('replan décale, undo restaure', () async {
      final day = DateTime(2026, 1, 12);
      final overran = ev('a', day, 540, 600); // 9h00–10h00
      final next = ev('b', day, 600, 660); // 10h00–11h00
      store.events.addAll([overran, next]);
      store.settings = store.settings.copyWith(autoReplan: true);
      final moved = await store.replanAfterOverrun(day, overran, 30);
      expect(moved, 1);
      final b = store.events.firstWhere((e) => e.id == 'b');
      expect(b.startMinutes, 630); // décalé à 10h30
      expect(store.hasUndoableReplan, isTrue);
      final n = await store.undoLastReplan();
      expect(n, 1);
      expect(store.events.firstWhere((e) => e.id == 'b').startMinutes, 600);
      expect(store.hasUndoableReplan, isFalse);
    });

    test('replan déborde sur le lendemain si plus de place dans la journée', () async {
      final day = DateTime(2026, 1, 12);
      final overran = ev('a', day, 540, 600);
      final next = ev('b', day, 600, 660);
      store.events.addAll([overran, next]);
      store.settings = store.settings.copyWith(autoReplan: true, gridEndHour: 10); // journée finie à 10h
      final moved = await store.replanAfterOverrun(day, overran, 30);
      expect(moved, 1);
      final b = store.events.firstWhere((e) => e.id == 'b');
      expect(b.date.day, 13, reason: 'le bloc doit déborder sur le mardi 13');
      expect(b.startMinutes, 8 * 60); // premier créneau du lendemain (grille à 8h)
    });
  });

  group('P4 dispo : fuseau + réglages', () {
    test('buildAvailabilityText inclut le fuseau horaire', () {
      store.settings = store.settings.copyWith(timeZoneName: 'Europe/Paris');
      final slots = [FreeSlot(DateTime(2026, 1, 12), 540, 600)];
      final t = buildAvailabilityText(slots);
      expect(t, contains('Europe/Paris'));
      expect(t, contains('9h00'));
    });
  });

  group('P8 sondage : gagnant + récap', () {
    test('pollWinner : max, égalité → lettre la plus tôt, vide → none', () {
      expect(pollWinner({'A': 2, 'B': 3}), 'B');
      expect(pollWinner({'B': 2, 'A': 2}), 'A');
      expect(pollWinner({}), '');
    });

    test('parsePollVotes ignore la ligne d’instruction', () {
      final v = parsePollVotes(['🗳️ Sondage : Q\nA) x\nB) y\nVotez en répondant « +A », « +B »…', '+B', '+A']);
      expect(v['A'], 1);
      expect(v['B'], 1);
    });

    test('parsePollOptions + buildPollResultText', () {
      final body = '🗳️ Sondage : Réunion ?\nA) lun 12 janv · 9h00–10h00\nB) mar 13 janv · 14h00–15h00\nVotez en répondant « +A », « +B »…';
      final opts = parsePollOptions(body);
      expect(opts.length, 2);
      expect(opts[0], startsWith('A)'));
      final recap = buildPollResultText('Réunion ?', opts, {'A': 1, 'B': 2}, locale: 'fr');
      expect(recap, contains('créneau gagnant : B'));
      expect(recap, contains('2 vote(s)'));
    });
  });

  group('P5 dev : filtres, tri, synchro inverse', () {
    test('splitExcludeLabels + filterExcludedLabels', () {
      expect(splitExcludeLabels('Wontfix, Backlog ,,'), ['wontfix', 'backlog']);
      const t1 = DevTicket(id: 'gh-1', service: 'github', title: 'A', url: 'https://github.com/o/r/issues/1', state: 'open', labels: ['Wontfix']);
      const t2 = DevTicket(id: 'gh-2', service: 'github', title: 'B', url: 'https://github.com/o/r/issues/2', state: 'open', labels: ['urgent']);
      final f = filterExcludedLabels([t1, t2], ['wontfix']);
      expect(f.length, 1);
      expect(f.first.title, 'B');
    });

    test('sortTicketsForImport : issues avant PR, puis service, puis titre', () {
      const pr = DevTicket(id: 'gh-9', service: 'github', title: 'PR', url: 'u', state: 'open', isPr: true);
      const i2 = DevTicket(id: 'lin-1', service: 'linear', title: 'Z', url: 'u', state: 'open');
      const i1 = DevTicket(id: 'gh-1', service: 'github', title: 'A', url: 'u', state: 'open');
      final s = sortTicketsForImport([pr, i2, i1]);
      expect(s.map((t) => t.id), ['gh-1', 'lin-1', 'gh-9']);
    });

    test('parseGithubIssueRef + doneCommentBody', () {
      final r = parseGithubIssueRef('https://github.com/owner/repo/pull/42');
      expect(r, isNotNull);
      expect(r!.repo, 'owner/repo');
      expect(r.number, '42');
      expect(parseGithubIssueRef('https://example.com/x'), isNull);
      expect(doneCommentBody('Fix bug'), contains('Fix bug'));
      expect(doneCommentBody('Fix bug'), startsWith('✅'));
    });
  });

  group('P6 rapport : deltas + texte', () {
    test('compareWeekReports + buildWeekReportText', () {
      final day = DateTime(2026, 1, 12);
      store.events.add(ev('x', day, 540, 660)); // 2h planifiées lundi
      final r = computeWeekReport(day);
      final prev = computeWeekReport(day.subtract(const Duration(days: 7)));
      final d = compareWeekReports(prev, r);
      expect(d.plannedDelta, 120);
      final txt = buildWeekReportText(r, locale: 'fr', delta: d);
      expect(txt, contains('Rapport de la semaine du'));
      expect(txt, contains('2h00'));
      expect(txt, contains('vs semaine précédente'));
      gLocale = 'en';
      final txtEn = buildWeekReportText(r, locale: 'en', delta: d);
      expect(txtEn, contains('Week report for'));
      expect(txtEn, contains('vs previous week'));
      gLocale = 'fr';
    });
  });

  group('P9 note : actions cochables', () {
    test('extractActionItems', () {
      const note = 'Réunion\n☐ Envoyer le CR à Sarah\n  ☐ Relire le doc\ntexte\n☐';
      expect(extractActionItems(note), ['Envoyer le CR à Sarah', 'Relire le doc']);
    });
  });

  group('P7 statut de synchro + nouveaux réglages', () {
    test('SyncStatus JSON round-trip', () {
      final st = SyncStatus(ok: true, at: DateTime(2026, 1, 12, 10, 30), detail: 'OK', events: 5);
      final back = SyncStatus.fromJson(st.toJson());
      expect(back.ok, isTrue);
      expect(back.events, 5);
      expect(back.at, st.at);
    });

    test('PlannerSettings : nouveaux champs persistés (round-trip JSON)', () {
      final s = PlannerSettings(prepBufferMinutes: 10, dispoWeekdays: 0x1F, dispoSlotMinutes: 90, dispoDaysAhead: 30, devExcludeLabels: 'wontfix, backlog');
      final back = PlannerSettings.fromJson(s.toJson());
      expect(back.prepBufferMinutes, 10);
      expect(back.dispoWeekdays, 0x1F);
      expect(back.dispoSlotMinutes, 90);
      expect(back.dispoDaysAhead, 30);
      expect(back.devExcludeLabels, 'wontfix, backlog');
      // défauts backward-compat
      expect(PlannerSettings.fromJson(const {}).dispoWeekdays, 0x7F);
    });
  });
}
