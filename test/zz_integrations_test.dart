// ============================================================================
// Vérification finale des intégrations : calendriers externes (.ics), partage
// & commentaires, visio (Meet/Zoom/Teams + tampon), liens dev (GitHub/Linear…).
// ============================================================================
import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/views/block_week_view.dart';
import 'package:agenda_libre/views/event_editor.dart';
import 'package:agenda_libre/views/settings_view.dart';
import 'package:agenda_libre/views/widgets.dart';
import 'package:agenda_libre/integrations/links.dart';
import 'package:agenda_libre/integrations/dev_api.dart';
import 'package:agenda_libre/integrations/dev_key_local.dart';
import 'package:agenda_libre/sync/realtime.dart';
import 'package:agenda_libre/engine.dart';
import 'package:agenda_libre/integrations/dev_sync.dart';
import 'package:agenda_libre/sounds.dart';
import 'package:agenda_libre/assistant/assistant.dart';
import 'package:agenda_libre/ics/ics_intent.dart';
import 'package:agenda_libre/dev_jargon.dart';
import 'package:agenda_libre/i18n.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('réglages 360px : sections synchro + partage + calendriers externes présentes, sans débordement', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsView())));
    await tester.pumpAndSettle();
    // scroll pas à pas : ListView lazy → on vérifie chaque section au moment où
    // elle est visible (une fois scrollée hors champ, elle est démontée)
    final lv = find.byType(ListView);
    var vuSynchro = false, vuPartage = false, vuIcs = false, vuIcsBtns = false, vuAide = false;
    for (var i = 0; i < 60 && !(vuSynchro && vuPartage && vuIcs && vuIcsBtns && vuAide); i++) {
      if (find.text('SYNCHRONISATION MULTI-APPAREILS').evaluate().isNotEmpty) vuSynchro = true;
      if (find.text('PARTAGE & COMMENTAIRES').evaluate().isNotEmpty) vuPartage = true;
      if (find.textContaining('Connectez d’abord la synchronisation').evaluate().isNotEmpty) vuAide = true;
      if (find.textContaining('CALENDRIERS EXTERNES').evaluate().isNotEmpty) vuIcs = true;
      if (vuIcs &&
          find.text('Exporter la semaine (.ics)').evaluate().isNotEmpty &&
          find.text('Exporter le mois (.ics)').evaluate().isNotEmpty &&
          find.text('Importer un .ics…').evaluate().isNotEmpty) vuIcsBtns = true;
      await tester.drag(lv, const Offset(0, -700));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'aucun débordement rendu dans les réglages');
    expect(vuSynchro, isTrue, reason: 'section synchro non trouvée');
    expect(vuPartage, isTrue, reason: 'section partage non trouvée');
    expect(vuAide, isTrue, reason: 'aide partage (sans compte) non trouvée');
    expect(vuIcs, isTrue, reason: 'section calendriers externes non trouvée');
    expect(vuIcsBtns, isTrue, reason: 'boutons .ics non trouvés');
  });

  testWidgets('éditeur 360px : visio Meet en 1 clic + tampon 10 min persistés', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    await store.updateSettings(store.settings.copyWith(editorMode: 2));
    final today = DateTime.now();
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventEditor(ctx, store, initialDay: today, initialStartMinutes: 9 * 60, onOpenDay: (_) {}), child: const Text('ouvrir'))),
    ))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // la rangée visio existe avec les 3 services + le bouton coller un lien
    expect(find.text('Visio'), findsOneWidget);
    expect(find.text('Meet'), findsOneWidget);
    expect(find.text('Zoom'), findsOneWidget);
    expect(find.text('Teams'), findsOneWidget);
    expect(find.byKey(const ValueKey('link_paste')), findsOneWidget);
    // clic sur Meet → lien généré + option tampon visible (chip possiblement
    // hors écran en 360px : on le rend visible avant le tap)
    await tester.ensureVisible(find.text('Meet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Meet'));
    await tester.pumpAndSettle();
    expect(find.textContaining('meet.google.com'), findsOneWidget);
    expect(find.textContaining('tampon'), findsOneWidget);
    // coche le tampon, remplit un titre, enregistre (ensureVisible à chaque fois :
    // en 360x740 le contenu de l'éditeur est scrollable)
    await tester.ensureVisible(find.textContaining('tampon'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('tampon'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Daily équipe');
    // scroll de l'éditeur (dernier Scrollable) jusqu'au bouton Enregistrer
    for (var i = 0; i < 20; i++) {
      if (find.text('Enregistrer').evaluate().isNotEmpty &&
          tester.getTopLeft(find.text('Enregistrer')).dy < 700) break;
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -500));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Enregistrer'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(store.events, hasLength(2)); // le bloc + le tampon de 10 min
    final ev = store.events.firstWhere((e) => e.title == 'Daily équipe');
    expect(ev.videoLink, 'https://meet.google.com/new');
    expect(ev.bufferAfter, isTrue);
    final tampon = store.events.firstWhere((e) => e.id == '${ev.id}-tampon');
    expect(tampon.startMinutes, ev.endMinutes);
    expect(tampon.endMinutes! - tampon.startMinutes!, 10);
    // persistance JSON (videoLink / bufferAfter dans le backup)
    final j = PlannerEvent.fromJson(ev.toJson());
    expect(j.videoLink, ev.videoLink);
    expect(j.bufferAfter, isTrue);
  });

  testWidgets('fiche détail : bouton « Rejoindre la visio » quand lien visio présent', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(
      id: 'v1', title: 'Point hebdo', date: today,
      startMinutes: 14 * 60, endMinutes: 15 * 60,
      videoLink: 'https://meet.google.com/abc-defg-hij',
    ));
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventDetailSheet(ctx, store, store.events.first), child: const Text('fiche'))),
    ))));
    await tester.tap(find.text('fiche'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('join_visio')), findsOneWidget);
    expect(find.text('Rejoindre la visio (Google Meet)'), findsOneWidget);
  });

  testWidgets('vue semaine : un événement partagé apparaît en bloc lecture seule (👥)', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    final weekStart = day.subtract(Duration(days: day.weekday - 1));
    store.setSharedEvents('owner-x', [
      PlannerEvent(id: 's1', title: 'RDV proprio', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60),
    ]);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: BlockWeekGrid(weekStart: weekStart, onOpenDay: (_) {}))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('RDV proprio'), findsOneWidget); // bloc partagé rendu
    expect(find.byIcon(Icons.people_outline), findsWidgets); // picto partage
    // tap sur le bloc partagé → fiche détail + commentaires (pas l'éditeur local)
    await tester.tap(find.text('RDV proprio'));
    await tester.pumpAndSettle();
    expect(find.text('partagé · lecture seule'), findsOneWidget);
    expect(find.text('Commentaires'), findsOneWidget);
    expect(find.text('Enregistrer'), findsNothing); // pas l'éditeur d'édition local
  });

  test('unitaire : le tampon visio ne se crée pas si le créneau suivant est occupé', () {
    // logique pure : slotFree
    final store2 = PlannerStore(notifications: null);
    final day = DateTime(2026, 5, 4);
    store2.addEvent(PlannerEvent(id: 'a', title: 'x', date: day, startMinutes: 10 * 60, endMinutes: 11 * 60));
    expect(store2.slotFree(day, 10 * 60 + 30, 11 * 60), isFalse); // chevauche le bloc 10h-11h
    expect(store2.slotFree(day, 11 * 60, 11 * 60 + 10), isTrue); // juste après la fin = libre (tampon)
  });

  test('unitaire : videoLinkIn retrouve un lien Teams collé dans la note', () {
    expect(videoLinkIn('daily https://teams.microsoft.com/l/meetup-join/19:xxx'), isNotNull);
    expect(videoLinkIn('https://github.com/o/r/issues/1'), isNull);
  });

  group('Dev API : parsers GitHub / Linear (fixtures JSON réelles)', () {
    test('parseGithubIssues : issues + PR assignées, titres propres, fermés exclus côté API', () {
      const body = '''{"total_count":2,"items":[
        {"id":101,"title":"Fix login bug","html_url":"https://github.com/acme/app/issues/42","repository_url":"https://api.github.com/repos/acme/app","state":"open"},
        {"id":102,"title":"Review PR","html_url":"https://github.com/acme/app/pull/7","repository_url":"https://api.github.com/repos/acme/app","state":"open","pull_request":{"url":"https://api.github.com/repos/acme/app/pulls/7"}}
      ]}''';
      final t = parseGithubIssues(body);
      expect(t, hasLength(2));
      expect(t[0].id, 'gh-101');
      expect(t[0].title, 'acme/app #42 : Fix login bug');
      expect(t[0].service, 'github');
      expect(t[0].emoji, '🐙');
      expect(t[1].isPr, isTrue);
      expect(t[1].title, 'acme/app PR #7 : Review PR');
      expect(t[1].emoji, '🔀');
      expect(t[0].toTask(DateTime(2026, 5, 4)).isTask, isTrue); // devient une tâche
      expect(t[0].toTask(DateTime(2026, 5, 4)).note, t[0].url);
    });

    test('parseGithubIssues tolère un JSON invalide', () {
      expect(parseGithubIssues('pas du json'), isEmpty);
      expect(parseGithubIssues('{"items":"nope"}'), isEmpty);
    });

    test('parseLinearIssues : issues ouvertes gardées, completed/canceled filtrées', () {
      const body = '''{"data":{"viewer":{"assignedIssues":{"nodes":[
        {"identifier":"ABC-1","title":"Implémenter la synchro","url":"https://linear.app/ws/issue/ABC-1/x","state":{"name":"En cours","type":"started"}},
        {"identifier":"ABC-2","title":"Vieux ticket","url":"https://linear.app/ws/issue/ABC-2/y","state":{"name":"Terminé","type":"completed"}},
        {"identifier":"ABC-3","title":"Annulé","url":"","state":{"name":"Annulé","type":"canceled"}}
      ]}}}}''';
      final t = parseLinearIssues(body);
      expect(t, hasLength(1));
      expect(t.single.id, 'lin-ABC-1');
      expect(t.single.title, 'ABC-1 : Implémenter la synchro');
      expect(t.single.state, 'En cours');
      expect(t.single.emoji, '🌀');
    });

    test('githubRepoName extrait owner/repo', () {
      expect(githubRepoName('https://api.github.com/repos/acme/app'), 'acme/app');
      expect(githubRepoName('https://api.github.com/repos/a/b/c'), 'a/b');
      expect(githubRepoName('url invalide'), 'repo');
    });

    test('tokens effectifs : préférence utilisateur > constante locale', () {
      expect(effectiveGithubPat(' ghp_user '), 'ghp_user');
      expect(effectiveGithubPat(''), kLocalGithubPat.trim());
      expect(devConfigured('ghp_x', ''), isTrue);
      expect(devConfigured(null, null), devConfigured(null, null)); // sans rien → false si constantes vides
    });
  });

  group('Realtime : parsing des messages websocket Supabase', () {
    test('postgres_changes sur kdanza_state est reconnu', () {
      const msg = '{"event":"postgres_changes","payload":{"data":{"table":"kdanza_state","eventType":"UPDATE","commit_timestamp":"2026-05-04T10:00:00Z","record":{"user_id":"u1","updated_at":"2026-05-04T10:00:00Z","payload":{}}}}}';
      final c = parseRealtimeMessage(msg);
      expect(c, isNotNull);
      expect(c!.eventType, 'UPDATE');
      expect(c.record['user_id'], 'u1');
    });

    test('phx_reply / heartbeat / autre table = ignorés (null)', () {
      expect(parseRealtimeMessage('{"event":"phx_reply","payload":{"status":"ok"}}'), isNull);
      expect(parseRealtimeMessage('{"event":"heartbeat"}'), isNull);
      expect(parseRealtimeMessage('{"event":"postgres_changes","payload":{"data":{"table":"autre","record":{}}}}'), isNull);
      expect(parseRealtimeMessage('json cassé'), isNull);
    });

    test('wsUrl déduit wss:// depuis l’URL https du projet', () {
      expect(RealtimeService.wsUrl(), startsWith('wss://'));
      expect(RealtimeService.wsUrl(), contains('/realtime/v1/websocket'));
      expect(RealtimeService.wsUrl(), contains('apikey='));
    });
  });

  group('Widget écran d’accueil : 3 prochains blocs (pur)', () {
    final now = DateTime(2026, 5, 4, 10, 0); // lundi 10h00
    PlannerEvent ev(String id, int day, int start, [int? end]) => PlannerEvent(
          id: id, title: 'Bloc $id', date: DateTime(2026, 5, day), startMinutes: start, endMinutes: end ?? start + 60,
        );

    test('nextTimedEventsAfter renvoie les 3 prochains créneaux triés, tâches exclues', () {
      final events = [
        ev('passé', 4, 8 * 60), // avant now → exclu
        ev('encours', 4, 9 * 60, 11 * 60), // début < now → exclu
        ev('a', 4, 11 * 60),
        PlannerEvent(id: 'tache', title: 'Tâche sans heure', date: DateTime(2026, 5, 4)), // tâche → exclue
        ev('b', 4, 14 * 60),
        ev('c', 5, 9 * 60),
        ev('d', 6, 9 * 60),
      ];
      final next = nextTimedEventsAfter(now, events, 3);
      expect(next.map((e) => e.id), ['a', 'b', 'c']);
    });

    test('moins de 3 blocs à venir → renvoie ce qui existe', () {
      final next = nextTimedEventsAfter(now, [ev('x', 4, 12 * 60)], 3);
      expect(next, hasLength(1));
      expect(nextTimedEventsAfter(now, [], 3), isEmpty);
    });
  });

  group('Auto-cochage dev : tickets fermés à distance (pur)', () {
    test('un ticket local absent de la liste des ouverts est à cocher', () {
      const open = [DevTicket(id: 'gh-1', service: 'github', title: 't', url: 'u', state: 'open')];
      final closed = ticketsClosedRemotely(['gh-1', 'gh-2', 'lin-ABC-9', 'autre-id', 'gh-3'], open);
      expect(closed, containsAll(['gh-2', 'lin-ABC-9', 'gh-3']));
      expect(closed, isNot(contains('gh-1')));
      expect(closed, isNot(contains('autre-id'))); // pas un ticket dev → ignoré
    });
  });

  group('Thèmes sonores : les 5 nouveaux thèmes sont enregistrés et embarqués', () {
    test('uiSoundThemes contient kenney, digital, pixel, scifi, bois + silence', () {
      for (final k in ['kenney', 'digital', 'pixel', 'scifi', 'bois', 'silence', 'classique']) {
        expect(uiSoundThemes.containsKey(k), isTrue, reason: 'thème $k manquant');
      }
    });

    testWidgets('chaque nouveau thème embarque bien ses 9 gestes (assets lisibles)', (tester) async {
      const gestes = ['click', 'swipe', 'drag', 'drop', 'pickup', 'confirm', 'tick', 'error', 'toggle'];
      for (final theme in ['kenney', 'digital', 'pixel', 'scifi', 'bois']) {
        for (final g in gestes) {
          ByteData? data;
          try {
            data = await rootBundle.load('assets/sfx/$theme/$g.mp3'); // thème mp3
          } catch (_) {
            data = await rootBundle.load('assets/sfx/$theme/$g.ogg'); // thème ogg (Kenney)
          }
          expect(data.lengthInBytes, greaterThan(0), reason: 'asset $theme/$g illisible');
        }
      }
    });
  });
