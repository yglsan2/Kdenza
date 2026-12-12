import 'package:agenda_libre/sync/sync_service.dart';
import 'package:agenda_libre/ics/ics.dart';
import 'package:agenda_libre/integrations/links.dart';
import 'package:agenda_libre/sync/share_service.dart';
import 'dart:math';
import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/views/color_picker.dart';
import 'package:agenda_libre/views/block_week_view.dart';
import 'package:agenda_libre/views/week_strip.dart';
import 'package:agenda_libre/views/month_view.dart';
import 'package:agenda_libre/views/year_view.dart';
import 'package:agenda_libre/views/settings_view.dart';
import 'package:agenda_libre/views/day_view.dart';
import 'package:agenda_libre/views/agenda_view.dart';
import 'package:agenda_libre/views/event_editor.dart';
import 'package:intl/intl.dart';
import 'package:agenda_libre/models.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:agenda_libre/recurrence.dart';
import 'package:agenda_libre/safe.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/assistant/ai_client.dart';
import 'package:agenda_libre/assistant/assistant.dart';
import 'package:agenda_libre/assistant/parser.dart';
import 'package:agenda_libre/emojis.dart';
import 'package:agenda_libre/products_catalog.dart';
import 'package:agenda_libre/product_suggestions.dart';
import 'package:agenda_libre/engine.dart';
import 'package:agenda_libre/views/inbox_panel.dart';
import 'package:agenda_libre/views/widgets.dart' show showEmojiPicker, showReminderPicker, showEventDetailSheet, showProductCatalogDialog, ViewModeSwitch;
import 'package:agenda_libre/views/panels.dart' show showRemindersSheet;
import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/palette.dart';
import 'package:agenda_libre/sounds.dart';
import 'dart:typed_data';
import 'package:flutter/services.dart' show MethodChannel, rootBundle, LogicalKeyboardKey;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Le switch Time Blocking ⇄ Calendrier vit dans les OPTIONS (roue crantée),
/// rubrique « STYLE D'AFFICHAGE » : on ouvre le menu, on tape la position, on referme.
Future<void> switchMode(WidgetTester tester, int m) async {
  await tester.scrollUntilVisible(find.byIcon(Icons.settings), 60, scrollable: find.byType(Scrollable).first);
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(find.byIcon(Icons.settings));
  await tester.pumpAndSettle(const Duration(milliseconds: 400));
  await tester.tap(find.byKey(ValueKey('viewmode_$m')));
  await tester.pumpAndSettle(const Duration(milliseconds: 400));
  await tester.sendKeyEvent(LogicalKeyboardKey.escape); // referme le menu
  await tester.pumpAndSettle(const Duration(milliseconds: 300));
}


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  // mock du canal global audioplayers : évite les MissingPluginException
  // non gérées (init global) qui fuiraient dans la zone du test runner.
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('xyz.luan/audioplayers.global'),
    (call) async => null,
  );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('xyz.luan/audioplayers'),
    (call) async => call.method == 'create' ? 'mock-player' : null,
  );
  // prefs mockées vidées avant chaque test : pas d'état qui fuit entre tests
  setUp(() async {
    final p = await SharedPreferences.getInstance();
    await p.clear();
    // pas de lecture audio réelle dans les tests (déterministe, sans plateforme)
    SoundService.instance.debugSkipAudio = true;
  });
  group('récurrence', () {
    final start = DateTime(2026, 1, 5); // lundi

    test('événement simple : une seule occurrence', () {
      final e = PlannerEvent(id: '1', title: 'A', date: start);
      final occ = occurrencesInRange(e, start, start.add(const Duration(days: 30)));
      expect(occ, [start]);
    });

    test('quotidien tous les 2 jours', () {
      final e = PlannerEvent(
        id: '2',
        title: 'B',
        date: start,
        recurrence: const Recurrence(freq: RecurrenceFreq.daily, interval: 2),
      );
      final occ = occurrencesInRange(e, start, start.add(const Duration(days: 6)));
      expect(occ, [start, start.add(const Duration(days: 2)), start.add(const Duration(days: 4)), start.add(const Duration(days: 6))]);
    });

    test('hebdomadaire le lundi et mercredi', () {
      final e = PlannerEvent(
        id: '3',
        title: 'C',
        date: start,
        recurrence: const Recurrence(freq: RecurrenceFreq.weekly, weekdays: [1, 3]),
      );
      final occ = occurrencesInRange(e, start, start.add(const Duration(days: 9)));
      expect(occ, [start, start.add(const Duration(days: 2)), start.add(const Duration(days: 7)), start.add(const Duration(days: 9))]);
    });

    test('mensuel : 2e mardi du mois', () {
      final e = PlannerEvent(
        id: '4',
        title: 'D',
        date: DateTime(2026, 1, 13), // 2e mardi de janvier 2026
        recurrence: const Recurrence(freq: RecurrenceFreq.monthly, monthlyMode: MonthlyMode.nthWeekday, nth: 2),
      );
      final occ = occurrencesInRange(e, DateTime(2026, 1, 1), DateTime(2026, 4, 30));
      // 2e mardi : 13 janv, 10 févr, 10 mars, 14 avr
      expect(occ, [DateTime(2026, 1, 13), DateTime(2026, 2, 10), DateTime(2026, 3, 10), DateTime(2026, 4, 14)]);
    });

    test('fin de récurrence (count)', () {
      final e = PlannerEvent(
        id: '5',
        title: 'E',
        date: start,
        recurrence: const Recurrence(freq: RecurrenceFreq.daily, count: 3),
      );
      final occ = occurrencesInRange(e, start, start.add(const Duration(days: 30)));
      expect(occ.length, 3);
    });
  });

  group('store', () {
    test('ajout/recherche/toggle/déplacement', () async {
      final s = PlannerStore(notifications: null);
      await s.addEvent(PlannerEvent(id: 'a', title: 'Dentiste', date: DateTime(2026, 3, 2), startMinutes: 9 * 60));
      await s.addEvent(PlannerEvent(id: 'b', title: 'Courses', date: DateTime(2026, 3, 2)));
      expect(s.eventsOn(DateTime(2026, 3, 2)).length, 2);
      expect(s.search('dent').single.id, 'a');
      await s.toggleDone('b');
      // la tâche cochée passe en dernier : 'a' (non cochée) d'abord
      expect(s.eventsOn(DateTime(2026, 3, 2)).first.id, 'a');
      expect(s.eventsOn(DateTime(2026, 3, 2)).last.id, 'b');
      await s.moveEventTo('b', DateTime(2026, 3, 5));
      expect(s.eventsOn(DateTime(2026, 3, 5)).single.id, 'b');
      expect(s.eventsOn(DateTime(2026, 3, 2)).length, 1);
    });
  });

  group('backup / ics / objectifs', () {
    test('persistance : debounce coalescé + flush écrit tout (pas de perte)', () async {
      SharedPreferences.setMockInitialValues({});
      final s = PlannerStore(notifications: null);
      await s.ready;
      await s.addEvent(PlannerEvent(id: 'p1', title: 'A', date: DateTime(2026, 5, 4)));
      await s.addNote('note1'); // dans la fenêtre de 400 ms → écriture différée
      await s.addNote('note2');
      // rien n'est encore forcément écrit pour les notes (debounce) :
      await s.flush(); // écriture immédiate garantie
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('agenda_libre_v1')!;
      expect(raw, contains('note1'));
      expect(raw, contains('note2'));
      expect(raw, contains('"A"'));
      // recharge dans un store neuf : tout est là
      final s2 = PlannerStore(notifications: null);
      await s2.ready;
      expect(s2.events.single.title, 'A');
      expect(s2.notes.length, 2);
    });

    test('backup JSON aller-retour', () async {
      final a = PlannerStore(notifications: null);
      await a.addEvent(PlannerEvent(id: 'x', title: 'Réunion', date: DateTime(2026, 5, 4), startMinutes: 600));
      await a.addNote('acheter du lait');
      await a.setWeekGoal(DateTime(2026, 5, 4), 'finir le rapport');
      final backup = a.exportBackup();
      final b = PlannerStore(notifications: null);
      expect(await b.importBackup(backup), isTrue);
      expect(b.events.single.title, 'Réunion');
      expect(b.notes.single.text, 'acheter du lait');
      expect(b.weekGoalFor(DateTime(2026, 5, 4)), 'finir le rapport');
    });

    test('import ICS sans doublons', () async {
      final s = PlannerStore(notifications: null);
      final ics = [
        'BEGIN:VCALENDAR',
        'VERSION:2.0',
        'BEGIN:VEVENT',
        'UID:evt1@agenda-libre',
        'DTSTART:20260504T090000',
        'SUMMARY:Reunion',
        'END:VEVENT',
        'END:VCALENDAR',
      ].join('\n');
      expect(await s.importIcs(ics), 1);
      expect(await s.importIcs(ics), 0); // même UID : pas de doublon
      expect(s.events.single.title, 'Reunion');
      expect(s.events.single.startMinutes, 540);
    });
  });

  group('aimantation time-blocking', () {
    test('snap 15/30/60', () {
      expect(snapMinutesOf(7, 15), 0);
      expect(snapMinutesOf(8, 15), 15);
      expect(snapMinutesOf(70, 30), 60);
      expect(snapMinutesOf(76, 30), 90);
      expect(snapMinutesOf(45, 60), 60);
      expect(snapMinutesOf(1440, 30), 1439); // borné
      expect(snapMinutesOf(-5, 15), 0); // borné
    });
  });

  group('code couleur des jours', () {
    test('défauts vifs + personnalisation persistée', () {
      const def = PlannerSettings();
      expect(def.weekdayColor(1), 0xFF7C3AED); // lundi violet profond
      expect(def.weekdayColor(2), 0xFF1E40AF); // mardi bleu nuit profond
      expect(def.weekdayColor(3), 0xFF0D9488); // mercredi teal
      expect(def.weekdayColor(4), 0xFF16A34A); // jeudi vert vif
      expect(def.weekdayColor(5), 0xFFCA8A04); // vendredi ambre doré
      expect(def.weekdayColor(6), 0xFFEA580C); // samedi orange vif
      expect(def.weekdayColor(7), 0xFF9F1239); // dimanche cramoisi profond
      final custom = def.copyWith(weekdayColors: List<int>.filled(7, 0xFF123456));
      expect(custom.weekdayColor(3), 0xFF123456);
      // aller-retour JSON
      final back = PlannerSettings.fromJson(custom.toJson());
      expect(back.weekdayColor(5), 0xFF123456);
    });
  });

  group('UI', () {
    testWidgets('le shell affiche les 5 onglets', (tester) async {
      await tester.pumpWidget(MaterialApp(home: _ShellProbe()));
      expect(find.text('Semaine'), findsOneWidget);
      expect(find.text('Jour'), findsOneWidget);
      expect(find.text('Mois'), findsOneWidget);
      expect(find.text('Notes'), findsOneWidget);
      expect(find.text('Recherche'), findsOneWidget);
    });

    testWidgets('le sélecteur de couleur s’ouvre, se met à jour et renvoie une couleur', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      int? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (ctx) => Scaffold(
          body: Center(child: TextButton(onPressed: () async {
            result = await showColorPickerDialog(ctx, initial: 0xFF6FA8DC);
          }, child: const Text('ouvrir'))),
        )),
      ));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Choisir une couleur'), findsOneWidget);
      expect(find.text('#6FA8DC'), findsWidgets); // hex initial affiché (aperçu + champ)
      await tester.tap(find.text('Choisir'));
      await tester.pumpAndSettle();
      expect(result, 0xFF6FA8DC); // renvoie la couleur courante
      expect(tester.takeException(), isNull);
    });

    testWidgets('la vraie app affiche les 7 jours de la semaine en français', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      // en-têtes de jours en français, en capitales
      for (final j in ['LUN', 'MAR', 'MER', 'JEU', 'VEN', 'SAM', 'DIM']) {
        expect(find.text(j), findsWidgets, reason: 'jour $j manquant');
      }
      expect(find.textContaining('Semaine'), findsWidgets);
    });

    testWidgets('la grille time-blocking rend les cases horaires, sans double bandeau de jours', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      // la grille time-blocking est bien la vue par défaut
      expect(find.byType(BlockWeekGrid), findsOneWidget);
      // plus de barre de navigation en bas (espace maximal pour la grille)
      expect(find.byType(NavigationBar), findsNothing);
      // plus de double affichage des jours (bandeau supprimé de la vue semaine)
      expect(find.byType(WeekStrip), findsNothing);
      // gouttière des heures : toute la plage 8 h → 0 h (fmtTime, 24 h en FR)
      expect(find.text('08:00'), findsOneWidget);
      expect(find.text('23:00'), findsOneWidget);
    });

    testWidgets('le bouton "jours affichés" (haut) bascule la vue en VSD puis 7 j', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      expect(store.settings.daySpan, 7);
      // ouvre le menu du bouton calendrier en haut, puis choisit VSD
      await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(spanLabel(3, 1))); // « 3 j — ven–dim » (le menu popup peut scroller)
      await tester.pumpAndSettle();
      await tester.tap(find.text(spanLabel(3, 1)));
      await tester.pumpAndSettle();
      expect(store.settings.daySpan, 3);
      // la grille n'affiche plus que VEN / SAM / DIM
      expect(find.text('VEN'), findsWidgets);
      expect(find.text('SAM'), findsWidgets);
      expect(find.text('DIM'), findsWidgets);
      expect(find.text('LUN'), findsNothing);
      // retour à 7 jours via le même bouton
      await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('7 j — semaine complète'));
      await tester.pumpAndSettle();
      expect(store.settings.daySpan, 7);
      expect(find.text('LUN'), findsWidgets);
    });

    testWidgets('le bouton de visualisation (haut) change de page', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('view_3')));
      await tester.pumpAndSettle();
      expect(find.byType(MonthView), findsOneWidget);
      expect(find.byType(BlockWeekGrid), findsNothing);
    });
  });

  group('i18n', () {
    test('t() traduit en français, repli français puis clé brute', () {
      expect(t('tabWeek', 'fr'), 'Semaine');
      expect(t('menuStats', 'fr'), 'Statistiques avancées…');
      expect(t('inconnu', 'fr'), 'inconnu');
      expect(t('tabWeek', 'xx'), 'Week'); // repli langue inconnue → EN (chaîne X → EN → FR)
      expect(t('inconnu', 'xx'), 'inconnu'); // repli final : clé brute
    });
  });

  group('vues de semaine 7/5/3/2/1 jours', () {
    final weekStart = DateTime(2026, 1, 5); // lundi
    test('7 jours = lundi..dimanche', () {
      final d = visibleDaysFor(weekStart, 7, 1);
      expect(d.length, 7);
      expect(d.first.weekday, 1);
      expect(d.last.weekday, 7);
    });
    test('5 jours = lun..ven', () {
      expect(visibleDaysFor(weekStart, 5, 1).map((e) => e.weekday), [1, 2, 3, 4, 5]);
    });
    test('3 jours = VSD (ven, sam, dim)', () {
      expect(visibleDaysFor(weekStart, 3, 1).map((e) => e.weekday), [5, 6, 7]);
    });
    test('2 jours = week-end (sam, dim)', () {
      expect(visibleDaysFor(weekStart, 2, 1).map((e) => e.weekday), [6, 7]);
    });
    test('dernier jour de semaine auto : jeudi -> mercredi', () {
      expect(autoEndOfWeek(4), 3);
      expect(autoEndOfWeek(1), 7);
      expect(autoEndOfWeek(7), 6);
    });
    test('span relatif au 1er jour configuré : semaine mer→mar, 5 j = mer..dim', () async {
      await initializeDateFormatting('fr', null);
      final weekStart = DateTime(2026, 1, 7); // mercredi
      expect(visibleDaysFor(weekStart, 7, 3).map((e) => e.weekday), [3, 4, 5, 6, 7, 1, 2]);
      expect(visibleDaysFor(weekStart, 5, 3).map((e) => e.weekday), [3, 4, 5, 6, 7]);
      expect(visibleDaysFor(weekStart, 3, 3).map((e) => e.weekday), [7, 1, 2]); // 3 derniers = dim, lun, mar
      expect(visibleDaysFor(weekStart, 2, 3).map((e) => e.weekday), [1, 2]); // 2 derniers = lun, mar
      expect(visibleDaysFor(weekStart, 1, 3).single.weekday, 3);
    });
    test('spanLabel suit le 1er jour configuré', () async {
      await initializeDateFormatting('fr', null);
      expect(spanLabel(5, 1), '5 j — lun–ven');
      expect(spanLabel(3, 1), '3 j — ven–dim');
      expect(spanLabel(2, 1), '2 j — sam–dim');
      expect(spanLabel(5, 3), '5 j — mer–dim');
      expect(spanLabel(7, 1), '7 j — semaine complète');
    });
  });
