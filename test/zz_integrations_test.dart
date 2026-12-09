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
}