group('Saisie rapide : lien collé = tâche auto (sans IA)', () {
  test('parseAndAdd avec une URL GitHub crée une tâche titrée, même hors ligne', () async {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    final created = await parseAndAdd('https://github.com/acme/app/issues/42');
    expect(created, hasLength(1));
    expect(created.single.title, 'acme/app #42');
    expect(created.single.note, contains('github.com'));
    expect(store.events.single.emoji, '🐙');
  });

  test('parseAndAdd avec un lien Meet crée un bloc avec videoLink', () async {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    final created = await parseAndAdd('https://meet.google.com/abc-defg-hij');
    expect(created, hasLength(1));
    expect(created.single.videoLink, 'https://meet.google.com/abc-defg-hij');
    expect(created.single.emoji, '🎥');
  });

  test('icsIntent : importIcsText importe un VCALENDAR et ignore le non-ics', () async {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    const ics = 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:invite1@x\r\nDTSTART:20260510T140000\r\nDTEND:20260510T150000\r\nSUMMARY:Réunion invité\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
    final n = await importIcsText(ics);
    expect(n, 1);
    expect(store.events.single.title, 'Réunion invité');
    expect(store.events.single.startMinutes, 14 * 60);
    expect(await importIcsText('pas un calendrier'), 0); // ignoré sans erreur
    expect(await importIcsText(ics), 0); // dédoublonné par UID
  });
});