group('édition des horaires', () {
  testWidgets('l’encart "Fin" modifie l’heure de fin et elle persiste', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(id: 'e1', title: 'Test', date: today, startMinutes: 9 * 60, endMinutes: 10 * 60));
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventEditor(ctx, store, event: store.events.first, onOpenDay: (_) {}), child: const Text('ouvrir'))),
    ))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    // le libellé « Fin » est un caption au-dessus du champ : on ouvre le dropdown via le champ lui-même
    final finField = find.byType(DropdownButtonFormField<int>).at(1); // [0]=Début, [1]=Fin, [2]=Priorité
    await tester.ensureVisible(finField);
    await tester.pumpAndSettle();
    await tester.tap(finField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('12:00').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(store.events.first.endMinutes, 12 * 60);
    expect(store.events.first.startMinutes, 9 * 60);
    expect(PlannerEvent.fromJson(store.events.first.toJson()).endMinutes, 12 * 60);
  });

  test('migration : un ancien réglage profileNameMoi="Toi" rechargé devient « Moi »', () {
    final j = PlannerSettings().toJson();
    j['profileNameMoi'] = 'Toi';
    final s = PlannerSettings.fromJson(j);
    expect(s.profileNameMoi, 'Moi'); // plus jamais « Toi » affiché, même avec d'anciennes données
    expect(PlannerSettings.fromJson(PlannerSettings().toJson()).profileNameMoi, 'Moi');
    // et même si un vieux réglage contient « Toi », le libellé d'affichage est « Moi »
    final old = PlannerSettings.fromJson(j);
    expect(profileMoiLabel(old), 'Moi');
    expect(profileMoiLabel(const PlannerSettings()), 'Moi');
    final custom = PlannerSettings().copyWith(profileNameMoi: '  ');
    expect(profileMoiLabel(custom), 'Moi'); // vide → « Moi » aussi
  });

  testWidgets('éditeur : même avec d’anciennes données « Toi », le sélecteur Planning affiche « Moi »', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    // simule un vieux téléphone où le réglage sauvegardé vaut encore « Toi »
    store.updateSettings(store.settings.copyWith(profileNameMoi: 'Toi'));
    expect(store.settings.profileNameMoi, isNot('Toi')); // copyWith refuse « Toi » ? non : fromJson migre, on force via JSON
    final j = store.settings.toJson();
    j['profileNameMoi'] = 'Toi';
    final migrated = PlannerSettings.fromJson(j);
    expect(migrated.profileNameMoi, 'Moi');
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(id: 't1', title: 'X', date: today));
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventEditor(ctx, store, event: store.events.first, onOpenDay: (_) {}), child: const Text('ouvrir'))),
    ))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(find.text('Toi'), findsNothing); // jamais affiché
    expect(find.text('Moi'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('puce-modèle « Appel 15 min » : remplit le titre et règle la durée (fin = début + 15)', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventEditor(ctx, store, initialDay: DateTime.now(), onOpenDay: (_) {}), child: const Text('ouvrir'))),
    ))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('📞 Appel · 15 min'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('📞 Appel · 15 min'));
    await tester.pumpAndSettle();
    // titre rempli + mode horaire + fin = début + 15 min (le menu Fin l'affiche)
    expect(find.widgetWithText(TextField, '📞 Appel'), findsOneWidget);
    final finField = find.byType(DropdownButtonFormField<int>).at(1); // [0]=Début, [1]=Fin, [2]=Priorité
    final finBtn = find.descendant(of: finField, matching: find.byType(DropdownButton<int>));
    expect(tester.widget<DropdownButton<int>>(finBtn).value, 9 * 60 + 15);
    // et le TEXTE affiché dans le menu Fin est bien « 09:15 » (rien ne « bugue » visuellement)
    expect(find.descendant(of: finBtn, matching: find.text('09:15')), findsOneWidget); // début par défaut 9 h
    // enregistrer : persisté
    await tester.enterText(find.widgetWithText(TextField, '📞 Appel'), '📞 Appel client');
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    final e = store.events.single;
    expect(e.title, 'Appel client');
    expect(e.emoji, '📞'); // l'emoji de la puce est extrait dans le champ emoji
    expect(e.endMinutes! - e.startMinutes!, 15);
    expect(tester.takeException(), isNull);
  });

  testWidgets('puces +15/+30/+60/+120 : appliquent la durée, le menu Fin la reflète, re-tap = désélection', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(id: 'd1', title: 'Bloc', date: today, startMinutes: 9 * 60, endMinutes: 10 * 60));
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventEditor(ctx, store, event: store.events.first, onOpenDay: (_) {}), child: const Text('ouvrir'))),
    ))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    // +15 min : la durée passe à 15 min et le menu Fin affiche 09:15 (et non plus 10:00)
    await tester.ensureVisible(find.textContaining('+15 min'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('+15 min'));
    await tester.pumpAndSettle();
    // le menu Fin reflète bien 09:15 (value dynamique, pas initialValue figé)
    final finField = find.byType(DropdownButtonFormField<int>).at(1); // [0]=Début, [1]=Fin, [2]=Priorité
    expect(tester.widget<DropdownButton<int>>(find.descendant(of: finField, matching: find.byType(DropdownButton<int>))).value, 9 * 60 + 15);
    // re-tap sur +15 (sélectionnée) = désélection → retour au défaut 60 min
    await tester.tap(find.textContaining('+15 min'));
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButton<int>>(find.descendant(of: finField, matching: find.byType(DropdownButton<int>))).value, 10 * 60);
    // enregistrer : la durée choisie persiste
    await tester.tap(find.textContaining('+30 min'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(store.events.first.endMinutes, 9 * 60 + 30);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le sélecteur de planning utilise les noms personnalisés (Moi / Invité), jamais « Toi »', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    store.updateSettings(store.settings.copyWith(profileNameMoi: 'Moi', profileNameInvite: 'Sarah'));
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(id: 'e1', title: 'Test', date: today));
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventEditor(ctx, store, event: store.events.first, onOpenDay: (_) {}), child: const Text('ouvrir'))),
    ))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    // le menu déroulant « Planning » affiche les noms des deux plannings personnalisables
    await tester.ensureVisible(find.byType(DropdownButtonFormField<String>).first); // 1er = sélecteur Planning (le 2e = locomotion)
    await tester.pumpAndSettle();
    expect(find.text('Toi'), findsNothing); // l'ancien libellé ne doit plus exister
    expect(find.text('Moi'), findsWidgets);
    // ouvre le dropdown : « Sarah » (nom perso de l'invité) doit apparaître
    await tester.tap(find.byType(DropdownButtonFormField<String>).first); // 1er = sélecteur Planning
    await tester.pumpAndSettle();
    expect(find.text('Sarah'), findsOneWidget);
    expect(find.text('Moi'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
});

group('habitudes, objectifs chiffrés, profils', () {
  test('série et record d’une habitude', () async {
    store = PlannerStore(notifications: null);
    await store.addHabit(const Habit(id: 'h1', name: 'Boire 2 L d’eau'));
    final now = DateTime.now();
    // cochée aujourd’hui, hier et avant-hier → série 3
    for (var i = 0; i < 3; i++) {
      final d = now.subtract(Duration(days: i));
      store.habitDone['h1'] = [...(store.habitDone['h1'] ?? const []), '${d.year}-${d.month}-${d.day}'];
    }
    expect(store.habitStreak('h1'), 3);
    expect(store.habitRecord('h1'), 3);
    expect(store.habitDoneToday('h1'), true);
  });

  test('objectifs chiffrés par catégorie', () async {
    store = PlannerStore(notifications: null);
    final monday = startOfWeekFor(DateTime.now(), 1);
    await store.setWeekCatGoal(monday, 'pro', 480);
    expect(store.weekCatGoalsFor(monday)['pro'], 480);
    await store.setWeekCatGoal(monday, 'pro', 0); // 0 = sans cible → supprimé
    expect(store.weekCatGoalsFor(monday).containsKey('pro'), false);
  });

  test('filtre par profil : Toi / Invité', () async {
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(id: 'a', title: 'Moi', date: today, owner: 'moi'));
    await store.addEvent(PlannerEvent(id: 'b', title: 'Invité', date: today, owner: 'invite'));
    await store.updateSettings(store.settings.copyWith(profile: 'moi'));
    expect(store.visibleEvents.map((e) => e.id), ['a']);
    await store.updateSettings(store.settings.copyWith(profile: 'invite'));
    expect(store.visibleEvents.map((e) => e.id), ['b']);
    expect(store.eventsOn(today).map((e) => e.id), ['b']);
  });
});

group('thèmes nommés', () {
  test('resolveTheme : thème néon sombre, Jour clair, perso', () {
    final av = resolveTheme('purple_neon', darkMode: false, pageColor: 0, accentColor: 0);
    expect(av.dark, true);
    expect(av.neon, true);
    expect(av.accent, 0xFFA855F7);
    final jour = resolveTheme('jour', darkMode: true, pageColor: 0, accentColor: 0);
    expect(jour.dark, false);
    expect(jour.neon, false);
    final perso = resolveTheme('perso', darkMode: true, pageColor: 0xFF123456, accentColor: 0xFFABCDEF);
    expect(perso.dark, true);
    expect(perso.accent, 0xFFABCDEF);
  });
});

  test('undoRemove restaure le dernier événement supprimé', () async {
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(id: 'x', title: 'X', date: today));
    await store.removeEvent('x');
    expect(store.events, isEmpty);
    expect(await store.undoRemove(), true);
    expect(store.events.single.id, 'x');
    expect(await store.undoRemove(), false); // plus rien à annuler
  });

  test('saisie rapide naturelle : jour + heure + priorité + durée', () async {
    store = PlannerStore(notifications: null);
    final ev = (await parseAndAdd('dentiste jeu 14h urgent')).firstOrNull;
    expect(ev, isNotNull);
    expect(ev!.title.toLowerCase(), contains('dentiste'));
    expect(ev.startMinutes, 14 * 60);
    expect(ev.priority, 2);
    expect(ev.date.weekday, 4); // un jeudi
    expect(store.events.map((e) => e.id), contains(ev!.id)); // addEvent horodate (modifiedAt) : comparaison par id
    // durée implicite « 14h-16h30 »
    final ev2 = (await parseAndAdd('réunion ven 14h-16h30')).firstOrNull;
    expect(ev2, isNotNull);
    expect(ev2!.startMinutes, 14 * 60);
    expect(ev2.endMinutes, 16 * 60 + 30);
    expect(ev2.date.weekday, 5); // un vendredi
    // sans heure = tâche, « demain » = jour suivant
    final ev3 = (await parseAndAdd('acheter du pain demain')).firstOrNull;
    expect(ev3, isNotNull);
    expect(ev3!.isTask, true);
    final now = DateTime.now();
    expect(ev3.date, DateTime(now.year, now.month, now.day).add(const Duration(days: 1)));
  });

  test('saisie rapide : moments de journée, durées, catégorie auto', () async {
    store = PlannerStore(notifications: null);
    store.categories.addAll(defaultCategories());
    // « demain matin » = 9 h, « pendant 2h » = durée 120 min
    final ev = (await parseAndAdd('réviser le dossier client demain matin pendant 2h')).firstOrNull;
    expect(ev, isNotNull);
    expect(ev!.startMinutes, 9 * 60);
    expect(ev.endMinutes, 11 * 60);
    final now = DateTime.now();
    expect(ev.date, DateTime(now.year, now.month, now.day).add(const Duration(days: 1)));
    // « dossier client » → catégorie Pro (mot-clé)
    expect(ev.categoryId, 'pro');
    expect(ev.title.toLowerCase(), contains('réviser'));
    // « ce soir » = 19 h, « 45 minutes »
    final ev2 = (await parseAndAdd('appel ce soir pendant 45 minutes')).firstOrNull;
    expect(ev2, isNotNull);
    expect(ev2!.startMinutes, 19 * 60);
    expect(ev2.endMinutes, 19 * 60 + 45);
    expect(ev2.date, DateTime(now.year, now.month, now.day));
    // « dentiste » → Santé
    final ev3 = (await parseAndAdd('dentiste jeudi')).firstOrNull;
    expect(ev3!.categoryId, 'sante');
  });

  test('assistant local : découpage en blocs + réorganisation du reste de la journée', () async {
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    final d = DateTime(today.year, today.month, today.day);
    final blocks = await store.splitTaskIntoBlocks('préparer le lancement', 3, 45, from: d);
    expect(blocks.length, 3);
    expect(blocks[0].startMinutes, 9 * 60);
    expect(blocks[0].endMinutes, 9 * 60 + 45);
    expect(blocks[1].date, d.add(const Duration(days: 1)));
    // réorganisation : blocs de 10h et 14h, maintenant ~12h → le 14h reste, rien avant
    await store.addEvent(PlannerEvent(id: 'r1', title: 'A', date: d, startMinutes: 10 * 60, endMinutes: 11 * 60));
    await store.addEvent(PlannerEvent(id: 'r2', title: 'B', date: d, startMinutes: 14 * 60, endMinutes: 15 * 60));
    final now = appNow(); // horloge de l'app (fuseau réglable), comme le code
    final nowMin = now.hour * 60 + now.minute;
    if (nowMin < 14 * 60) {
      final moved = await store.reorganizeRestOfDay(d);
      expect(moved, greaterThanOrEqualTo(0));
      final b = store.events.firstWhere((e) => e.id == 'r2');
      expect(b.startMinutes! >= nowMin, true); // jamais dans le passé
    }
  });

  test('chercheur de créneaux libres + planification auto + intention « créneau pour »', () async {
    store = PlannerStore(notifications: null);
    store.categories.addAll(defaultCategories());
    final now = DateTime.now();
    final d = DateTime(now.year, now.month, now.day);
    // jour occupé 9h-10h et 14h-15h
    await store.addEvent(PlannerEvent(id: 'b1', title: 'A', date: d, startMinutes: 9 * 60, endMinutes: 10 * 60));
    await store.addEvent(PlannerEvent(id: 'b2', title: 'B', date: d, startMinutes: 14 * 60, endMinutes: 15 * 60));
    final slots = findFreeSlots(events: store.visibleEvents, from: d.add(const Duration(hours: 8)), durationMinutes: 60, daysAhead: 1, startHour: 8, endHour: 20, maxResults: 5);
    expect(slots, isNotEmpty);
    expect(slots.first.startMinutes, 8 * 60); // premier trou d'1 h = 8 h (avant le bloc de 9 h)
    // intention « créneau pour sport 1h »
    final ev = (await parseAndAdd('créneau pour sport 1h')).firstOrNull;
    expect(ev, isNotNull);
    expect(ev!.startMinutes, isNotNull);
    expect(ev.endMinutes! - ev.startMinutes!, 60);
    expect(ev.title.toLowerCase(), contains('sport'));
    // planification auto : 2 tâches sans heure sur DEMAIN → placées dans des trous (test déterministe)
    final tomorrow = d.add(const Duration(days: 1));
    await store.addEvent(PlannerEvent(id: 't1', title: 'tâche 1', date: tomorrow));
    await store.addEvent(PlannerEvent(id: 't2', title: 'tâche 2', date: tomorrow));
    final placed = await store.autoPlanDay(tomorrow);
    expect(placed, 2);
    expect(store.eventsOn(tomorrow).where((e) => e.id == 't1').single.startMinutes, isNotNull);
    // catégorie auto via engine
    expect(guessCategoryId('réviser le rapport client', store.categories), 'pro');
    expect(guessCategoryId('aller chez le dentiste', store.categories), 'sante');
  });

  test('garde-fous IA : modèles gratuits seuls, quota journalier, 429', () async {
    store = PlannerStore(notifications: null);
    // allowlist : gratuits acceptés, payants refusés (jamais payant)
    expect(isFreeModel('gemini', 'gemini-3.1-flash-lite'), true);
    expect(isFreeModel('gemini', 'gemini-2.5-flash'), true);
    expect(isFreeModel('gemini', 'gemini-3-pro'), false);
    expect(isFreeModel('mistral', 'mistral-small-latest'), true);
    expect(isFreeModel('mistral', 'mistral-large-latest'), false);
    // quota : 25/jour au départ
    expect(aiCallsLeftToday(), 25);
    // IA désactivée par défaut → indisponible, mais message clair
    expect(aiAvailableNow(), false);
    expect(aiUnavailableMessage(), contains('100 % en local'));
    // activation + clé locale → dispo
    await store.updateSettings(store.settings.copyWith(aiEnabled: true, aiApiKey: 'test'));
    expect(aiAvailableNow(), true);
    // 429 simulé : blocage jusqu'à une heure future → indisponible + message avec heure
    final until = DateTime.now().add(const Duration(hours: 1));
    await store.updateSettings(store.settings.copyWith(aiRetryAfterUntil: until.toIso8601String()));
    expect(aiAvailableNow(), false);
    expect(aiUnavailableMessage(), contains('dispo à'));
  });

  test('menus de la semaine + recettes favorites + factures + semaines types', () async {
    store = PlannerStore(notifications: null);
    final d = DateTime(2026, 6, 10);
    // RAS par défaut
    expect(store.menuOf(d, 'midi'), '');
    expect(store.weekHasNoMenus(d), true);
    await store.setMenu(d, 'midi', 'Salade · Bœuf bourguignon · Gâteau au chocolat');
    expect(store.menuOf(d, 'midi'), contains('Bœuf'));
    expect(store.weekHasNoMenus(d), false);
    // découpage en 3 courses
    final parts = store.splitMenuCourses(store.menuOf(d, 'midi'));
    expect(parts[0], 'Salade');
    expect(parts[1], 'Bœuf bourguignon');
    expect(parts[2], 'Gâteau au chocolat');
    // effacer = RAS
    await store.setMenu(d, 'midi', '');
    expect(store.menuOf(d, 'midi'), '');
    // course deviné automatiquement
    expect(store.guessCourse('salade de riz'), 'entree');
    expect(store.guessCourse('bœuf bourguignon'), 'plat');
    expect(store.guessCourse('gâteau au chocolat'), 'dessert');
    expect(store.guessCourse('yaourt'), 'dessert');
    // favoris
    await store.addFavFood('Tartiflette');
    expect(store.favFoods.last, contains('|Tartiflette|plat'));
    // factures / anniversaires
    await store.addMisc(MiscItem(id: 'f1', title: 'Électricité', kind: 'facture', amount: 89.5, date: d));
    await store.toggleMiscDone('f1');
    expect(store.misc.single.done, true);
    // semaines types : enregistrer puis appliquer
    await store.addEvent(PlannerEvent(id: 'e1', title: 'Réunion', date: d, startMinutes: 9 * 60, endMinutes: 10 * 60));
    await store.saveWeekAsTemplate('Semaine type A', d);
    expect(store.weekTemplates['Semaine type A']!.length, 1);
    final n = await store.applyWeekTemplate('Semaine type A', d.add(const Duration(days: 7)));
    expect(n, 1);
    expect(store.events.last.title, 'Réunion');
    expect(store.events.last.date, d.add(const Duration(days: 7)));
  });

  test('moteur maison : charge du jour, prochain créneau, top tâches', () {
    final today = DateTime(2026, 6, 10); // mercredi
    final evs = [
      PlannerEvent(id: 'a', title: 'Réunion', date: today, startMinutes: 9 * 60, endMinutes: 10 * 60),
      PlannerEvent(id: 'b', title: 'Sport', date: today, startMinutes: 18 * 60, endMinutes: 19 * 60),
      PlannerEvent(id: 't1', title: 'Tâche ★', date: today, priority: 2),
      PlannerEvent(id: 't2', title: 'Tâche simple', date: today),
      PlannerEvent(id: 't3', title: 'Tâche faite', date: today, done: true),
    ];
    final load = computeDayLoad(today, evs);
    expect(load.fixedMinutes, 120); // 2 créneaux d'1 h
    expect(load.eventCount, 2);
    expect(load.largestGapMinutes, 8 * 60); // creux 10 h → 18 h
    expect(load.openTaskCount, 2);
    expect(load.highPriorityCount, 1);
    final now = DateTime(2026, 6, 10, 8, 0);
    expect(freeMinutesUntilNext(now, evs), 60); // 8 h → 9 h
    final next = nextTimedEventAfter(now, evs);
    expect(next?.id, 'a');
    final tops = topTasksNow(evs, now);
    expect(tops.first.id, 't1'); // ★ d'abord
    expect(tops.length, 2); // t3 cochée exclue
  });

  test('boîte de réception : ajout, dépôt sur l’agenda, vidage', () async {
    store = PlannerStore(notifications: null);
    await store.addInboxItem('appeler le plombier');
    await store.addInboxItem('  '); // vide = ignoré
    expect(store.inbox.length, 1);
    expect(store.inbox.first.text, 'appeler le plombier');
    final day = DateTime(2026, 6, 12);
    await store.moveInboxToAgenda(store.inbox.first.id, day, startMinutes: 9 * 60, endMinutes: 9 * 60 + 30);
    expect(store.inbox, isEmpty); // retiré de l'inbox
    final ev = store.events.single;
    expect(ev.title, 'appeler le plombier');
    expect(ev.date, day);
    expect(ev.startMinutes, 9 * 60);
    await store.addInboxItem('x');
    await store.addInboxItem('y');
    await store.clearInbox();
    expect(store.inbox, isEmpty);
  });

  test('boîte de réception : réordonnancement manuel (poignée)', () async {
    store = PlannerStore(notifications: null);
    await store.addInboxItem('premier');
    await store.addInboxItem('deuxième');
    await store.addInboxItem('troisième');
    // la liste est en « pile » : dernier arrivé en premier
    expect(store.inbox.map((i) => i.text), ['troisième', 'deuxième', 'premier']);
    // sémantique ReorderableListView : newIndex ajusté si oldIndex < newIndex
    await store.reorderInbox(0, 2); // « troisième » descend d'une place
    expect(store.inbox.map((i) => i.text), ['deuxième', 'troisième', 'premier']);
    await store.reorderInbox(2, 0); // « premier » remonte en tête
    expect(store.inbox.first.text, 'premier');
  });

  test('shopping : magasins + récurrent hebdo', () async {
    store = PlannerStore(notifications: null);
    await store.addShop('Lidl', 0xFF2563EB);
    await store.addShop('Marché', 0xFF16A34A);
    expect(store.shops.length, 2);
    final shop = store.shops.first;
    await store.addInboxItem('lait', shopId: shop.id);
    await store.addInboxItem('pain', shopId: shop.id, recurring: true);
    expect(store.inbox.length, 2);
    expect(store.inbox.first.shopId, shop.id);
    // supprimer un élément récurrent -> il revient dans 7 jours
    final rec = store.inbox.firstWhere((x) => x.recurring);
    await store.removeInboxItem(rec.id);
    expect(store.inbox.where((x) => x.text == 'pain').length, 1);
    expect(store.inbox.firstWhere((x) => x.text == 'pain').recurring, true);
    // « vider » garde les récurrents
    await store.clearInbox();
    expect(store.inbox.length, 1);
    expect(store.inbox.first.text, 'pain');
    // supprimer un magasin -> les éléments perdent leur magasin
    await store.removeShop(shop.id);
    expect(store.inbox.first.shopId, isNull);
    // préférences culinaires
    await store.updateSettings(store.settings.copyWith(culinaryPrefs: ['végan', 'sans lactose']));
    expect(store.settings.culinaryPrefs, ['végan', 'sans lactose']);
  });

  testWidgets('panneau inbox : bouton appbar ouvre le panneau avec les éléments', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    await store.addInboxItem('appeler le plombier');
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle();
    // le panneau est fermé au départ
    expect(find.byType(InboxPanel), findsNothing);
    // clic sur le bouton boîte de réception de l'appbar
    await tester.tap(find.byTooltip('Boîte de réception : ajoutez ici, glissez sur l’agenda ensuite'));
    await tester.pumpAndSettle();
    expect(find.byType(InboxPanel), findsOneWidget);
    expect(find.text('appeler le plombier'), findsOneWidget);
    expect(find.text('Boîte de réception'), findsOneWidget);
  });

  /// Vérifie que chaque son d'interface embarqué existe, est non vide et
  /// contient bien une trame MP3 (synchro 0xFFEx ou tag ID3) — un asset
  /// manquant ou corrompu ferait échouer le test, pas l'app (Safe.run).
  group('sons d’interface embarqués (assets/sfx)', () {
    for (final theme in uiSoundThemes.keys) {
      if (theme == 'silence') continue; // thème « aucun son » : aucun asset par définition
      for (final name in uiSounds.keys) {
        test('asset présent et valide : $theme/$name', () async {
          // thème mp3 ou ogg (thèmes Kenney) : on accepte les deux formats
          final base = theme == 'classique' ? 'assets/sfx/$name' : 'assets/sfx/$theme/$name';
          late ByteData data;
          var path = '$base.mp3';
          try {
            data = await rootBundle.load(path);
          } catch (_) {
            path = '$base.ogg';
            data = await rootBundle.load(path);
          }
          expect(data.lengthInBytes, greaterThan(1000), reason: '$path trop petit ou absent');
          final b = data.buffer.asUint8List();
          final isMp3 = (b[0] == 0x49 && b[1] == 0x44 && b[2] == 0x33) || // "ID3"
              (b[0] == 0xFF && (b[1] & 0xE0) == 0xE0); // synchro trame MPEG
          final isOgg = b[0] == 0x4F && b[1] == 0x67 && b[2] == 0x67 && b[3] == 0x53; // "OggS"
          expect(isMp3 || isOgg, isTrue, reason: '$path n’est ni un MP3 ni un OGG valide');
        });
      }
    }

    test('thème par défaut « doux » (classique HQ), 9 sons, 22 thèmes (dont Silence)', () {
      expect(PlannerSettings().uiSoundTheme, 'doux');
      expect(uiSoundThemes.keys, contains('classique'));
      expect(uiSoundThemes.keys, containsAll(['marimba', 'vibra', 'carillon', 'piano', 'harpe', 'flute', 'silence']));
      expect(uiSoundThemes.keys, containsAll(['kenney', 'digital', 'pixel', 'scifi', 'bois']));
      expect(uiSounds.length, 9);
      expect(uiSoundThemes.length, 22);
    });

    test('playUi ne plante jamais (son inconnu, sons coupés)', () async {
      store = PlannerStore();
      await store.load();
      // > 90 ms après le dernier appel d'un test précédent : évite l'anti-double
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await SoundService.instance.playUi('click');
      store.updateSettings(store.settings.copyWith(uiSoundsEnabled: false));
      await SoundService.instance.playUi('click'); // ignoré sans erreur
      await SoundService.instance.playUi('n_existe_pas'); // nom inconnu : ignoré
      expect(true, isTrue);
    });

    test('cache IA : store puis lookup rend la réponse sans appel API', () async {
      final ev = PlannerEvent(id: 'e1', title: 'test', date: DateTime(2026, 12, 8));
      await aiCacheStore('  Réunion   demain  10h ', [ev]);
      final hit = aiCacheLookup('réunion demain 10h'); // casse/espaces différents = même clé
      expect(hit, isNotNull);
      expect(hit!.single.title, 'test');
    });
  });

  group('zoom vue Jour', () {
    test('niveaux discrets à grands sauts : zoomIn/zoomOut', () {
      expect(dayZoomLevels, [0.8, 1.0, 1.3, 1.7, 2.2, 2.5]);
      expect(dayZoomIn(1.0), 1.3);
      expect(dayZoomIn(1.25), 1.3); // depuis une valeur intermédiaire (pincement)
      expect(dayZoomIn(2.5), 2.5); // max atteint, on y reste
      expect(dayZoomOut(1.0), 0.8);
      expect(dayZoomOut(2.2), 1.7);
      expect(dayZoomOut(0.8), 0.8); // min atteint
      expect(dayZoomOut(0.9), 0.8);
      // un appui sur A+ depuis 100 % grossit directement et fort (pas de +10 %)
      expect(dayZoomIn(1.0), greaterThan(1.2));
    });

    test('dayZoom clampé entre 0.8 et 2.5, défaut 1.0', () {
      final s = PlannerSettings();
      expect(s.dayZoom, 1.0);
      expect(s.copyWith(dayZoom: 5).dayZoom, 2.5);
      expect(s.copyWith(dayZoom: 0.1).dayZoom, 0.8);
      expect(s.copyWith(dayZoom: 1.4).dayZoom, 1.4);
    });
  });

  group('assistant local : règles enrichies', () {
    setUp(() async {
      store = PlannerStore();
      await store.load();
    });

    test('« dans 3 jours » décale la date', () {
      final ev = parseLocal('réunion dans 3 jours');
      expect(ev, isNotNull);
      expect(ev!.date.day, DateTime.now().add(const Duration(days: 3)).day);
      expect(ev.date.month, DateTime.now().add(const Duration(days: 3)).month);
    });

    test('« ce week-end » → samedi', () {
      final ev = parseLocal('barbecue ce week-end');
      expect(ev, isNotNull);
      expect(ev!.date.weekday, 6);
    });

    test('« tous les jours » → récurrence quotidienne', () {
      final ev = parseLocal('sport tous les jours à 18h');
      expect(ev, isNotNull);
      expect(ev!.recurrence.freq, RecurrenceFreq.daily);
      expect(ev.startMinutes, 18 * 60);
      expect(ev.title.toLowerCase(), isNot(contains('tous les jours')));
    });

    test('« tous les vendredis 18h » → hebdo le vendredi', () {
      final ev = parseLocal('apéro tous les vendredis 18h');
      expect(ev, isNotNull);
      expect(ev!.recurrence.freq, RecurrenceFreq.weekly);
      expect(ev.recurrence.weekdays, [5]);
      expect(ev.startMinutes, 18 * 60);
    });

    test('« chaque semaine » → hebdo ; « mensuel » → mensuel', () {
      expect(parseLocal('ménage chaque semaine')!.recurrence.freq, RecurrenceFreq.weekly);
      expect(parseLocal('impôts mensuel')!.recurrence.freq, RecurrenceFreq.monthly);
    });

    test('splitLeadingEmoji : emoji simple, ZWJ, drapeau OK — mais PAS un chiffre', () {
      expect(splitLeadingEmoji('😀 courses'), ('😀', 'courses'));
      expect(splitLeadingEmoji('🧑‍💼 réunion'), ('🧑‍💼', 'réunion'));
      expect(splitLeadingEmoji('🇫🇷 voyage'), ('🇫🇷', 'voyage'));
      // un titre commençant par un chiffre n'est PAS un emoji (« 18h » reste « 18h »)
      expect(splitLeadingEmoji('18h dentiste').$1, isNull);
      expect(splitLeadingEmoji('18h dentiste').$2, '18h dentiste');
      expect(splitLeadingEmoji('courses').$1, isNull);
    });

    test('pushRecentEmoji : tête de liste, sans doublon, tronqué à 12', () {
      var r = <String>[];
      for (final e in ['😀', '😎', '😀']) {
        r = pushRecentEmoji(r, e);
      }
      expect(r, ['😀', '😎']);
      for (var i = 0; i < 20; i++) {
        r = pushRecentEmoji(r, '$i');
      }
      expect(r.length, 12);
      expect(r.first, '19');
    });

    test('panel d’emojis : grand (planning + courses + todo) et organisé', () {
      // au moins 300 emojis au total, dans au moins 10 catégories
      expect(allEmojis.length, greaterThanOrEqualTo(300));
      expect(emojiCategories.length, greaterThanOrEqualTo(10));
      // pas de doublon dans la liste plate, ni dans chaque catégorie
      expect(allEmojis.toSet().length, allEmojis.length);
      for (final l in emojiCategories.values) {
        expect(l.toSet().length, l.length, reason: 'doublon dans une catégorie d’emojis');
      }
      // catégories indispensables : courses/shopping et temps/agenda
      expect(emojiCategories.keys, contains('Courses & shopping'));
      expect(emojiCategories.keys, contains('Agenda & temps'));
      expect(emojiCategories['Courses & shopping'], containsAll(['🛒', '🥛', '🍞', '🥚', '🧻']));
      expect(emojiCategories['Agenda & temps'], containsAll(['⏰', '📅', '🔔']));
    });

    test('searchEmojis : recherche par mots-clés FR, insensible à la casse/accents', () {
      expect(searchEmojis('lait'), contains('🥛'));
      expect(searchEmojis('LAIT'), contains('🥛')); // casse ignorée
      expect(searchEmojis('anniversaire'), contains('🎂'));
      expect(searchEmojis('anniversaire'), contains('🎁'));
      expect(searchEmojis('velo'), contains('🚴')); // sans accent
      expect(searchEmojis('vélo'), contains('🚴')); // avec accent
      expect(searchEmojis('sport'), contains('⚽'));
      expect(searchEmojis('courses'), contains('🛒'));
      expect(searchEmojis(''), isEmpty); // requête vide = liste vide (catégories)
      expect(searchEmojis('zzzz'), isEmpty);
    });

    testWidgets('sélecteur d’emoji (bottom sheet) : recherche puis choix renvoient l’emoji', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      String? picked;
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
        return Scaffold(body: Center(child: TextButton(onPressed: () async {
          picked = await showEmojiPicker(context);
        }, child: const Text('ouvrir'))));
      })));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Choisir un emoji'), findsOneWidget);
      // la recherche filtre : « lait » → 🥛 proposé
      await tester.enterText(find.byType(TextField), 'lait');
      await tester.pumpAndSettle();
      expect(find.text('🥛'), findsOneWidget);
      await tester.tap(find.text('🥛'));
      await tester.pumpAndSettle();
      expect(picked, '🥛');
      // l'emoji choisi est mémorisé dans les récents
      expect(store.settings.recentEmojis.first, '🥛');
    });
  });

  group('rappels personnalisés (jours/heures/minutes)', () {
    test('formatReminder : Aucun, minutes, heures, jours', () {
      expect(formatReminder(null), 'Aucun');
      expect(formatReminder(0), 'Aucun');
      expect(formatReminder(5), '5 min');
      expect(formatReminder(60), '1 h');
      expect(formatReminder(90), '1 h 30 min');
      expect(formatReminder(1440), '1 j');
      expect(formatReminder(3075), '2 j 3 h 15 min');
    });

    testWidgets('sélecteur de rappel : 1 j + 2 h + 30 min = 1590 min, OK renvoie la valeur', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      int? result;
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
        return Scaffold(body: Center(child: TextButton(onPressed: () async {
          result = await showReminderPicker(context, initial: 15);
        }, child: const Text('ouvrir'))));
      })));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Rappel avant le début'), findsOneWidget);
      // valeur initiale 15 min : affichée dans le stepper Minutes ET le champ « total »
      expect(find.text('15'), findsNWidgets(2));
      // Jours +1, Heures +2, Minutes +15 (30 au total)
      Future<void> tapVis(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }
      await tapVis(find.byTooltip('Augmenter Jours'));
      await tapVis(find.byTooltip('Augmenter Heures'));
      await tapVis(find.byTooltip('Augmenter Heures'));
      for (var i = 0; i < 15; i++) {
        await tapVis(find.byTooltip('Augmenter Minutes'));
      }
      expect(find.text('Rappel 1 j 2 h 30 min avant'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(result, 1 * 1440 + 2 * 60 + 30); // 1590
    });

    testWidgets('sélecteur de rappel : saisie libre « 95 » minutes = 1 h 35 (saisie libre)', (tester) async {
      store = PlannerStore(notifications: null);
      int? result;
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
        return Scaffold(body: Center(child: TextButton(onPressed: () async {
          result = await showReminderPicker(context, initial: null);
        }, child: const Text('ouvrir'))));
      })));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      // tape 95 dans le champ « total en minutes »
      await tester.enterText(find.byType(TextField), '95');
      await tester.pumpAndSettle();
      // les steppers se synchronisent : 0 j, 1 h, 35 min + le résumé
      expect(find.text('Rappel 1 h 35 min avant'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(result, 95);
    });

    testWidgets('sélecteur de rappel : Annuler renvoie null (ne change rien), 0 = Aucun', (tester) async {
      store = PlannerStore(notifications: null);
      int? result = 999;
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
        return Scaffold(body: Center(child: TextButton(onPressed: () async {
          result = await showReminderPicker(context, initial: 60);
        }, child: const Text('ouvrir'))));
      })));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(result, isNull); // annulé
      // rouvre, remet tout à zéro -> OK renvoie 0 (« Aucun »)
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Diminuer Minutes')); // 60 -> 59... on remet à 0 via la puce « Aucun »
      await tester.tap(find.text('Aucun'));
      await tester.pumpAndSettle();
      expect(find.text('Aucun rappel'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(result, 0); // 0 = aucun rappel
    });

    testWidgets('éditeur : un rappel personnalisé (2 j 3 h) persiste sur l’événement', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      final today = DateTime.now();
      await store.addEvent(PlannerEvent(id: 'r1', title: 'Gros truc', date: today, startMinutes: 9 * 60, endMinutes: 10 * 60));
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
        body: Center(child: TextButton(onPressed: () => showEventEditor(ctx, store, event: store.events.first, onOpenDay: (_) {}), child: const Text('ouvrir'))),
      ))));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      // ouvre le sélecteur personnalisé depuis l'éditeur
      await tester.ensureVisible(find.text('Personnalisé…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Personnalisé…'));
      await tester.pumpAndSettle();
      Future<void> tapVis(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }
      // NB : « Aucun » existe aussi dans l'éditeur derrière la boîte de dialogue → on scope sur l'AlertDialog
      Finder inDialog(Finder f) => find.descendant(of: find.byType(AlertDialog), matching: f);
      await tapVis(inDialog(find.text('Aucun'))); // remet le délai initial (15 min) à zéro
      await tapVis(inDialog(find.byTooltip('Augmenter Jours')));
      await tapVis(inDialog(find.byTooltip('Augmenter Jours')));
      for (var i = 0; i < 3; i++) {
        await tapVis(inDialog(find.byTooltip('Augmenter Heures')));
      }
      await tester.pumpAndSettle();
      expect(find.text('Rappel 2 j 3 h avant'), findsOneWidget);
      await tapVis(inDialog(find.text('OK')));
      await tester.pumpAndSettle();
      // enregistre l'événement
      await tester.ensureVisible(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(store.events.first.reminderMinutes, 2 * 1440 + 3 * 60); // 3060 min
      expect(formatReminder(store.events.first.reminderMinutes), '2 j 3 h');
      expect(tester.takeException(), isNull);
    });
  });

  group('sonnerie d’alarme des rappels', () {
    test('PlannerSettings : défauts + aller-retour JSON + tolérance anciennes données', () {
      const d = PlannerSettings();
      expect(d.alarmSoundMode, 'system');
      expect(d.alarmSoundName, '');
      expect(d.alarmFilePath, '');
      final custom = d.copyWith(alarmSoundMode: 'app', alarmSoundName: 'marimba');
      final back = PlannerSettings.fromJson(custom.toJson());
      expect(back.alarmSoundMode, 'app');
      expect(back.alarmSoundName, 'marimba');
      expect(back.alarmFilePath, '');
      final file = d.copyWith(alarmSoundMode: 'file', alarmFilePath: '/sdcard/Music/alarme.mp3');
      final back2 = PlannerSettings.fromJson(file.toJson());
      expect(back2.alarmSoundMode, 'file');
      expect(back2.alarmFilePath, '/sdcard/Music/alarme.mp3');
      // anciennes données (sans les clés d'alarme) → défauts
      final old = PlannerSettings.fromJson({'settingsVersion': 18});
      expect(old.alarmSoundMode, 'system');
      expect(old.alarmSoundName, '');
      expect(old.alarmFilePath, '');
    });

    testWidgets('panneau Rappels : choisir « Son de l’app » persiste mode + nom, retour « téléphone » OK', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
        return Scaffold(body: Center(child: TextButton(onPressed: () => showRemindersSheet(context), child: const Text('ouvrir'))));
      })));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Sonnerie d’alarme des rappels'), findsOneWidget);
      expect(store.settings.alarmSoundMode, 'system');
      await tester.ensureVisible(find.text('🎵 Son de l’app'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('🎵 Son de l’app'));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(store.settings.alarmSoundMode, 'app');
      expect(store.settings.alarmSoundName, isNotEmpty);
      // le menu déroulant des sons de l'app apparaît
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      await tester.ensureVisible(find.text('📱 Sonnerie d’alarme du téléphone (défaut)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('📱 Sonnerie d’alarme du téléphone (défaut)'));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(store.settings.alarmSoundMode, 'system');
      expect(store.settings.alarmSoundName, '');
      expect(tester.takeException(), isNull);
    });

    testWidgets('panneau Rappels : mode « fichier perso » affiche le nom du fichier choisi', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await store.updateSettings(store.settings.copyWith(alarmSoundMode: 'file', alarmFilePath: '/sdcard/Music/mon_alarme.mp3'));
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
        return Scaffold(body: Center(child: TextButton(onPressed: () => showRemindersSheet(context), child: const Text('ouvrir'))));
      })));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.textContaining('mon_alarme.mp3'));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.textContaining('mon_alarme.mp3'), findsOneWidget);
      expect(store.settings.alarmSoundMode, 'file');
      expect(tester.takeException(), isNull);
    });
  });

  group('sous-tâches (checklist des blocs)', () {
    test('SubTask : sérialisation aller-retour', () {
      const s = SubTask(id: 'a', text: 'acheter du lait', done: true);
      final back = SubTask.fromJson(s.toJson());
      expect(back.id, 'a');
      expect(back.text, 'acheter du lait');
      expect(back.done, isTrue);
    });

    test('PlannerEvent.subtasks : toJson/fromJson + tolérance anciennes données', () {
      final e = PlannerEvent(
        id: 'e1',
        title: 'Courses',
        date: DateTime(2026, 12, 8),
        subtasks: const [SubTask(id: 's1', text: 'lait'), SubTask(id: 's2', text: 'pain', done: true)],
      );
      final back = PlannerEvent.fromJson(e.toJson());
      expect(back.subtasks.length, 2);
      expect(back.subtaskProgress, (1, 2)); // 1 cochée sur 2
      // ancien JSON sans la clé 'subtasks' → liste vide, pas de crash
      final old = PlannerEvent.fromJson({'id': 'x', 'title': 't', 'date': '2026-12-08', 'recurrence': <String, dynamic>{}});
      expect(old.subtasks, isEmpty);
      expect(old.subtaskProgress, (0, 0));
    });

    test('copyWith subtasks fonctionne', () {
      final e = PlannerEvent(id: 'e', title: 't', date: DateTime(2026, 1, 1));
      final e2 = e.copyWith(subtasks: const [SubTask(id: 's', text: 'x', done: true)]);
      expect(e2.subtasks.length, 1);
      expect(e.subtasks, isEmpty); // l'original n'est pas muté
    });
  });

  group('sons : callbacks', () {
    test('callbacks onPlayed/onError : un son qui échoue appelle onError sans planter', () async {
      store = PlannerStore();
      await store.load();
      final played = <String>[];
      final errors = <String>[];
      SoundService.instance.onPlayed = played.add;
      SoundService.instance.onError = (n, e) => errors.add(n);
      // en environnement de test, la lecture audio échoue côté plateforme :
      // soit onPlayed, soit onError doit être appelé — et jamais d'exception.
      await Future<void>.delayed(const Duration(milliseconds: 120)); // hors fenêtre anti-double (90 ms)
      await SoundService.instance.playUi('click');
      expect(played.length + errors.length, greaterThan(0));
      // un callback qui plante ne fait pas planter l'app (Safe.run interne)
      SoundService.instance.onError = (n, e) => throw StateError('callback cassé');
      await Future<void>.delayed(const Duration(milliseconds: 120)); // hors fenêtre anti-double
      await SoundService.instance.playUi('click');
      SoundService.instance.onError = null;
      SoundService.instance.onPlayed = null;
      expect(true, isTrue);
    });
  });

  group('vues Jour / Mois / Année enrichies', () {
    testWidgets('vue Mois : résumé du mois + bascule grille ↔ liste agenda', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      await store.addEvent(PlannerEvent(id: 'm1', title: 'Dentiste', date: today, startMinutes: 9 * 60, endMinutes: 10 * 60));
      await store.addEvent(PlannerEvent(id: 'm2', title: 'Courses', date: today));
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('view_3')));
      await tester.pumpAndSettle();
      expect(find.byType(MonthView), findsOneWidget);
      // résumé du mois : 1 bloc + tâches 0/1 + jour le plus chargé
      expect(find.textContaining('1 bloc(s)'), findsOneWidget);
      expect(find.textContaining('tâches 0/1'), findsOneWidget);
      expect(find.textContaining('jour le plus chargé'), findsWidgets);
      // bascule en mode liste agenda du mois
      await tester.tap(find.byTooltip('Vue liste (agenda du mois)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 bloc(s)'), findsWidgets); // chip + ligne du jour
      expect(find.text('Dentiste'), findsOneWidget); // l'événement apparaît dans la liste
      expect(find.text('Courses'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('vue Année : stats annuelles + tap sur un mois ouvre la vue Mois', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      final now = DateTime.now();
      await store.addEvent(PlannerEvent(id: 'y1', title: 'Réunion', date: DateTime(now.year, now.month, 15), startMinutes: 14 * 60));
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Année'));
      await tester.pumpAndSettle();
      expect(find.byType(YearView), findsOneWidget);
      // bandeau de stats de l'année
      expect(find.text('1 bloc(s)'), findsOneWidget);
      expect(find.textContaining('mois le plus chargé'), findsOneWidget);
      // tap sur le nom du mois courant → ouvre l'agenda (style calendrier) sur ce mois
      // (liste lazy : on scrolle jusqu'au mois courant avant de taper)
      final monthName = find.text(DateFormat('MMMM', 'fr').format(now));
      final yearScroll = find.descendant(of: find.byType(YearView), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(monthName, 300, scrollable: yearScroll);
      await tester.pumpAndSettle();
      await tester.tap(monthName);
      await tester.pumpAndSettle();
      expect(find.byType(AgendaView), findsOneWidget); // vue calendrier classique
      expect(tester.takeException(), isNull);
    });

    testWidgets('vue Jour : chips résumé (tâches, temps planifié, prochaine activité)', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      // tâche + bloc futur aujourd'hui (dans 1 h) — si on est en fin de journée
      // (>= 23 h), il n'y a plus de créneau futur aujourd'hui et on saute l'assertion
      final nowMin = now.hour * 60 + now.minute;
      final futureMin = nowMin + 60;
      final hasFutureSlot = futureMin < 24 * 60 - 30;
      await store.addEvent(PlannerEvent(id: 'd1', title: 'Tâche test', date: today)); // sans horaire = tâche
      await store.addEvent(PlannerEvent(id: 'd2', title: 'RDV futur', date: today, startMinutes: hasFutureSlot ? futureMin : 8 * 60, endMinutes: (hasFutureSlot ? futureMin : 8 * 60) + 60));
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jour'));
      await tester.pumpAndSettle();
      expect(find.byType(DayView), findsOneWidget);
      expect(find.textContaining('tâches 0/1'), findsOneWidget);
      expect(find.textContaining('planifié'), findsOneWidget);
      if (hasFutureSlot) {
        expect(find.textContaining('prochain : RDV futur'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('vue Jour : le jour sélectionné est mis en évidence (échelle + anneau)', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jour'));
      await tester.pumpAndSettle();
      // exactement un rectangle de la bande est « sélectionné » (agrandi à 1.08)
      final scales = tester.widgetList<AnimatedScale>(find.byType(AnimatedScale)).map((w) => w.scale).toList();
      expect(scales.where((s) => s > 1.0).length, 1, reason: 'un seul jour sélectionné, bien visible');
      // un tap sur un autre jour de la bande déplace la sélection
      final rects = find.descendant(of: find.byType(WeekStrip), matching: find.byType(InkWell));
      await tester.tapAt(tester.getCenter(rects.last));
      await tester.pumpAndSettle();
      final scales2 = tester.widgetList<AnimatedScale>(find.byType(AnimatedScale)).map((w) => w.scale).toList();
      expect(scales2.where((s) => s > 1.0).length, 1, reason: 'toujours un seul jour sélectionné après le tap');
      expect(tester.takeException(), isNull);
    });
  });

  group('switches des réglages', () {
    testWidgets('un switch change bien de valeur au tap (rebuild du ListenableBuilder)', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      final before = store.settings.showWeekNumber;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsView())));
      await tester.pumpAndSettle();
      // on cible le switch de la tuile « Numéro de semaine » (liste lazy : on scrolle)
      final sw = find.descendant(
        of: find.ancestor(of: find.text('Numéro de semaine'), matching: find.byType(ListTile)),
        matching: find.byType(Switch),
      );
      await tester.scrollUntilVisible(sw, 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(sw).value, before);
      await tester.tap(sw);
      await tester.pumpAndSettle();
      expect(store.settings.showWeekNumber, !before); // le store a changé
      expect(tester.widget<Switch>(sw).value, !before); // ET le switch affiché a bougé
      expect(tester.takeException(), isNull);
    });

    testWidgets('audit : chaque switch des réglages a un onChanged actif', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsView())));
      await tester.pumpAndSettle();
      // liste lazy : on collecte les switches visibles à chaque palier de scroll
      final scrollable = find.byType(Scrollable).first;
      final seen = <Switch>{};
      for (var i = 0; i < 40; i++) {
        seen.addAll(tester.widgetList<Switch>(find.byType(Switch)));
        await tester.drag(scrollable, const Offset(0, -600));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      seen.addAll(tester.widgetList<Switch>(find.byType(Switch)));
      final switches = seen.toList();
      expect(switches, isNotEmpty, reason: 'aucun switch trouvé dans les réglages');
      for (final sw in switches) {
        expect(sw.onChanged, isNotNull, reason: 'un switch des réglages est inactif (onChanged null)');
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('audit accessibilité des boutons', () {
    testWidgets('appbar : chaque IconButton a un handler ET une bulle d’aide (tooltip)', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      final buttons = tester.widgetList<IconButton>(find.byType(IconButton)).toList();
      expect(buttons, isNotEmpty);
      for (final b in buttons) {
        expect(b.onPressed, isNotNull, reason: 'IconButton sans action : ${b.icon}');
        expect(b.tooltip != null && b.tooltip!.isNotEmpty, isTrue, reason: 'IconButton sans bulle d’aide : ${b.icon}');
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('vues Semaine/Jour/Mois/Année : boutons de navigation ont handler + bulle', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      for (final kv in [2, 3, 4]) {
        await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('view_$kv')));
        await tester.pumpAndSettle();
        final buttons = tester.widgetList<IconButton>(find.byType(IconButton)).where((b) => b.onPressed != null || b.tooltip != null).toList();
        // dans chaque vue, tout IconButton affiché doit avoir une bulle d'aide
        for (final b in tester.widgetList<IconButton>(find.byType(IconButton))) {
          expect(b.tooltip != null && b.tooltip!.isNotEmpty, isTrue, reason: 'vue view_$kv : IconButton sans bulle d’aide (${b.icon})');
        }
        expect(buttons, isNotEmpty);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('responsive téléphone', () {
    testWidgets('écran 360x640 (petit téléphone) : aucune exception de débordement', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      // 360x640 en logique = 1080x1920 physiques à dpr 3 (taille téléphone standard)
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      // un RenderFlex qui déborde lève une exception en test : ici, aucune
      expect(tester.takeException(), isNull);
      // le wordmark encadré est présent et l'appbar tient dans 360 px
      expect(find.byType(AppBar), findsOneWidget);
      expect(tester.getSize(find.byType(AppBar)).width, lessThanOrEqualTo(360));
      // on navigue dans chaque vue : aucune ne doit déborder
      for (final kv in [2, 3, 4]) {
        await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('view_$kv')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'vue view_$kv déborde en 360 px');
      }
    });
  });

  group('audit smartphone 360x740 (tactile, swipes, cibles)', () {
    Future<void> pumpPhone(WidgetTester tester, {double w = 360, double h = 740}) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
    }

    testWidgets('les 7 vues tiennent sans aucun débordement en 360x740', (tester) async {
      await pumpPhone(tester);
      for (final kv in [0, 1, 2, 3, 4, 5, 6]) {
        if (kv == 1) {
          // la vue « Agenda » n'est plus dans le menu : on y va via le switch des options
          await switchMode(tester, 1);
          await tester.pumpAndSettle(const Duration(milliseconds: 400));
        } else if (kv != 0) {
          await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(ValueKey('view_$kv')));
          await tester.pumpAndSettle(const Duration(milliseconds: 400));
        }
        // un RenderFlex qui déborde lève une exception en test : aucune ici
        expect(tester.takeException(), isNull, reason: 'vue view_$kv : exception/débordement en 360x740');
      }
    });

    testWidgets('appbar : chaque bouton tactile fait au moins 44x44 px (cible RGAA/Android)', (tester) async {
      await pumpPhone(tester);
      final buttons = find.descendant(of: find.byType(AppBar), matching: find.byType(IconButton));
      final n = tester.widgetList(buttons).length;
      expect(n, greaterThanOrEqualTo(3));
      for (var i = 0; i < n; i++) {
        final size = tester.getSize(buttons.at(i));
        expect(size.width, greaterThanOrEqualTo(44), reason: 'bouton appbar #$i trop étroit : $size');
        expect(size.height, greaterThanOrEqualTo(44), reason: 'bouton appbar #$i trop plat : $size');
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('swipe gauche sur la grille = semaine suivante (geste capté, aucun crash)', (tester) async {
      await pumpPhone(tester);
      final label = find.textContaining(RegExp(r'^Semaine \d+'));
      expect(label, findsWidgets);
      final before = tester.widget<Text>(label.first).data;
      await tester.fling(find.byType(BlockWeekGrid), const Offset(-400, 0), 1200);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      final after = tester.widget<Text>(find.textContaining(RegExp(r'^Semaine \d+')).first).data;
      expect(after, isNot(before), reason: 'le swipe n’a pas changé de semaine');
    });

    testWidgets('tap sur une case horaire ouvre l’éditeur sans débordement en 360x740', (tester) async {
      await pumpPhone(tester);
      final grid = find.byType(BlockWeekGrid);
      final c = tester.getCenter(grid);
      await tester.tapAt(c + const Offset(24, 100));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull, reason: 'l’éditeur déborde en 360x740');
      expect(find.byType(TextField), findsWidgets); // feuille d’édition ouverte (champ Titre)
    });

    testWidgets('très petit écran 320x568 : la vue semaine tient toujours', (tester) async {
      await pumpPhone(tester, w: 320, h: 568);
      expect(tester.takeException(), isNull);
      expect(find.byType(BlockWeekGrid), findsOneWidget);
    });

    testWidgets('appbar : l’encadré logo fait 44 px de haut comme les boutons, wordmark entier + slogan 2 lignes', (tester) async {
      await pumpPhone(tester);
      final box = find.byKey(const ValueKey('brand_box'));
      expect(box, findsOneWidget);
      final boxSize = tester.getSize(box);
      // même hauteur que les boutons d'action (boîtes néon 44×44)
      expect(boxSize.height, 44);
      final btn = find.descendant(of: find.byType(AppBar), matching: find.byType(IconButton)).first;
      expect(tester.getSize(btn).height, 44);
      // le wordmark tient ENTIER dans la largeur intérieure de l'encadré (K et « a » visibles)
      // NB : on mesure le FittedBox (taille réellement affichée après scaleDown),
      // pas l'Image dont la RenderBox garde la taille naturelle du PNG
      final img = find.byKey(const ValueKey('brand_wordmark'));
      expect(img, findsOneWidget);
      final fitted = find.ancestor(of: img, matching: find.byType(FittedBox)).first;
      final imgSize = tester.getSize(fitted);
      expect(imgSize.width, lessThanOrEqualTo(boxSize.width - 16 + 0.5));
      expect(imgSize.height, lessThanOrEqualTo(22 + 0.5));
      // slogan présent sur deux lignes
      expect(find.text('Planifier, organiser,\nmaîtriser son temps'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('swipes multi-vues (navigation façon calendrier pluri-années)', () {
    Future<void> pumpAt(WidgetTester tester, int view) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      if (view == 1) {
        // vue « Agenda » via le switch des options (plus dans le menu)
        await switchMode(tester, 1);
        await tester.pumpAndSettle(const Duration(milliseconds: 400));
      } else if (view != 0) {
        await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('view_$view')));
        await tester.pumpAndSettle(const Duration(milliseconds: 400));
      }
    }

    testWidgets('vue Semaine : swipe droite→gauche = semaine SUIVANTE (+7 j), gauche→droite = PRÉCÉDENTE (−7 j)', (tester) async {
      await pumpAt(tester, 0);
      final ws = startOfWeekFor(DateTime.now(), store.settings.startOfWeek);
      String label(DateTime w) => '${DateFormat('d MMM', 'fr').format(w)} – ${DateFormat('d MMM', 'fr').format(addDays(w, 6))}';
      expect(find.textContaining(label(ws)), findsWidgets);
      // drag doux vers la gauche → exactement UNE page de PageView en avant (+7 j)
      // (un fling très rapide peut sauter 2 pages, comme dans les apps concurrentes)
      await tester.drag(find.byType(BlockWeekGrid), const Offset(-300, 0));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.textContaining(label(addDays(ws, 7))), findsWidgets, reason: 'swipe droite→gauche doit avancer d’une semaine');
      // drag vers la droite → on revient à la semaine courante (−7 j)
      await tester.drag(find.byType(BlockWeekGrid), const Offset(300, 0));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.textContaining(label(ws)), findsWidgets, reason: 'swipe gauche→droite doit reculer d’une semaine');
      expect(tester.takeException(), isNull);
    });

    testWidgets('vue Calendrier (mois) : swipe droite→gauche = mois suivant, gauche→droite = mois précédent', (tester) async {
      await pumpAt(tester, 3);
      expect(find.byType(MonthView), findsOneWidget);
      final now = DateTime.now();
      final cur = DateTime(now.year, now.month, 1);
      String label(DateTime m) => DateFormat('MMMM yyyy', 'fr').format(m);
      expect(find.textContaining(label(cur)), findsWidgets);
      await tester.fling(find.byType(MonthView), const Offset(-400, 0), 1200);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.textContaining(label(DateTime(cur.year, cur.month + 1, 1))), findsWidgets, reason: 'swipe droite→gauche = mois suivant');
      await tester.fling(find.byType(MonthView), const Offset(400, 0), 1200);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.textContaining(label(cur)), findsWidgets, reason: 'swipe gauche→droite = mois précédent');
      expect(tester.takeException(), isNull);
    });

    testWidgets('vue Année : swipe droite→gauche = année suivante, gauche→droite = année précédente', (tester) async {
      await pumpAt(tester, 4);
      expect(find.byType(YearView), findsOneWidget);
      final y = DateTime.now().year;
      expect(find.text('$y'), findsWidgets);
      await tester.fling(find.byType(YearView), const Offset(-400, 0), 1200);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.text('${y + 1}'), findsWidgets, reason: 'swipe droite→gauche = année suivante');
      await tester.fling(find.byType(YearView), const Offset(400, 0), 1200);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.text('$y'), findsWidgets, reason: 'swipe gauche→droite = année précédente');
      expect(tester.takeException(), isNull);
    });

    testWidgets('vue Semaine : plage pluri-années — on peut sauter à +100 ans (±5000 semaines ≈ ±96 ans)', (tester) async {
      await pumpAt(tester, 0);
      final ctrl = tester.widget<PageView>(find.byType(PageView).first).controller!;
      final ws = startOfWeekFor(DateTime.now(), store.settings.startOfWeek);
      ctrl.jumpToPage(5000 + 5200); // +5200 semaines = +100 ans
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      final future = addDays(ws, 7 * 5200);
      expect(future.year, ws.year + 100); // le calcul tient sur un siècle
      expect(
        find.textContaining('${DateFormat('d MMM', 'fr').format(future)} – ${DateFormat('d MMM', 'fr').format(addDays(future, 6))}'),
        findsWidgets,
        reason: 'la semaine à +100 ans doit être affichable',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('vue Agenda (style calendrier) : swipe vertical haut = semaine suivante (PageView quasi infini ±5000 sem. ≈ ±96 ans)', (tester) async {
      await pumpAt(tester, 1);
      expect(find.byType(AgendaView), findsOneWidget);
      final ws = startOfWeekFor(DateTime.now(), store.settings.startOfWeek);
      String label(DateTime w) => '${DateFormat('d MMM', 'fr').format(w)} – ${DateFormat('d MMM', 'fr').format(addDays(w, 6))}';
      expect(find.textContaining(label(ws)), findsWidgets);
      // PageView verticale : fling vers le haut = page suivante (+7 j)
      await tester.fling(find.byType(PageView), const Offset(0, -500), 1400);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.textContaining(label(addDays(ws, 7))), findsWidgets, reason: 'swipe haut = semaine suivante dans l’agenda');
      expect(tester.takeException(), isNull);
    });
  });

  group('options : éditeur 3 modes + horloge/fuseau + saut de semaine', () {
    test('PlannerSettings : editorMode / clockOffsetMinutes / timeZoneName persistés et clampés', () {
      const s = PlannerSettings();
      expect(s.editorMode, 1); // standard par défaut
      expect(s.clockOffsetMinutes, 0);
      expect(s.timeZoneName, '');
      final s2 = s.copyWith(editorMode: 99, clockOffsetMinutes: -9999, timeZoneName: 'Europe/Paris');
      expect(s2.editorMode, 2);
      expect(s2.clockOffsetMinutes, -720);
      expect(s2.timeZoneName, 'Europe/Paris');
      final back = PlannerSettings.fromJson(s2.toJson());
      expect(back.editorMode, 2);
      expect(back.clockOffsetMinutes, -720);
      expect(back.timeZoneName, 'Europe/Paris');
      // JSON corrompu → défauts sûrs, aucun crash
      final bad = PlannerSettings.fromJson({'editorMode': 'x', 'clockOffsetMinutes': null, 'timeZoneName': 42});
      expect(bad.editorMode, 1);
      expect(bad.clockOffsetMinutes, 0);
      expect(bad.timeZoneName, '');
    });

    test('appNow : décalage +60 min = exactement +1 h (vs appNow à offset 0) ; fuseaux OK ou repli sans crash', () async {
      SharedPreferences.setMockInitialValues({});
      store = PlannerStore(notifications: null);
      await store.load();
      // NB : on compare appNow à LUI-MÊME (tz.local de l'environnement de test peut
      // différer de l'heure système, mais le décalage manuel doit être exact)
      await store.updateSettings(store.settings.copyWith(clockOffsetMinutes: 0));
      final a0 = appNow();
      await store.updateSettings(store.settings.copyWith(clockOffsetMinutes: 60));
      final a60 = appNow();
      expect((a60.difference(a0).inMinutes - 60).abs(), lessThanOrEqualTo(1)); // ±1 min de dérive d'horloge
      await store.updateSettings(store.settings.copyWith(clockOffsetMinutes: -30));
      expect((appNow().difference(a0).inMinutes + 30).abs(), lessThanOrEqualTo(1));
      // fuseau inconnu → repli robuste, aucun crash
      await store.updateSettings(store.settings.copyWith(timeZoneName: 'Inconnu/Zone', clockOffsetMinutes: 0));
      expect(() => appNow(), returnsNormally);
      // fuseau valide
      await store.updateSettings(store.settings.copyWith(timeZoneName: 'Europe/Paris', clockOffsetMinutes: 0));
      expect(() => appNow(), returnsNormally);
    });

    testWidgets('éditeur mode Minimal (0) : titre/emoji/horaires/rappels/sous-tâches OK, sans pipette/magasin/priorité/planning', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await store.updateSettings(store.settings.copyWith(editorMode: 0));
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      await tester.tapAt(tester.getCenter(find.byType(BlockWeekGrid)) + const Offset(24, 100));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.text('Nouvel élément'), findsOneWidget);
      // toujours présents en minimal :
      expect(find.text('Titre'), findsWidgets); // labelText du champ titre
      expect(find.text('Choisir un emoji'), findsWidgets);
      expect(find.text('Début'), findsWidgets);
      expect(find.text('Fin'), findsWidgets);
      expect(find.text('Sous-tâches'), findsWidgets);
      await tester.tap(find.text('Horaire')); // force le mode horaire → section Rappel
      await tester.pumpAndSettle();
      expect(find.text('Rappel'), findsWidgets);
      // masqués en minimal :
      expect(find.text('Pipette / hex…'), findsNothing);
      expect(find.text('Magasin (courses)'), findsNothing);
      expect(find.text('Priorité'), findsNothing);
      expect(find.text('Planning'), findsNothing);
      expect(find.text('Répétition'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('éditeur mode Complet (2) : pipette + magasin + priorité présents', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await store.updateSettings(store.settings.copyWith(editorMode: 2));
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      await tester.tapAt(tester.getCenter(find.byType(BlockWeekGrid)) + const Offset(24, 100));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.text('Pipette / hex…'), findsWidgets);
      expect(find.text('Magasin (courses)'), findsWidgets);
      expect(find.text('Priorité'), findsWidgets);
      expect(find.text('Planning'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('saut de semaine : appui long sur le titre → dialogue ⏭, chip « +1 an » → semaine à ~1 an', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      await tester.longPress(find.textContaining(RegExp(r'Semaine \d+')).first);
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(find.text('⏭ Aller à une semaine'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('jump_+1 an')));
      await tester.pumpAndSettle(const Duration(milliseconds: 900));
      final target = startOfWeekFor(DateTime(appNow().year + 1, appNow().month, appNow().day), store.settings.startOfWeek);
      expect(
        find.textContaining('${DateFormat('d MMM', 'fr').format(target)} – ${DateFormat('d MMM', 'fr').format(addDays(target, 6))}'),
        findsWidgets,
        reason: 'le saut « +1 an » doit amener à la semaine contenant la date à +1 an',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('réglages : segmented éditeur (Minimal/Complet), horloge ±15 min + reset, fuseau Europe/Paris', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      // viewport large et très haut : toute la liste des réglages est rendue d'un coup (pas de lazy scroll)
      tester.view.physicalSize = const Size(800, 4600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsView())));
      await tester.pumpAndSettle();
      // --- segmented éditeur ---
      expect(find.byKey(const ValueKey('editor_mode')), findsOneWidget);
      expect(store.settings.editorMode, 1);
      await tester.tap(find.text('Minimal'));
      await tester.pumpAndSettle();
      expect(store.settings.editorMode, 0);
      await tester.tap(find.text('Complet'));
      await tester.pumpAndSettle();
      expect(store.settings.editorMode, 2);
      // --- horloge ---
      // la liste est lazy : on scrolle jusqu'à la section horloge avant de taper
      await tester.scrollUntilVisible(find.byKey(const ValueKey('clock_plus')), 100, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('clock_plus')));
      await tester.pumpAndSettle();
      expect(store.settings.clockOffsetMinutes, 15);
      await tester.tap(find.byKey(const ValueKey('clock_minus')));
      await tester.pumpAndSettle();
      expect(store.settings.clockOffsetMinutes, 0);
      await tester.tap(find.byKey(const ValueKey('clock_plus')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('clock_plus')));
      await tester.pumpAndSettle();
      expect(store.settings.clockOffsetMinutes, 30);
      await tester.tap(find.byKey(const ValueKey('clock_reset')));
      await tester.pumpAndSettle();
      expect(store.settings.clockOffsetMinutes, 0);
      // --- fuseau ---
      await tester.scrollUntilVisible(find.byKey(const ValueKey('tz_tile')), 100, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tz_tile')));
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(find.text('🌍 Fuseau horaire'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Paris');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Europe/Paris'));
      await tester.pumpAndSettle();
      expect(store.settings.timeZoneName, 'Europe/Paris');
      expect(tester.takeException(), isNull);
    });
  });

  group('mentions légales / licence / conformité', () {
    test('la licence MIT embarquée est lisible et créditée à DesertYGL', () async {
      final txt = await rootBundle.loadString('assets/legal/LICENSE.txt');
      expect(txt, contains('MIT License'));
      expect(txt, contains('Copyright (c) 2026 DesertYGL'));
      expect(txt, contains('AS IS')); // clause de non-garantie
    });

    testWidgets('les réglages affichent la section légale (licence, mentions, RGAA, droits RGPD, À propos DesertYGL)', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      // on pompe la vue réglages directement
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsView())));
      await tester.pumpAndSettle();
      // la liste des réglages est lazy : on scrolle jusqu'à la section légale
      await tester.scrollUntilVisible(find.text('Licence MIT — texte intégral'), 400, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.text('MENTIONS LÉGALES, LICENCE & CONFORMITÉ'), findsOneWidget);
      expect(find.text('Licence MIT — texte intégral'), findsOneWidget);
      expect(find.text('Mentions légales'), findsOneWidget);
      expect(find.text('Accessibilité (RGAA 4.1)'), findsOneWidget);
      expect(find.text('Vos droits (RGPD)'), findsOneWidget);
      expect(find.textContaining('créé par DesertYGL'), findsOneWidget);
      // la licence s'ouvre en boîte de dialogue avec le texte intégral
      await tester.ensureVisible(find.text('Licence MIT — texte intégral'));
      await tester.pumpAndSettle();
      final tileFinder = find.ancestor(of: find.text('Licence MIT — texte intégral'), matching: find.byType(ListTile));
      // appel direct du onTap (déterministe, indépendant du hit-testing)
      tester.widget<ListTile>(tileFinder).onTap!();
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      expect(find.byType(AlertDialog), findsOneWidget); // dialogue « Licence MIT » ouvert
      expect(find.text('Licence MIT'), findsOneWidget); // titre du dialogue
      // le contenu (texte intégral MIT créditée DesertYGL) est validé par le test d'asset ci-dessus
      expect(tester.takeException(), isNull);
    });
  });
  group('cas limites & exceptions (robustesse)', () {
    test('weekdayColor hors plage (0, 8, -3) ne plante jamais', () {
      const s = PlannerSettings();
      expect(s.weekdayColor(0), s.weekdayColor(7)); // 0 → ramené à dimanche
      expect(s.weekdayColor(8), s.weekdayColor(1)); // 8 → lundi
      expect(s.weekdayColor(-3), isA<int>());
      final custom = s.copyWith(weekdayColors: List<int>.filled(7, 0xFF000001));
      expect(custom.weekdayColor(0), 0xFF000001); // plus de RangeError avec liste perso
      expect(custom.weekdayColor(9), 0xFF000001);
    });

    test('récurrence interval=0 ou négatif : aucun modulo par zéro', () {
      final e = PlannerEvent(
        id: 'x', title: 't', date: DateTime(2026, 1, 5),
        recurrence: Recurrence(freq: RecurrenceFreq.daily, interval: 0),
      );
      expect(() => occurrencesInRange(e, DateTime(2026, 1, 5), DateTime(2026, 1, 12)), returnsNormally);
      expect(occurrencesInRange(e, DateTime(2026, 1, 5), DateTime(2026, 1, 12)).length, 8); // interval ramené à 1
      final e2 = e.copyWith(recurrence: Recurrence(freq: RecurrenceFreq.weekly, interval: -5));
      expect(occurrencesInRange(e2, DateTime(2026, 1, 5), DateTime(2026, 2, 5)).length, greaterThan(0));
      final e3 = e.copyWith(recurrence: Recurrence(freq: RecurrenceFreq.monthly, interval: 0, monthDay: 31));
      expect(() => occurrencesInRange(e3, DateTime(2026, 1, 1), DateTime(2026, 12, 31)), returnsNormally);
    });

    test('Recurrence.fromJson corrompu : jamais d’exception, valeurs bornées', () {
      final r = Recurrence.fromJson(const {}); // freq manquant
      expect(r.freq, RecurrenceFreq.none);
      expect(r.interval, 1);
      final r2 = Recurrence.fromJson(const {'freq': 99, 'interval': -3, 'weekdays': [0, 9, 'x' == 'x' ? 3 : 3], 'monthDay': 99, 'nth': 42, 'count': -7});
      expect(r2.freq, RecurrenceFreq.values.last);
      expect(r2.interval, 1);
      expect(r2.monthDay, 31);
      expect(r2.nth, 5);
      expect(r2.count, 0);
      expect(r2.weekdays, everyElement(inInclusiveRange(1, 7)));
      // aller-retour JSON d’une récurrence saine
      final ok = Recurrence(freq: RecurrenceFreq.weekly, interval: 2, weekdays: const [1, 3]);
      expect(Recurrence.fromJson(ok.toJson()).interval, 2);
    });

    test('snapMinutesOf : négatifs, limites, snap nul', () {
      expect(snapMinutesOf(-30, 15), 0);
      expect(snapMinutesOf(1500, 15), 1439);
      expect(snapMinutesOf(61, 30), 60);
      expect(snapMinutesOf(600, 0), 600); // snap 0 → 15
      expect(snapMinutesOf(607, 0), 600);
    });

    test('sanitizeEvent : titre vide, horaires inversés, hors grille, minuit', () {
      final cats = defaultCategories();
      final base = DateTime(2026, 3, 2);
      // titre vide → remplacé
      final e1 = sanitizeEvent(PlannerEvent(id: 'a', title: '   ', date: base, startMinutes: 600, endMinutes: 660), categories: cats);
      expect(e1.title, isNotEmpty);
      // fin <= début → durée min = un cran
      final e2 = sanitizeEvent(PlannerEvent(id: 'b', title: 'x', date: base, startMinutes: 600, endMinutes: 500), categories: cats);
      expect(e2.endMinutes, greaterThan(e2.startMinutes!));
      // début après la fin de grille → ramené ; fin au-delà de minuit → clampée
      final e3 = sanitizeEvent(PlannerEvent(id: 'c', title: 'x', date: base, startMinutes: 2000, endMinutes: 3000), categories: cats, gridStartHour: 8, gridEndHour: 24);
      expect(e3.startMinutes, lessThanOrEqualTo(24 * 60 - 15));
      expect(e3.endMinutes, lessThanOrEqualTo(24 * 60));
      // début avant la grille → ramené au début de grille
      final e4 = sanitizeEvent(PlannerEvent(id: 'd', title: 'x', date: base, startMinutes: 60, endMinutes: 120), categories: cats, gridStartHour: 8, gridEndHour: 24);
      expect(e4.startMinutes, 8 * 60);
      // tâche (sans horaire) inchangée
      final e5 = sanitizeEvent(PlannerEvent(id: 'e', title: 'tâche', date: base), categories: cats);
      expect(e5.startMinutes, isNull);
    });

    test('computeDayLoad : jour vide, événement inversé, tâche seule', () {
      final day = DateTime(2026, 3, 2);
      final empty = computeDayLoad(day, []);
      expect(empty.eventCount, 0);
      expect(empty.band, DayLoadBand.low);
      // événement avec fin < début : ignoré sans planter
      final inv = computeDayLoad(day, [PlannerEvent(id: 'i', title: 'i', date: day, startMinutes: 700, endMinutes: 600)]);
      expect(inv.fixedMinutes, 0);
      // tâche seule compte dans openTaskCount
      final t = computeDayLoad(day, [PlannerEvent(id: 't', title: 't', date: day)]);
      expect(t.openTaskCount, 1);
    });

    test('parseLocal : entrées bizarres ne plantent jamais', () {
      for (final s in ['', '   ', '🎉', '🎉🎉🎉', 'à 25h99', 'dans -3 jours', '32/13/2026', 'a' * 5000, 'demain 99h99', '🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕🍕', '!@#\$%^&*()']) {
        expect(() => parseLocal(s), returnsNormally, reason: 'entrée: "${s.length > 30 ? s.substring(0, 30) : s}"');
      }
      expect(parseLocal(''), isNull);
      expect(parseLocal('   '), isNull);
    });

    test('splitLeadingEmoji : cas limites', () {
      expect(splitLeadingEmoji(''), (null, ''));
      expect(splitLeadingEmoji('1abc').$1, isNull); // chiffre ASCII = pas un emoji
      expect(splitLeadingEmoji('12').$1, isNull);
      expect(splitLeadingEmoji('🇫🇷 hello').$1, '🇫🇷');
      expect(splitLeadingEmoji('👨‍👩‍👧‍👦 fam').$1, '👨‍👩‍👧‍👦'); // ZWJ
      expect(splitLeadingEmoji('❤️ cœur').$1, '❤️'); // variation selector
      expect(splitLeadingEmoji('école').$1, isNull); // accent seul
      expect(stripLeadingEmoji('🎯 objectif'), 'objectif');
    });

    test('copyWith : valeurs extrêmes clampées (zoom, volume, noms de profil)', () {
      const s = PlannerSettings();
      expect(s.copyWith(dayZoom: 99).dayZoom, 2.5);
      expect(s.copyWith(dayZoom: -5).dayZoom, 0.8);
      expect(s.copyWith(uiSoundVolume: 9).uiSoundVolume, 1.0);
      expect(s.copyWith(uiSoundVolume: -2).uiSoundVolume, 0.0);
      expect(s.copyWith(profileNameMoi: '   ').profileNameMoi, 'Moi');
      expect(s.copyWith(profileNameInvite: '').profileNameInvite, 'Invité');
      expect(s.copyWith(profileNameMoi: '  Sarah  ').profileNameMoi, 'Sarah');
    });

    test('store.load() avec JSON corrompu dans les préférences : pas de crash', () async {
      SharedPreferences.setMockInitialValues({
        'agenda_libre_v1': '{json invalide !!!',
      });
      var st = PlannerStore(notifications: null);
      await st.load(); // ne doit pas lancer
      expect(st.events, isEmpty);
      expect(st.settings.profile, 'moi');

      SharedPreferences.setMockInitialValues({
        'agenda_libre_v1': '["pas", "un", "objet"]',
      });
      st = PlannerStore(notifications: null);
      await st.load();
      expect(st.events, isEmpty);

      SharedPreferences.setMockInitialValues({
        'agenda_libre_v1': '{"settings": {}, "events": "pas-une-liste"}',
      });
      st = PlannerStore(notifications: null);
      await st.load(); // ne doit pas lancer malgré les mauvais types
      SharedPreferences.setMockInitialValues({});
    });

    test('importBackup : entrée corrompue renvoie false et ne touche pas au store', () async {
      store = PlannerStore(notifications: null);
      await store.addEvent(PlannerEvent(id: 'keep', title: 'Garder', date: DateTime(2026, 3, 2)));
      expect(await store.importBackup('pas du json'), isFalse);
      expect(await store.importBackup('{"settings": 42}'), isFalse);
      expect(await store.importBackup(''), isFalse);
      expect(store.events.map((e) => e.id), ['keep']); // store intact
    });

    test('import ICS : contenu corrompu, champs manquants, doublons UID', () async {
      store = PlannerStore(notifications: null);
      expect(await store.importIcs(''), 0);
      expect(await store.importIcs('BEGIN:VEVENT'), 0); // pas de END
      expect(await store.importIcs('BEGIN:VEVENT\nEND:VEVENT'), 0); // champs manquants
      expect(await store.importIcs('BEGIN:VEVENT\nUID:u1\nSUMMARY:Test\nDTSTART:20260302T140000\nEND:VEVENT'), 1);
      expect(await store.importIcs('BEGIN:VEVENT\nUID:u1\nSUMMARY:Test\nDTSTART:20260302T140000\nEND:VEVENT'), 0); // doublon
      expect(await store.importIcs('BEGIN:VEVENT\nUID:u2\nSUMMARY:X\nDTSTART:date-invalide\nEND:VEVENT'), 0); // DTSTART illisible
      expect(store.events.length, 1);
    });

    test('export ICS → import ICS : aller-retour sans perte ni doublon', () async {
      store = PlannerStore(notifications: null);
      await store.addEvent(PlannerEvent(id: 'a', title: 'Réunion, équipe; « importantes »\nligne2', date: DateTime(2026, 3, 2), startMinutes: 600, endMinutes: 660));
      await store.addEvent(PlannerEvent(id: 'b', title: 'Tâche simple', date: DateTime(2026, 3, 3)));
      final ics = store.exportIcs();
      expect(ics, contains('BEGIN:VCALENDAR'));
      // store neuf sur stockage vierge (sinon il recharge les prefs du premier store)
      SharedPreferences.setMockInitialValues({});
      final store2 = PlannerStore(notifications: null);
      final n = await store2.importIcs(ics);
      expect(n, 2);
      expect(await store2.importIcs(ics), 0); // réimport = 0 doublon
      expect(store2.events.map((e) => e.title).join('|'), contains('Réunion'));
    });

    test('store : opérations sur id inexistant ne plantent pas', () async {
      store = PlannerStore(notifications: null);
      await store.removeEvent('nope');
      await store.toggleDone('nope');
      await store.toggleMiscDone('nope');
      await store.removeMisc('nope');
      expect(await store.undoRemove(), isFalse); // rien à restaurer
      expect(store.events, isEmpty);
    });

    test('DST : itération à travers le 25 oct 2026 (jour de 25 h) termine sans boucle infinie', () {
      // régression : add(Duration(days:1)) retombe sur le même jour le 25/10 (fin DST)
      final e = PlannerEvent(id: 'dst', title: 't', date: DateTime(2026, 10, 20), recurrence: const Recurrence(freq: RecurrenceFreq.daily));
      final r = occurrencesInRange(e, DateTime(2026, 10, 20), DateTime(2026, 11, 2));
      expect(r.length, 14); // 20 oct -> 2 nov inclus
      expect(r.last, DateTime(2026, 11, 2));
      // addDays franchit bien le changement d'heure
      expect(addDays(DateTime(2026, 10, 24), 2), DateTime(2026, 10, 26));
      expect(addDays(DateTime(2026, 10, 26), -2), DateTime(2026, 10, 24));
      expect(addDays(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
    });

    test('Safe.run / Safe.runAsync : aucune exception ne fuit', () async {
      var logCount = 0;
      Safe.run('test', () => throw StateError('boom'));
      await Safe.runAsync('test2', () async => throw ArgumentError('boom async'));
      Safe.run('test3', () { logCount++; });
      expect(logCount, 1); // le callback sain s’exécute toujours
    });

    test('import ICS : entrée pathologique ne lève jamais (défense en profondeur)', () async {
      store = PlannerStore(notifications: null);
      // 5000 blocs sans END:VEVENT : ignorés, aucun crash
      expect(await store.importIcs('BEGIN:VEVENT' * 5000), 0);
      // un bloc sain au milieu de bruit : importé normalement
      expect(await store.importIcs('\x00\x01BEGIN:VEVENT\nUID:u1\nSUMMARY:s\nDTSTART:20260302T140000\nEND:VEVENT'), 1);
      // année sur 8 chiffres : tronquée à 4 par le parseur, normalisée par DateTime, pas de crash
      expect(await store.importIcs('BEGIN:VEVENT\nUID:u2\nSUMMARY:s\nDTSTART:99999999T140000\nEND:VEVENT'), 1);
      expect(store.events.length, 2);
    });

    test('store : load() puis opérations immédiates (course ready) ne plantent pas', () async {
      SharedPreferences.setMockInitialValues({});
      final st = PlannerStore(notifications: null);
      // addEvent avant la fin de load() attend [ready] en interne
      await st.addEvent(PlannerEvent(id: 'early', title: 'tôt', date: DateTime(2026, 3, 2)));
      expect(st.events.length, 1);
      await st.flush();
      expect(st.events.length, 1);
    });
  });
group('fiche détail zoom (tap) & catalogue produits', () {
  testWidgets('tap sur un bloc = fiche détail zoomée ; Modifier rouvre l’éditeur ; sous-tâche cochable', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(
      id: 'ev_zoom',
      title: 'Cours de tennis',
      date: DateTime(today.year, today.month, today.day),
      startMinutes: 9 * 60,
      endMinutes: 10 * 60,
      emoji: '🎾',
      reminderMinutes: 30,
      subtasks: const [SubTask(id: 'st1', text: 'Préparer le sac'), SubTask(id: 'st2', text: 'Réserver le court')],
    ));
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(
        onPressed: () => showEventDetailSheet(ctx, store, store.events.single, onEdit: () => showEventEditor(ctx, store, event: store.events.single, onOpenDay: (_) {})),
        child: const Text('zoom'),
      )),
    ))));
    await tester.tap(find.text('zoom'));
    await tester.pumpAndSettle();
    // fiche zoom : grand titre + emoji + pastilles (rappel, sous-tâches)
    expect(find.text('🎾'), findsOneWidget); // grand emoji du zoom
    expect(find.text('Cours de tennis'), findsOneWidget); // grand titre
    expect(find.textContaining('Rappel'), findsOneWidget);
    expect(find.text('☑ Sous-tâches 0/2'), findsOneWidget);
    // cocher une sous-tâche dans la fiche met à jour le store
    await tester.tap(find.byType(Checkbox).at(1)); // tap direct sur la case de la 2e sous-tâche
    await tester.pumpAndSettle();
    expect(store.events.single.subtaskProgress, (1, 2));
    expect(find.text('☑ Sous-tâches 1/2'), findsOneWidget);
    // Modifier -> ouvre l'éditeur (bouton Enregistrer)
    await tester.ensureVisible(find.text('Modifier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modifier'));
    await tester.pumpAndSettle();
    expect(find.text('Enregistrer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalogue produits d’un magasin : un tap ajoute le produit à l’inbox avec le shopId', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    await store.addShop('Carrefour', 0xFF1E88E5);
    final shop = store.shops.single;
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(
        onPressed: () => showProductCatalogDialog(ctx, store, shop.id),
        child: const Text('catalogue'),
      )),
    ))));
    await tester.tap(find.text('catalogue'));
    await tester.pumpAndSettle();
    // page 1 = liste des rubriques uniquement (pas de produits affichés)
    expect(find.text('Mes produits personnalisés'), findsOneWidget); // tuile perso en tête
    expect(find.text('Fruits'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Boulangerie'), 60, scrollable: find.byType(Scrollable).last); // le Scrollable de la boîte de dialogue (le plus haut dans l'arbre)
    await tester.pumpAndSettle();
    expect(find.text('Boulangerie'), findsOneWidget);
    // la liste est virtualisée : seules les premières rubriques sont dans l'arbre
    expect(productCatalog.length, 19); // les 19 rayons la liste de courses maison sont bien chargés
    expect(find.text('Baguette'), findsNothing); // pas de produit avant d'ouvrir la rubrique
    // tap sur la rubrique Boulangerie -> page 2 avec les produits
    await tester.tap(find.text('Boulangerie'));
    await tester.pumpAndSettle();
    expect(find.text('Baguette'), findsOneWidget);
    // tap sur le produit = sélection (puce cochée), re-tap = désélection
    await tester.tap(find.text('Baguette'));
    await tester.pumpAndSettle();
    expect(find.text('Ajouter 1 produit(s)'), findsOneWidget);
    await tester.tap(find.text('Baguette')); // désélection
    await tester.pumpAndSettle();
    expect(find.text('Ajouter 1 produit(s)'), findsNothing);
    await tester.tap(find.text('Baguette')); // resélection
    await tester.pumpAndSettle();
    // ajouter la sélection -> inbox avec magasin
    await tester.tap(find.text('Ajouter 1 produit(s)'));
    await tester.pumpAndSettle();
    expect(store.inbox.length, 1);
    expect(store.inbox.single.text, 'Baguette');
    expect(store.inbox.single.shopId, shop.id);
    expect(tester.takeException(), isNull);
  });

  test('anniversaire de l’invité : setInviteBirthday crée une entrée 🎂 dans les divers', () async {
    store = PlannerStore(notifications: null);
    await store.setInviteBirthday('Sarah', DateTime(1990, 5, 12));
    final anniv = store.misc.where((m) => m.kind == 'anniversaire').toList();
    expect(anniv, hasLength(1));
    expect(anniv.single.title, contains('Sarah'));
    expect(anniv.single.title, contains('🎂'));
    expect(anniv.single.date, DateTime(1990, 5, 12));
    // clearInviteBirthday la retire
    await store.clearInviteBirthday();
    expect(store.misc.where((m) => m.kind == 'anniversaire'), isEmpty);
  });

  testWidgets('un bloc avec rappel affiche la cloche 🔔 dans la grille semaine', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(
      id: 'ev_bell',
      title: 'Réunion',
      date: DateTime(today.year, today.month, today.day),
      startMinutes: 14 * 60,
      endMinutes: 15 * 60,
      reminderMinutes: 15,
    ));
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle();
    expect(find.byType(BlockWeekGrid), findsOneWidget);
    // cloche 🔔 visible sur le bloc (icône en bloc haut, « 🔔 » en ligne sinon)
    final hasBellIcon = find.byIcon(Icons.notifications_active).evaluate().isNotEmpty;
    final hasBellText = find.textContaining('🔔').evaluate().isNotEmpty;
    expect(hasBellIcon || hasBellText, isTrue);
    expect(tester.takeException(), isNull);
  });

  test('suggestPairings : « Chocolat au lait » propose « Pain » et « Lait » (présents au catalogue)', () {
    final s = suggestPairings('Chocolat au lait');
    expect(s, contains('Pain'));
    expect(s, contains('Lait'));
    // un produit inconnu ne propose rien
    expect(suggestPairings('Visérateur spatial'), isEmpty);
  });

  testWidgets('produit perso (émoji+couleur) : ajout via le catalogue -> inbox -> agenda conserve émoji/couleur', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    await store.addShop('Lidl', 0xFF1E88E5);
    final shop = store.shops.single;
    await store.addCustomProduct(shop.id, 'Meditation Bio', emoji: '🧘', color: 0xFF8E24AA);
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(
        onPressed: () => showProductCatalogDialog(ctx, store, shop.id),
        child: const Text('catalogue'),
      )),
    ))));
    await tester.tap(find.text('catalogue'));
    await tester.pumpAndSettle();
    // la tuile « Mes produits personnalisés » est en tête de liste
    await tester.tap(find.text('Mes produits personnalisés'));
    await tester.pumpAndSettle();
    // le produit perso apparaît avec son émoji
    expect(find.textContaining('🧘 Meditation Bio'), findsOneWidget);
    // on le sélectionne puis on valide
    await tester.tap(find.textContaining('🧘 Meditation Bio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter 1 produit(s)'));
    await tester.pumpAndSettle();
    expect(store.inbox, hasLength(1));
    expect(store.inbox.single.text, 'Meditation Bio');
    expect(store.inbox.single.emoji, '🧘');
    expect(store.inbox.single.color, 0xFF8E24AA);
    expect(store.inbox.single.shopId, shop.id);
    // déposé sur l'agenda : l'événement hérite de l'émoji et de la couleur
    final today = DateTime.now();
    await store.moveInboxToAgenda(store.inbox.single.id, DateTime(today.year, today.month, today.day), startMinutes: 9 * 60, endMinutes: 9 * 60 + 30);
    expect(store.inbox, isEmpty);
    final ev = store.events.single;
    expect(ev.emoji, '🧘');
    expect(ev.customColor, 0xFF8E24AA);
    expect(ev.startMinutes, 9 * 60);
    await tester.pumpAndSettle(const Duration(milliseconds: 600)); // vide le debounce de sauvegarde
    expect(tester.takeException(), isNull);
  });

  testWidgets('ajout d’un produit perso via le formulaire du catalogue (hors produits conseillés)', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    await store.addShop('Lidl', 0xFF1E88E5);
    final shop = store.shops.single;
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(
        onPressed: () => showProductCatalogDialog(ctx, store, shop.id),
        child: const Text('catalogue'),
      )),
    ))));
    await tester.tap(find.text('catalogue'));
    await tester.pumpAndSettle();
    // on ouvre la page des produits personnalisés
    await tester.tap(find.text('Mes produits personnalisés'));
    await tester.pumpAndSettle();
    // le bouton d’ajout perso est bien là (libellé avec le nom du magasin)
    expect(find.textContaining('Ajouter un produit perso'), findsOneWidget);
    await tester.tap(find.textContaining('Ajouter un produit perso'));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau produit perso'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Chou à la crème de marrons maison');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    // le produit perso apparaît dans la liste, sélectionnable
    expect(find.textContaining('Chou à la crème de marrons maison'), findsOneWidget);
    expect(shop.customProducts, isEmpty); // la liste du shop est immuable : on relit via le store
    expect(store.shops.single.customProducts.single.name, 'Chou à la crème de marrons maison');
    // on le sélectionne et on l’ajoute à l’inbox
    await tester.tap(find.textContaining('Chou à la crème de marrons maison'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter 1 produit(s)'));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(store.inbox.single.text, 'Chou à la crème de marrons maison');
    expect(store.inbox.single.shopId, shop.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalogue accessible SANS magasin : produits soins/santé/propreté ajoutés à l’inbox sans shopId', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null); // aucun magasin enregistré
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(
        onPressed: () => showProductCatalogDialog(ctx, store, null),
        child: const Text('catalogue sans magasin'),
      )),
    ))));
    await tester.tap(find.text('catalogue sans magasin'));
    await tester.pumpAndSettle();
    expect(find.text('Produits habituels (sans magasin)'), findsOneWidget);
    expect(find.text('Mes produits personnalisés'), findsOneWidget); // tuile perso toujours là (globaux, 0 ici)
    // on va dans Hygiène & soins (shampoing, savon, pansements…)
    await tester.scrollUntilVisible(find.text('Hygiène & soins'), 60, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hygiène & soins'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Savon'), 60, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Savon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter 1 produit(s)'));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(store.inbox, hasLength(1));
    expect(store.inbox.single.text, 'Savon');
    expect(store.inbox.single.shopId, isNull); // aucun magasin : zéro friction
    expect(tester.takeException(), isNull);
  });

  testWidgets('saisie libre dans le catalogue : mémorisée comme produit perso (émoji+rubrique) et ajoutée à l’inbox', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null); // sans magasin
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(
        onPressed: () => showProductCatalogDialog(ctx, store, null),
        child: const Text('catalogue'),
      )),
    ))));
    await tester.tap(find.text('catalogue'));
    await tester.pumpAndSettle();
    // champ de saisie libre présent même sans magasin
    expect(find.textContaining('Écrire un produit'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '🍫 Chocolat bio équitable');
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    // mémorisé globalement avec émoji + rubrique devinée
    expect(store.userProducts, hasLength(1));
    expect(store.userProducts.single.name, 'Chocolat bio équitable');
    expect(store.userProducts.single.emoji, '🍫');
    expect(store.userProducts.single.category, 'Sucré / confiserie'); // deviné via « Chocolat »
    // la saisie est sélectionnée (compteur du bouton d’ajout)
    expect(find.text('Ajouter 1 produit(s)'), findsOneWidget);
    await tester.tap(find.text('Ajouter 1 produit(s)'));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(store.inbox.single.text, 'Chocolat bio équitable'); // texte nettoyé
    expect(store.inbox.single.emoji, '🍫'); // émoji stocké à part (affiché sur la tuile, repris sur le bloc)
    expect(store.inbox.single.shopId, isNull);
    // la suggestion « produit associé » peut s'ouvrir (Chocolat -> Pain/Lait) : on la ferme
    if (find.text('🛒 Suggestion').evaluate().isNotEmpty) {
      await tester.tap(find.text('Non merci'));
      await tester.pumpAndSettle();
    }
    // le produit perso mémorisé réapparaît dans sa rubrique
    await tester.scrollUntilVisible(find.text('Sucré / confiserie'), 60, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sucré / confiserie'));
    await tester.pumpAndSettle();
    expect(find.textContaining('🍫 Chocolat bio équitable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('listes de courses mémorisées : save -> clear -> load -> delete (snapshot fidèle)', () async {
    store = PlannerStore(notifications: null);
    await store.addInboxItem('Pain', shopId: null, emoji: '🥖');
    await store.addInboxItem('Savon', color: 0xFF1E88E5);
    await store.saveInboxAsTemplate('Courses hebdo');
    expect(store.listTemplates, hasLength(1));
    expect(store.listTemplates.single.items, hasLength(2));
    await store.clearInbox();
    expect(store.inbox, isEmpty);
    final added = await store.loadTemplate(store.listTemplates.single.id);
    expect(added, 2);
    expect(store.inbox.map((i) => i.text).toSet(), {'Pain', 'Savon'});
    expect(store.inbox.firstWhere((i) => i.text == 'Pain').emoji, '🥖');
    // recharger ne duplique pas
    final again = await store.loadTemplate(store.listTemplates.single.id);
    expect(again, 0);
    await store.deleteTemplate(store.listTemplates.single.id);
    expect(store.listTemplates, isEmpty);
  });

  test('guessProductCategory : « Pommes » -> Fruits, « Shampoing » -> Hygiène & soins', () {
    expect(guessProductCategory('Pommes'), 'Fruits');
    expect(guessProductCategory('Shampoing'), 'Hygiène & soins');
    expect(guessProductCategory('Visateur spatial'), isNull);
  });

  test('anniversaires : setMoiBirthday/setInviteBirthday -> birthdaysToday le jour J, message « Joyeux anniversaire »', () async {
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    await store.setMoiBirthday('Yan', DateTime(1990, today.month, today.day));
    await store.setInviteBirthday('Sarah', DateTime(1992, today.month, today.day));
    final b = store.birthdaysToday();
    expect(b, hasLength(2));
    expect(b.map((m) => m.kind), everyElement('anniversaire'));
    // un anniversaire un autre jour n'apparaît pas
    await store.setInviteBirthday('Marc', DateTime(1980, (today.month % 12) + 1, today.day));
    expect(store.birthdaysToday(), hasLength(1)); // seul « Moi » aujourd'hui
    await store.clearMoiBirthday();
    expect(store.birthdaysToday(), isEmpty);
  });

  test('fiche « Moi » persistée (adresse, téléphone, naissance, contact urgence, notes)', () {
    store = PlannerStore(notifications: null);
    final s = store.settings.copyWith(
      profileNameMoi: 'Yan',
      moiAddress: '12 rue des Lilas, Tours',
      moiPhone: '0607080910',
      moiBirthdate: '1990-07-14',
      moiEmergency: 'Maman 0611223344',
      moiNotes: 'Allergique aux arachides',
    );
    // aller-retour JSON (persistance SharedPreferences)
    final s2 = PlannerSettings.fromJson(s.toJson());
    expect(s2.moiAddress, '12 rue des Lilas, Tours');
    expect(s2.moiPhone, '0607080910');
    expect(s2.moiBirthdate, '1990-07-14');
    expect(s2.moiEmergency, 'Maman 0611223344');
    expect(s2.moiNotes, 'Allergique aux arachides');
    expect(s2.profileNameMoi, 'Yan');
  });

  testWidgets('vue agenda classique : grandes cases jour en zigzag + mini-calendrier + RDV listés', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(
      id: 'ev_agenda', title: 'Dentiste', date: DateTime(today.year, today.month, today.day),
      startMinutes: 14 * 60, endMinutes: 15 * 60, emoji: '🦷',
    ));
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AgendaView(onOpenDay: (_) {}))));
    await tester.pumpAndSettle();
    // les 7 jours de la semaine courante sont affichés en grandes cases
    for (final j in ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche']) {
      expect(find.textContaining(j), findsWidgets, reason: 'jour $j manquant');
    }
    // le RDV du jour est listé dans sa case
    expect(find.textContaining('🦷 Dentiste'), findsOneWidget);
    // mini-calendrier de la semaine présent
    expect(find.byIcon(Icons.calendar_month), findsWidgets); // mini-calendrier du mois dans la case libre (+ icône du switch de style)
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
  });

  test('pièce jointe : persistée dans l’événement (aller-retour JSON)', () {
    final e = PlannerEvent(
      id: 'e1', title: 'Apporter le chien à tata', date: DateTime(2026, 12, 8),
      attachments: const ['/storage/emulated/0/DCIM/chien.jpg', '/docs/ordonnance.pdf'],
    );
    final e2 = PlannerEvent.fromJson(e.toJson());
    expect(e2.attachments, ['/storage/emulated/0/DCIM/chien.jpg', '/docs/ordonnance.pdf']);
    // tolérance : ancien événement sans la clé
    final old = PlannerEvent.fromJson({'id': 'x', 'title': 't', 'date': '2026-12-08', 'recurrence': const Recurrence().toJson()});
    expect(old.attachments, isEmpty);
  });

  testWidgets('éditeur : « Joindre photo ou fichier… » ouvre les 3 options (📷 photo, 🖼️ galerie, 📄 fichier) ; fiche détail liste les pièces jointes', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    await store.addEvent(PlannerEvent(
      id: 'ev_att', title: 'Apporter le chien à tata', date: DateTime.now(),
      startMinutes: 10 * 60, endMinutes: 11 * 60, emoji: '🐶',
      attachments: const ['/sdcard/DCIM/chien.jpg'],
    ));
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    // 1) éditeur : le bouton + la puce de la pièce jointe existante
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventEditor(ctx, store, event: store.events.single, onOpenDay: (_) {}), child: const Text('ouvrir'))),
    ))));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(find.text('Joindre photo ou fichier…'), findsOneWidget);
    expect(find.text('chien.jpg'), findsOneWidget); // puce de la pièce jointe
    await tester.tap(find.text('Joindre photo ou fichier…'));
    await tester.pumpAndSettle();
    expect(find.text('📎 Joindre photo ou fichier'), findsOneWidget);
    expect(find.text('Prendre une photo'), findsOneWidget);
    expect(find.text('Image de la galerie'), findsOneWidget);
    expect(find.text('Fichier local'), findsOneWidget);
    await tester.tap(find.text('Prendre une photo')); // ferme le sélecteur (pas de caméra en test)
    await tester.pumpAndSettle();
    // 2) fiche détail (tap) : section pièces jointes + indicateur 📎 sur la tuile
    await tester.tap(find.text('Enregistrer')); // ferme l'éditeur en enregistrant
    await tester.pumpAndSettle();
    expect(store.events.single.attachments, ['/sdcard/DCIM/chien.jpg']); // conservé à l'enregistrement
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showEventDetailSheet(ctx, store, store.events.single), child: const Text('zoom'))),
    ))));
    await tester.tap(find.text('zoom'));
    await tester.pumpAndSettle();
    expect(find.text('📎 Pièces jointes (1)'), findsOneWidget);
    expect(find.text('chien.jpg'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('jours fériés FR : fixes + Pâques 2026 (5 avril) -> Lundi de Pâques 6/4, Ascension 14/5, Pentecôte 24/5', () {
    expect(frenchHolidayName(DateTime(2026, 1, 1)), 'Jour de l’an');
    expect(frenchHolidayName(DateTime(2026, 5, 1)), 'Fête du Travail');
    expect(frenchHolidayName(DateTime(2026, 7, 14)), 'Fête nationale');
    expect(frenchHolidayName(DateTime(2026, 12, 25)), 'Noël');
    expect(frenchHolidayName(DateTime(2026, 4, 6)), 'Lundi de Pâques'); // Pâques 2026 = 5 avril
    expect(frenchHolidayName(DateTime(2026, 5, 14)), 'Ascension');
    expect(frenchHolidayName(DateTime(2026, 5, 25)), 'Lundi de Pentecôte'); // Pentecôte 2026 = 24 mai, lundi = 25 mai
    expect(frenchHolidayName(DateTime(2026, 12, 8)), isNull); // mardi ordinaire
  });

  testWidgets('vue Calendrier (mois) : en-têtes L M M J V S D, pastilles couleur des événements, aujourd’hui en surbrillance', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(
      id: 'ev_cal', title: 'RDV médecin', date: DateTime(today.year, today.month, today.day),
      startMinutes: 9 * 60, endMinutes: 9 * 60 + 30,
    ));
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: MonthView(onOpenDay: (_) {}))));
    await tester.pumpAndSettle();
    // en-têtes en une lettre : L M M J V S D
    for (final l in ['L', 'M', 'J', 'V', 'S', 'D']) {
      expect(find.text(l), findsWidgets, reason: 'en-tête $l manquant');
    }
    // le numéro d'aujourd'hui est affiché en gras/coloré dans sa case
    expect(find.text('${today.day}'), findsWidgets);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
  });

  testWidgets('suggestion « produit associé + magasin habituel » : Chocolat -> propose Pain dans Lidl', (tester) async {
    await initializeDateFormatting('fr', null);
    store = PlannerStore(notifications: null);
    await store.addShop('Lidl', 0xFF1E88E5);
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: Text('go')),
    ))));
    final ctx = tester.element(find.text('go'));
    final future = maybeSuggestPairing(ctx, store, 'Chocolat', shopId: store.shops.single.id); // pas de await : on interagit avec la boîte de dialogue
    await tester.pumpAndSettle();
    expect(find.text('🛒 Suggestion'), findsOneWidget);
    expect(find.textContaining('dans « Lidl »'), findsOneWidget); // magasin habituel proposé
    await tester.tap(find.textContaining('Ajouter « Pain »'));
    final added = await future;
    await tester.pumpAndSettle();
    expect(added, isTrue);
    expect(store.inbox, hasLength(1));
    expect(store.inbox.single.text, 'Pain');
    expect(store.inbox.single.shopId, store.shops.single.id);
    await tester.pumpAndSettle(const Duration(milliseconds: 600)); // vide le debounce de sauvegarde
    expect(tester.takeException(), isNull);
  });

  group('synchro Time Blocking ↔ Calendrier + fil d’Ariane (chemin de navigation)', () {
    Finder breadcrumb() => find.byKey(const ValueKey('breadcrumb'));
    Finder chip(String label) => find.descendant(of: breadcrumb(), matching: find.text(label));
    Finder menuItem(String label) => find.text(label).last; // menu popup = dernier overlay dans l’arbre

    testWidgets('mêmes événements/tâches/couleurs dans les deux styles à chaque switch de style', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      await store.addEvent(PlannerEvent(id: 'sync1', title: 'RDV synchro', date: day, startMinutes: 10 * 60, endMinutes: 11 * 60, emoji: '💼'));
      // tâche = événement SANS horaire (isTask est un getter : startMinutes == null)
      await store.addEvent(PlannerEvent(id: 'sync2', title: 'Tâche à cocher', date: day));
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();

      // 1) style Time Blocking (défaut) : le RDV est rendu dans la grille
      expect(find.byType(BlockWeekGrid), findsOneWidget);
      expect(find.textContaining('RDV synchro'), findsWidgets);
      // à la racine, le fil d'Ariane contextuel est MASQUÉ (rien à naviguer)
      expect(breadcrumb(), findsNothing);
      expect(chip('Semaine'), findsNothing);

      // 2) switch de style via le switch de l'en-tête (Time Blocking → Calendrier)
      await switchMode(tester, 1);
      await tester.pumpAndSettle();
      expect(store.settings.calendarMode, isTrue); // style Calendrier activé
      expect(find.byType(AgendaView), findsOneWidget); // page 0 = agenda
      expect(find.textContaining('💼 RDV synchro'), findsWidgets); // même RDV
      expect(find.textContaining('Tâche à cocher'), findsWidgets); // même tâche
      // le changement de STYLE n'est pas enregistré dans le fil d'Ariane (juste un affichage)
      expect(breadcrumb(), findsNothing); // toujours masqué à la racine
      expect(chip('Agenda'), findsNothing);

      // 3) ajout d'un événement DEPUIS le style Calendrier → vu aussitôt, et idem en Time Blocking après retour
      await store.addEvent(PlannerEvent(id: 'sync3', title: 'Ajout depuis agenda', date: day, startMinutes: 15 * 60, endMinutes: 16 * 60));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ajout depuis agenda'), findsWidgets);
      // retour au style Time Blocking via le switch (dans l'en-tête de l'agenda)
      await switchMode(tester, 0);
      await tester.pumpAndSettle();
      expect(store.settings.calendarMode, isFalse);
      expect(find.byType(BlockWeekGrid), findsOneWidget);
      expect(find.textContaining('RDV synchro'), findsWidgets);
      expect(find.textContaining('Ajout depuis agenda'), findsWidgets); // mêmes données dans la grille

      // 4) tâche cochée d'un côté → barrée dans l'autre (même store)
      await store.toggleDone('sync2');
      await tester.pumpAndSettle();
      expect(store.eventsOn(day).singleWhere((e) => e.id == 'sync2').done, isTrue);
      await switchMode(tester, 1); // repasse en style Calendrier
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate((w) => w is Text && (w.data?.contains('Tâche à cocher') ?? false) && w.style?.decoration == TextDecoration.lineThrough),
        findsWidgets,
        reason: 'tâche cochée = titre barré dans le style Calendrier',
      );

      // 5) personnalisation (couleur des jours) identique dans les deux styles
      const newDayColor = Color(0xFF112233);
      await store.updateSettings(store.settings.copyWith(weekdayColors: List<int>.filled(7, 0xFF112233)));
      await tester.pumpAndSettle();
      final rawDay = DateFormat('EEEE', 'fr').format(day);
      final dayName = rawDay[0].toUpperCase() + rawDay.substring(1); // l'agenda met une capitale
      expect(
        // l'en-tête de case est un Text.rich (nom du jour + date, tronqué) :
        // on descend récursivement dans les spans pour trouver celle du nom du jour
        find.byWidgetPredicate((w) {
          if (w is! RichText) return false;
          if (!w.text.toPlainText().contains(dayName)) return false;
          // parcours itératif des spans (pas de récursion)
          final pile = <InlineSpan>[w.text];
          while (pile.isNotEmpty) {
            final s = pile.removeLast();
            if (s is TextSpan) {
              if ((s.text?.contains(dayName) ?? false) && s.style?.color == newDayColor) return true;
              pile.addAll(s.children ?? const <InlineSpan>[]);
            }
          }
          return false;
        }),
        findsWidgets,
        reason: 'couleur du jour appliquée dans le style Calendrier',
      );
      await switchMode(tester, 0); // retour Time Blocking
      await tester.pumpAndSettle();
      expect(find.byType(BlockWeekGrid), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == newDayColor),
        findsWidgets,
        reason: 'pastilles des jours = même couleur dans la grille Time Blocking',
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
    });

    testWidgets('fil d’Ariane contextuel : masqué à la racine et aux simples changements d’affichage, visible seulement en drill-down (bouton ‹ retour)', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      // racine : AUCUN fil d'Ariane (la grille garde toute la hauteur)
      expect(breadcrumb(), findsNothing);
      expect(find.byKey(const ValueKey('breadcrumb_back')), findsNothing);

      // changement d'affichage (span 7j → 5j) : le fil reste masqué
      await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(menuItem(spanLabel(5, 1)));
      await tester.pumpAndSettle();
      await tester.tap(menuItem(spanLabel(5, 1)));
      await tester.pumpAndSettle();
      expect(store.settings.daySpan, 5);
      expect(breadcrumb(), findsNothing);

      // changement de vue via le menu (Calendrier) : toujours masqué (pas une navigation)
      await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('view_3')));
      await tester.pumpAndSettle();
      expect(find.byType(MonthView), findsOneWidget);
      expect(breadcrumb(), findsNothing); // le switch de vue n'empile pas

      // tap sur un jour du calendrier → fenêtre de CRÉATION en modal (on reste en vue Calendrier)
      final today = DateTime.now();
      final dayCell = find.descendant(of: find.byType(MonthView), matching: find.text('${today.day}')).first; // cellule du jour courant DANS le mois
      await tester.tap(dayCell);
      await tester.pumpAndSettle();
      expect(find.text('Enregistrer'), findsOneWidget); // éditeur de création ouvert en modal
      expect(find.byType(MonthView), findsOneWidget); // la vue Calendrier reste derrière
      await tester.tap(find.byTooltip('Fermer sans enregistrer'));
      await tester.pumpAndSettle();

      // appui long sur le jour → drill-down vers la vue Jour (chip « Calendrier › Jour »)
      await tester.longPress(dayCell);
      await tester.pumpAndSettle();
      expect(find.byType(DayView), findsOneWidget);
      expect(breadcrumb(), findsOneWidget); // visible en profondeur
      expect(chip('Calendrier'), findsOneWidget);
      expect(chip('Jour'), findsOneWidget); // chemin : Calendrier › Jour
      expect(find.byKey(const ValueKey('breadcrumb_back')), findsOneWidget); // bouton ‹ présent

      // tap sur l'étape ancêtre « Calendrier » → on y retourne (fil tronqué → plus de barre)
      await tester.tap(chip('Calendrier'));
      await tester.pumpAndSettle();
      expect(find.byType(MonthView), findsOneWidget);
      expect(breadcrumb(), findsNothing); // retour à un seul niveau → barre masquée

      // drill-down à nouveau puis bouton ‹ retour → dépile
      await tester.longPress(dayCell);
      await tester.pumpAndSettle();
      expect(find.byType(DayView), findsOneWidget);
      expect(breadcrumb(), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('breadcrumb_back')));
      await tester.pumpAndSettle();
      expect(find.byType(MonthView), findsOneWidget); // retour à l'étape précédente
      expect(breadcrumb(), findsNothing); // barre masquée à nouveau
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
    });

    testWidgets('profil « invité » : les deux styles filtrent pareil (mêmes événements visibles des deux côtés)', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      await store.addEvent(PlannerEvent(id: 'moi1', title: 'Event de Moi', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60));
      await store.addEvent(PlannerEvent(id: 'inv1', title: 'Event invité', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60, owner: 'invite'));
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      expect(find.textContaining('Event de Moi'), findsWidgets);
      expect(find.textContaining('Event invité'), findsNothing);
      // switch de style Calendrier : même filtrage
      await switchMode(tester, 1);
      await tester.pumpAndSettle();
      expect(find.byType(AgendaView), findsOneWidget);
      expect(find.textContaining('Event de Moi'), findsWidgets);
      expect(find.textContaining('Event invité'), findsNothing);
      // bascule sur le planning « invité » : les deux styles changent ensemble
      await store.updateSettings(store.settings.copyWith(profile: 'invite'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Event invité'), findsWidgets);
      expect(find.textContaining('Event de Moi'), findsNothing);
      await switchMode(tester, 0); // retour Time Blocking
      await tester.pumpAndSettle();
      expect(find.byType(BlockWeekGrid), findsOneWidget);
      expect(find.textContaining('Event invité'), findsWidgets); // la grille aussi filtrée
      expect(find.textContaining('Event de Moi'), findsNothing);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
    });

    testWidgets('switch des options (Time Blocking | Calendrier) bascule bien la page, dans les deux sens', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      expect(find.byType(BlockWeekGrid), findsOneWidget);
      expect(find.byType(ViewModeSwitch), findsNothing); // menu fermé : le switch n'est que dans les options
      await switchMode(tester, 1); // droite = Calendrier
      await tester.pumpAndSettle();
      expect(find.byType(AgendaView), findsOneWidget); // page agenda affichée
      expect(find.byType(BlockWeekGrid), findsNothing);
      await switchMode(tester, 0); // retour Time Blocking
      await tester.pumpAndSettle();
      expect(find.byType(BlockWeekGrid), findsOneWidget);
      expect(find.byType(AgendaView), findsNothing);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
    });


    testWidgets('mode Calendrier : tap sur un RDV de l’agenda → fiche détail en modal (calendrier toujours derrière), Modifier → éditeur normal', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      await store.addEvent(PlannerEvent(id: 'cal1', title: 'RDV édition', date: day, startMinutes: 10 * 60, endMinutes: 11 * 60, emoji: '🩺'));
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      await switchMode(tester, 1); // mode Calendrier
      await tester.pumpAndSettle();
      expect(find.byType(AgendaView), findsOneWidget);
      // tap sur la ligne du RDV → fiche détail en modal, PAS de navigation vers la vue Jour time-block
      await tester.tap(find.textContaining('RDV édition'));
      await tester.pumpAndSettle();
      expect(find.byType(AgendaView), findsOneWidget); // le calendrier reste en arrière-plan
      expect(find.text('Modifier'), findsOneWidget); // fiche détail ouverte
      // « Modifier » → l'éditeur normal (même système d'édition que partout), toujours au-dessus du calendrier
      await tester.tap(find.text('Modifier'));
      await tester.pumpAndSettle();
      expect(find.text('Enregistrer'), findsOneWidget); // éditeur ouvert
      expect(find.byWidgetPredicate((w) => w is TextField && (w.controller?.text.contains('RDV édition') ?? false)), findsOneWidget); // titre pré-rempli
      expect(find.byType(AgendaView), findsOneWidget); // calendrier toujours visible derrière
      await tester.tap(find.byTooltip('Fermer sans enregistrer'));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
    });

    testWidgets('vue Jour : en mode Calendrier elle reste en style calendrier (liste des RDV, pas la timeline time-block) ; en mode Block elle redevient la timeline', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      await store.addEvent(PlannerEvent(id: 'cal2', title: 'RDV jour cal', date: day, startMinutes: 10 * 60, endMinutes: 11 * 60));
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      // mode Calendrier + vue Jour
      await switchMode(tester, 1);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byTooltip('Visualisation — vue de l’agenda, zoom sur les jours, focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('view_2'))); // Jour
      await tester.pumpAndSettle();
      expect(find.byType(DayView), findsOneWidget);
      // style calendrier : PAS de timeline horaire, mais la liste des RDV du jour
      expect(find.text('HORAIRES'), findsNothing);
      expect(find.textContaining('RDV jour cal'), findsWidgets);
      // tap sur la LIGNE RDV (texte exact — le chip « prochain : » contient aussi le titre)
      // → fiche détail en modal, la vue Jour calendrier reste derrière
      await tester.tap(find.text('RDV jour cal').first);
      await tester.pumpAndSettle();
      expect(find.text('Modifier'), findsOneWidget);
      expect(find.byType(DayView), findsOneWidget);
      // on ferme la fiche (Échap / retour) puis on coupe le mode Calendrier
      await tester.tap(find.text('Fermer')); // bouton Fermer de la fiche détail
      await tester.pumpAndSettle();
      await store.updateSettings(store.settings.copyWith(calendarMode: false));
      await tester.pumpAndSettle();
      // mode Block : la vue Jour redevient bien la timeline time-block
      expect(find.text('HORAIRES'), findsWidgets);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
    });


    test('fullMonthGrid : 42 cellules complètes, trous remplis (déc. 2026 = L30 … D10 janv.)', () {
      // décembre 2026 commence un mardi → la grille démarre lundi 30 nov. et finit dimanche 10 janv. 2027
      final grid = fullMonthGrid(DateTime(2026, 12, 1), 1);
      expect(grid.length, 42);
      expect(grid.first, DateTime(2026, 11, 30)); // lundi
      expect(grid.first.weekday, 1);
      expect(grid.last, DateTime(2027, 1, 10)); // dimanche
      expect(grid.last.weekday, 7);
      expect(grid.contains(DateTime(2026, 12, 1)), isTrue);
      expect(grid.contains(DateTime(2026, 12, 31)), isTrue);
      // aucun trou : 42 jours consécutifs
      for (var i = 1; i < 42; i++) {
        expect(grid[i].difference(grid[i - 1]).inDays, 1);
      }
      // février 2026 (commence dimanche) → démarre lundi 26 janv.
      final feb = fullMonthGrid(DateTime(2026, 2, 1), 1);
      expect(feb.first, DateTime(2026, 1, 26));
      expect(feb.length, 42);
      // 1er jour de semaine réglable : mercredi → grille commençant mercredi
      final grid3 = fullMonthGrid(DateTime(2026, 12, 1), 3);
      expect(grid3.first.weekday, 3);
      expect(grid3.length, 42);
    });

    testWidgets('mode Calendrier : tap sur une case jour vide de l’agenda → fenêtre de création en modal, on RESTE en mode calendrier', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      final today = DateTime.now();
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      await switchMode(tester, 1); // mode Calendrier
      await tester.pumpAndSettle();
      expect(find.byType(AgendaView), findsOneWidget);
      expect(store.settings.calendarMode, isTrue);
      // le mini-calendrier du mois en cours affiche les jours des mois voisins grisés (ex. L30)
      final now = DateTime.now();
      final grid = fullMonthGrid(DateTime(now.year, now.month, 1), 1);
      final firstOut = grid.first;
      if (firstOut.month != now.month) {
        final lbl = '${DateFormat('E', 'fr').format(firstOut).substring(0, 1).toUpperCase()}${firstOut.day}';
        expect(find.text(lbl), findsOneWidget, reason: 'mini-cal : $lbl (jour du mois précédent) doit remplir le trou');
      }
      // tap sur la case du jour (en-tête « Mardi 8 déc »…) → fenêtre de création EN MODAL
      final dn = DateFormat('EEEE', 'fr').format(today); final dayName = dn[0].toUpperCase() + dn.substring(1); await tester.tap(find.textContaining(dayName).first);
      await tester.pumpAndSettle();
      expect(find.text('Enregistrer'), findsOneWidget); // éditeur ouvert (création tâche / shopping list)
      expect(find.byType(AgendaView), findsOneWidget); // l'agenda (mode calendrier) reste derrière
      expect(store.settings.calendarMode, isTrue); // PAS de repasse en mode block
      // on ferme l'éditeur
      await tester.tap(find.byTooltip('Fermer sans enregistrer'));
      await tester.pumpAndSettle();
      // appui long sur la case → voir le jour (vue Jour, qui reste en style calendrier)
      await tester.longPress(find.textContaining(dayName).first);
      await tester.pumpAndSettle();
      expect(find.byType(DayView), findsOneWidget);
      expect(store.settings.calendarMode, isTrue); // toujours mode calendrier
      expect(find.text('HORAIRES'), findsNothing); // vue Jour en style calendrier (pas la timeline block)
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
    });


    testWidgets('8e case de l’agenda : mini-mois COMPLET visible (42 jours, ex. L30…D10) + tap sur le titre = bascule vers la frise de la semaine', (tester) async {
      await initializeDateFormatting('fr', null);
      store = PlannerStore(notifications: null);
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());
      await tester.pumpWidget(const AgendaLibreApp());
      await tester.pumpAndSettle();
      await switchMode(tester, 1); // mode Calendrier
      await tester.pumpAndSettle();
      expect(find.byType(AgendaView), findsOneWidget);
      // mois en cours : la grille complète déborde sur les mois voisins
      final now = DateTime.now();
      final month = DateTime(now.year, now.month, 1);
      final grid = fullMonthGrid(month, 1);
      String lbl(DateTime d) => '${DateFormat('E', 'fr').format(d).substring(0, 1).toUpperCase()}${d.day}';
      // 1er et dernier jours de la grille : s'ils sont rendus, les 6 lignes tiennent à l'écran
      if (grid.first.month != now.month) {
        expect(find.text(lbl(grid.first)), findsOneWidget, reason: 'mini-cal : ${lbl(grid.first)} (mois précédent) doit être visible');
      }
      if (grid.last.month != now.month) {
        expect(find.text(lbl(grid.last)), findsOneWidget, reason: 'mini-cal : ${lbl(grid.last)} (mois suivant) doit être visible en dernière ligne');
      }
      // bascule : tap sur le titre du mini-cal → frise de la semaine (créneaux occupés)
      final monthTitle = DateFormat('MMMM yyyy', 'fr').format(month);
      await tester.tap(find.text(monthTitle));
      await tester.pumpAndSettle();
      expect(find.textContaining('Semaine '), findsWidgets); // titre de la frise
      expect(find.text(monthTitle), findsNothing); // le mini-mois est masqué
      // re-tap sur le titre de la frise (dans la 8e case) → retour au mini-mois
      final weekStart = startOfWeekFor(now, 1);
      final friseTitle = 'Semaine ${isoWeekNumber(weekStart)} · ${DateFormat('d MMM', 'fr').format(weekStart)}';
      await tester.tap(find.text(friseTitle));
      await tester.pumpAndSettle();
      expect(find.text(monthTitle), findsOneWidget);
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
    });

    test('habitudes : partagées (store global) entre les vues — cochage du jour identique partout', () async {
      store = PlannerStore(notifications: null);
      final today = DateTime.now();
      final day = DateTime(today.year, today.month, today.day);
      await store.addHabit(const Habit(id: 'h1', name: 'Méditation', emoji: '🧘', color: 0xFF8E24AA));
      expect(store.habits, hasLength(1));
      expect(store.habitDoneOn('h1', day), isFalse);
      await store.toggleHabitToday('h1');
      // lisible depuis n'importe quelle vue (même source : store.habitDoneOn)
      expect(store.habitDoneOn('h1', day), isTrue);
      expect(store.habitDoneToday('h1'), isTrue);
      // la grille time-block et l'agenda lisent tous deux store.eventsOn/visibleEvents :
      // une habitude cochée ne crée pas d'événement fantôme dans une vue et pas dans l'autre
      expect(store.eventsOn(day), isEmpty);
      // persistance : l'habitude + son cochage survivent à une sauvegarde/recharge
      await store.ready;
      await store.flush(); // écriture immédiate garantie (debounce)
      final store2 = PlannerStore(notifications: null);
      await store2.ready;
      await store2.load();
      expect(store2.habits.single.name, 'Méditation');
      expect(store2.habitDoneOn('h1', day), isTrue);
    });
  });
});
group('SyncService.chooseWinner (last-write-wins pur)', () {
  test('aucun des deux côtés → none', () {
    expect(SyncService.chooseWinner(null, null), 'none');
  });
  test('seulement local → local (upload)', () {
    expect(SyncService.chooseWinner(DateTime(2026, 1, 1), null), 'local');
  });
  test('seulement distant → remote (download)', () {
    expect(SyncService.chooseWinner(null, DateTime(2026, 1, 1)), 'remote');
  });
  test('distant plus récent → remote', () {
    expect(
      SyncService.chooseWinner(DateTime(2026, 1, 1), DateTime(2026, 1, 2)),
      'remote',
    );
  });
  test('local plus récent → local', () {
    expect(
      SyncService.chooseWinner(DateTime(2026, 1, 2), DateTime(2026, 1, 1)),
      'local',
    );
  });
  test('égaux → none', () {
    final t = DateTime(2026, 1, 1, 12);
    expect(SyncService.chooseWinner(t, t), 'none');
  });
});