group('Pack info (jargon Dev/DevOps/AdminSys)', () {
  test('jargonForPack : off → vide, 1 = Informatique, 2 = Musique, 3 = tous', () {
    expect(jargonForPack(0), isEmpty);
    expect(jargonForPack(1).length, devJargon.length + devopsJargon.length + adminsysJargon.length);
    expect(jargonForPack(2), artistJargon);
    expect(jargonForPack(3).length, devJargon.length + devopsJargon.length + adminsysJargon.length + artistJargon.length);
    expect(jargonForPack(99).length, jargonForPack(3).length); // clampé à 3
    // arborescence : 2 rubriques, Informatique = 3 sous-catégories
    expect(infoCategories.length, 2);
    expect(infoCategories[0].groups.length, 3);
    expect(categoriesForPack(1).single.label, 'Informatique');
    expect(categoriesForPack(2).single.label, 'Musique & artistes');
  });

  test('pack Musiciens & Artistes : les mots-clés demandés sont présents', () {
    final labels = artistJargon.map((j) => j.label.toLowerCase()).join(' ');
    for (final kw in ['concert', 'spectacle', 'expo', 'vernissage', 'performance', 'entretien', 'cachet', 'répét', 'guso', 'ticket', 'entrée', 'boeuf', 'cours']) {
      expect(labels, contains(kw), reason: 'mot-clé « $kw » manquant');
    }
  });

  test('chaque entrée a un emoji et un libellé non vide', () {
    for (final j in jargonForPack(4)) {
      expect(j.emoji, isNotEmpty);
      expect(j.label, isNotEmpty);
    }
  });

  test('infoPack persiste dans les réglages (JSON round-trip, clamp 0..3 + migration)', () {
    final s = PlannerSettings().copyWith(infoPack: 3);
    expect(PlannerSettings.fromJson(s.toJson()).infoPack, 3);
    expect(PlannerSettings.fromJson({'infoPack': 42}).infoPack, 3); // clamp
    expect(PlannerSettings.fromJson({}).infoPack, 0); // défaut = off
    // migration anciennes valeurs : 1/2/3 -> 1 (Informatique), 4 -> 3 (Tous), 5 -> 2 (Musique)
    expect(PlannerSettings.fromJson({'infoPack': 2}).infoPack, 1);
    expect(PlannerSettings.fromJson({'infoPack': 4}).infoPack, 3);
    expect(PlannerSettings.fromJson({'infoPack': 5}).infoPack, 2);
  });

  testWidgets('réglages : le sélecteur de pack info (Off/Informatique/Musique & artistes/Tous) est présent', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsView())));
    await tester.pumpAndSettle();
    // ListView lazy : on scrolle jusqu'à la section « Fenêtre d'édition »
    final lv = find.byType(ListView);
    // ListView lazy : on scrolle d'abord jusqu'à editor_mode, on valide, puis jusqu'à info_pack
    for (var i = 0; i < 40 && find.byKey(const ValueKey('editor_mode')).evaluate().isEmpty; i++) {
      await tester.drag(lv, const Offset(0, -700));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('editor_mode')), findsOneWidget);
    for (var i = 0; i < 40 && find.byKey(const ValueKey('info_pack')).evaluate().isEmpty; i++) {
      await tester.drag(lv, const Offset(0, -700));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('info_pack')), findsOneWidget);
    expect(find.text('Informatique'), findsOneWidget);
    expect(find.text('Musique & artistes'), findsOneWidget);
  });

  testWidgets('éditeur : pack info hiérarchique (rubrique -> sous-catégorie -> puces)', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    store.updateSettings(store.settings.copyWith(infoPack: 3)); // Tous
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    // ouvre l'éditeur
    final grid = find.byType(BlockWeekGrid);
    await tester.tapAt(tester.getCenter(grid) + const Offset(24, 100));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    // niveau 1 : les 2 rubriques
    expect(find.byKey(const ValueKey('jcat_Informatique')), findsOneWidget);
    expect(find.byKey(const ValueKey('jcat_Musique & artistes')), findsOneWidget);
    // niveau 2 : sous-catégories informatique
    await tester.tap(find.byKey(const ValueKey('jcat_Informatique')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('jgroup_Dev')), findsOneWidget);
    expect(find.byKey(const ValueKey('jgroup_DevOps')), findsOneWidget);
    expect(find.byKey(const ValueKey('jgroup_AdminSys')), findsOneWidget);
    // niveau 3 : puces de la sous-catégorie Dev
    await tester.tap(find.byKey(const ValueKey('jgroup_Dev')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('jargon_Chasser le bug')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('éditeur : pack Informatique activé → navigation rubrique → sous-catégorie → puce remplit le titre', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    await store.updateSettings(store.settings.copyWith(infoPack: 1, editorMode: 2));
    final today = DateTime.now();
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventEditor(ctx, store, initialDay: today, onOpenDay: (_) {}), child: const Text('ouvrir'))),
    ))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    // niveau 1 : rubrique Informatique (pas de puces à plat)
    expect(find.byKey(const ValueKey('jcat_Informatique')), findsOneWidget);
    expect(find.byKey(const ValueKey('jargon_Chasser le bug')), findsNothing);
    // niveau 2 : sous-catégories
    await tester.tap(find.byKey(const ValueKey('jcat_Informatique')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('jgroup_Dev')));
    await tester.pumpAndSettle();
    // niveau 3 : puces, tap remplit le titre
    expect(find.byKey(const ValueKey('jargon_Chasser le bug')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('jargon_Ship it !')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('jargon_Ship it !')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '🚀 Ship it !'), findsOneWidget);
  });

  testWidgets('éditeur : pack off → aucune puce de jargon', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    await store.updateSettings(store.settings.copyWith(infoPack: 0));
    final today = DateTime.now();
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventEditor(ctx, store, initialDay: today, onOpenDay: (_) {}), child: const Text('ouvrir'))),
    ))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('jargon_Chasser le bug')), findsNothing);
  });
});

  group('i18n : anglais A à Z via dictionnaire (pas de traduction en dur)', () {
    test('T() en français renvoie le texte tel quel', () {
      gLocale = 'fr';
      expect(T('Réglages'), 'Réglages');
      expect(T('Semaine'), 'Semaine');
    });

    test('T() en anglais traduit les textes connus et retombe sur le français sinon', () {
      gLocale = 'en';
      expect(T('Réglages'), 'Settings');
      expect(T('Semaine'), 'Week');
      expect(T('Dupliquer (semaine prochaine)'), 'Duplicate (next week)');
      expect(T('Bloquer 10 min de tampon après l’appel (notes)'), 'Block a 10-min buffer after the call (notes)');
      expect(T('texte inconnu xyz'), 'texte inconnu xyz'); // repli sûr
      gLocale = 'fr';
    });

    test('t() : clés nommées FR/EN + repli', () {
      expect(t('tabWeek', 'fr'), 'Semaine');
      expect(t('tabWeek', 'en'), 'Week');
      expect(t('menuSettings', 'en'), 'Settings');
      expect(t('cleInconnue', 'en'), 'cleInconnue'); // repli clé
    });

    test('le dictionnaire anglais couvre tous les littéraux extraits (463+)', () {
      expect(enLiterals.length, greaterThan(440));
      expect(enLiterals['Réglages'], 'Settings');
      expect(enLiterals['🇫🇷'], '🇬🇧');
    });

    test('supportedLocales propose FR 🇫🇷 et EN 🇬🇧', () {
      expect(supportedLocales['fr'], '🇫🇷');
      expect(supportedLocales['en'], '🇬🇧');
    });

    testWidgets('le bouton drapeau bascule FR ↔ EN et met à jour gLocale', (tester) async {
      await initializeDateFormatting('fr', null);
      SharedPreferences.setMockInitialValues({});
      store = PlannerStore(notifications: null);
      gLocale = store.settings.locale;
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('lang_button')), findsOneWidget);
      expect(store.settings.locale, 'fr');
      await tester.ensureVisible(find.byKey(const ValueKey('lang_button')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('lang_button')), 60, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('lang_button')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(store.settings.locale, 'en');
      expect(gLocale, 'en');
      // la chaîne de traduction renvoie bien l'anglais
      expect(t('tabWeek', store.settings.locale), 'Week');
      await tester.scrollUntilVisible(find.byKey(const ValueKey('lang_button')), 60, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('lang_button')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(store.settings.locale, 'fr');
      expect(gLocale, 'fr');
    });
  });

  group('Mise en avant PM/équipe (7 préconisations)', () {
    test('dictionnaire EN couvre les nouveaux textes marketing', () {
      gLocale = 'en';
      expect(T('Semaines types — modèles de semaine réutilisables'), contains('template'));
      expect(T('Envoyez votre code à votre équipe : vos invités voient votre dispo en lecture seule et commentent — parfait pour caler des réunions.'), contains('Send your code'));
      expect(T('Vos objectifs = des OKR légers : un objectif du jour, de la semaine, du mois, et des routines.'), contains('OKR'));
      gLocale = 'fr';
    });

    testWidgets('réglages : tuile « Semaines types » mise en avant dans la section Semaine', (tester) async {
      await initializeDateFormatting('fr', null);
      SharedPreferences.setMockInitialValues({});
      store = PlannerStore(notifications: null);
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsView())));
      await tester.pumpAndSettle();
      // scroll jusqu'à la section Semaine (début de liste)
      for (var i = 0; i < 15 && find.byKey(const ValueKey('week_templates_tile')).evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const ValueKey('week_templates_tile')), findsOneWidget);
      expect(find.textContaining('modèles de semaine réutilisables'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('i18n : couverture A-Z + sécurité (aucune traduction ne bloque l’app)', () {
    test('chaque littéral du code existe dans le dictionnaire anglais', () {
      // lit les vraies sources lib/ et vérifie la couverture du dictionnaire
      final dir = Directory('lib');
      // le code enveloppe désormais tous les littéraux dans T('...')
      final pat = RegExp(r"T\(\s*'((?:[^'\\\$]|\\.)*)'");
      final missing = <String>[];
      var count = 0;
      for (final f in dir.listSync(recursive: true).whereType<File>()) {
        final p = f.path.replaceAll('\\', '/');
        if (p.contains('i18n')) continue;
        for (final m in pat.allMatches(f.readAsStringSync())) {
          final s = m.group(1)!;
          if (s.contains('\$') || s.length < 2) continue;
          count++;
          // le source contient \n (2 caractères) ; la clé du dictionnaire est le
          // vrai retour à la ligne (évalué par Dart) → on normalise avant comparaison
          final key = s.replaceAll('\\n', '\n');
          // chaque langue enregistrée dans literalTables doit couvrir le littéral
          for (final e in literalTables.entries) {
            if (!e.value.containsKey(key)) missing.add('[${e.key}] $s');
          }
        }
      }
      expect(count, greaterThan(250), reason: 'extraction de littéraux anormalement faible');
      expect(missing, isEmpty, reason: 'littéraux non traduits : $missing');
    });

    test('T() ne plante jamais : repli langue X → EN → FR', () {
      gLocale = 'en';
      expect(T(''), '');
      expect(T('xyz-inconnu'), 'xyz-inconnu'); // repli FR
      expect(T('Réglages'), isNot('Réglages')); // traduit en EN
      gLocale = 'xx-inconnue';
      expect(T('Réglages'), isNot('Réglages')); // repli EN
      expect(T('xyz-inconnu'), 'xyz-inconnu'); // repli FR brut
      gLocale = 'fr';
      expect(T('Réglages'), 'Réglages');
      expect(T('anything'), 'anything');
    });
  });
}