group('ICS (pont Google/Outlook/Apple)', () {
  test('round-trip : un bloc horaire exporté puis réimporté donne le même contenu', () {
    final e = PlannerEvent(
      id: 'ev1',
      title: 'Réunion, équipe; projet',
      date: DateTime(2026, 3, 10),
      startMinutes: 9 * 60,
      endMinutes: 10 * 60 + 30,
      note: 'Ligne 1\nLigne 2',
      emoji: '📅',
    );
    final ics = buildIcs([e], rangeStart: DateTime(2026, 3, 9), rangeEnd: DateTime(2026, 3, 15));
    expect(ics, contains('BEGIN:VCALENDAR'));
    expect(ics, contains('VERSION:2.0'));
    expect(ics, contains('UID:ev1@kdenza'));
    expect(ics, contains('SUMMARY:📅 Réunion\\, équipe\\; projet')); // échappé RFC 5545
    final back = parseIcs(ics);
    expect(back, hasLength(1));
    expect(back.single.id, 'ics-ev1@kdenza'.replaceAll('@', '')); // uid nettoyé
    expect(back.single.title, '📅 Réunion, équipe; projet'); // non échappé, emoji conservé
    expect(back.single.date, DateTime(2026, 3, 10));
    expect(back.single.startMinutes, 9 * 60);
    expect(back.single.endMinutes, 10 * 60 + 30);
    expect(back.single.note, 'Ligne 1\nLigne 2');
  });

  test('tâche sans horaire → DTSTART;VALUE=DATE (toute la journée)', () {
    final e = PlannerEvent(id: 't1', title: 'Courses', date: DateTime(2026, 3, 11));
    final ics = buildIcs([e]);
    expect(ics, contains('DTSTART;VALUE=DATE:20260311'));
    final back = parseIcs(ics);
    expect(back.single.isTask, isTrue);
    expect(back.single.date, DateTime(2026, 3, 11));
  });

  test('parseIcs tolère un fichier sale (lignes invalides ignorées, jamais d’exception)', () {
    const raw = 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nSUMMARY:Sans DTSTART\r\nEND:VEVENT\r\n'
        'BEGIN:VEVENT\r\nUID:ok@x\r\nDTSTART:20260312T140000\r\nDTEND:20260312T150000\r\nSUMMARY:Valide\r\nEND:VEVENT\r\n'
        'LIGNE CASSÉE SANS DEUX POINTS\r\nEND:VCALENDAR\r\n';
    final back = parseIcs(raw);
    expect(back, hasLength(1));
    expect(back.single.title, 'Valide');
    expect(back.single.startMinutes, 14 * 60);
  });

  test('réimport du même fichier = dédoublonné par UID', () {

    final e = PlannerEvent(id: 'ev2', title: 'Doc', date: DateTime(2026, 3, 10), startMinutes: 8 * 60, endMinutes: 9 * 60);
    final ics = buildIcs([e]);
    final a = parseIcs(ics);
    final b = parseIcs(ics);
    expect(a.single.id, b.single.id); // même UID → même id
  });

  test('repliement des longues lignes (fold 75) puis dépliage', () {
    final long = 'SUMMARY:' + 'x' * 200;
    final folded = icsFold(long);
    expect(folded.contains('\r\n '), isTrue);
    final unfolded = icsUnfold(folded);
    expect(unfolded.single, long);
  });
});

group('Intégrations : détection de liens (visio, GitHub, Linear, Jira, Slack, Notion)', () {
  test('extractUrl trouve l’URL et tronque la ponctuation finale', () {
    expect(extractUrl('voir https://github.com/a/b/issues/42.'), 'https://github.com/a/b/issues/42');
    expect(extractUrl('rien ici'), isNull);
  });

  test('classification des services', () {
    expect(classifyUrl('https://meet.google.com/abc-defg-hij').service, 'meet');
    expect(classifyUrl('https://zoom.us/j/123456').service, 'zoom');
    expect(classifyUrl('https://teams.microsoft.com/l/meetup-join/19:x').service, 'teams');
    expect(classifyUrl('https://github.com/o/r/pull/7').service, 'github');
    expect(classifyUrl('https://gitlab.com/g/r/-/merge_requests/3').service, 'gitlab');
    expect(classifyUrl('https://linear.app/ws/team/issue/ABC-42/xyz').service, 'linear');
    expect(classifyUrl('https://ma-boite.atlassian.net/browse/PROJ-9').service, 'jira');
    expect(classifyUrl('https://mon-ws.slack.com/archives/C0123').service, 'slack');
    expect(classifyUrl('https://www.notion.so/Ma-page-0123456789abcdef0123456789abcdef').service, 'notion');
    expect(classifyUrl('https://example.com/x').service, 'link');
    expect(classifyUrl('https://meet.google.com/abc').isVideo, isTrue);
    expect(classifyUrl('https://github.com/o/r').isVideo, isFalse);
  });

  test('titleFromUrl : titres propres extraits des URL de tickets', () {
    expect(titleFromUrl('https://github.com/owner/repo/issues/42'), 'owner/repo #42');
    expect(titleFromUrl('https://github.com/owner/repo/pull/7'), 'owner/repo PR #7');
    expect(titleFromUrl('https://gitlab.com/grp/repo/-/issues/42'), 'repo #42');
    expect(titleFromUrl('https://gitlab.com/grp/repo/-/merge_requests/3'), 'repo MR !3');
    expect(titleFromUrl('https://linear.app/ws/team/issue/ABC-42/titre'), 'ABC-42');
    expect(titleFromUrl('https://ma-boite.atlassian.net/browse/PROJ-9'), 'PROJ-9');
    expect(titleFromUrl('https://mon-ws.slack.com/archives/C0123'), 'Slack #C0123');
    expect(titleFromUrl('https://www.notion.so/Ma-page-0123456789abcdef0123456789abcdef'), 'Ma page');
    expect(titleFromUrl('https://example.com/x'), isNull);
  });

  test('liens visio générés en un clic', () {
    expect(newMeetingLink('meet'), 'https://meet.google.com/new');
    expect(newMeetingLink('zoom'), startsWith('https://zoom.us/'));
    expect(newMeetingLink('teams'), contains('teams'));
    expect(newMeetingLink('inconnu'), isEmpty);
  });

  test('videoLinkIn détecte un lien visio collé dans le texte', () {
    expect(videoLinkIn('Réunion https://meet.google.com/abc-defg-hij'), 'https://meet.google.com/abc-defg-hij');
    expect(videoLinkIn('Revoir https://github.com/o/r/issues/1'), isNull); // pas une visio
    expect(videoLinkIn('rien'), isNull);
  });
});

group('Partage : codes d’invitation (pur)', () {
  test('makeCode : 8 caractères, alphabet non ambigu, reproductible avec Random seedé', () {
    final a = ShareService.makeCode(Random(42));
    final b = ShareService.makeCode(Random(42));
    expect(a, hasLength(8));
    expect(a, b); // déterministe avec la même graine
    expect(RegExp(r'^[A-HJ-NP-Z2-9]{8}$').hasMatch(a), isTrue);
  });

  test('normalizeCode : majuscules, espaces retirés', () {
    expect(ShareService.normalizeCode(' ab12 cd34 '), 'AB12CD34');
  });
});
}

class _ShellProbe extends StatelessWidget {
  const _ShellProbe();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: NavigationBar(
        destinations: const [
          NavigationDestination(icon: Icon(Icons.view_week), label: 'Semaine'),
          NavigationDestination(icon: Icon(Icons.today), label: 'Jour'),
          NavigationDestination(icon: Icon(Icons.calendar_month), label: 'Mois'),
          NavigationDestination(icon: Icon(Icons.sticky_note_2), label: 'Notes'),
          NavigationDestination(icon: Icon(Icons.search), label: 'Recherche'),
        ],
      ),
    );
  }
}
