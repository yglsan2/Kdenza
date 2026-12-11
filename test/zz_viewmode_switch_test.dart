import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/views/agenda_view.dart';
import 'package:agenda_libre/views/block_week_view.dart';
import 'package:agenda_libre/views/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Switch 2 positions de la BARRE DU HAUT (à côté du logo) :
/// gauche = Time Blocking, droite = Calendrier.
void main() {
  testWidgets('switch 2 positions : chaque position applique le bon mode + la bonne vue', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));

    // menu fermé : aucun switch visible (il n'existe que dans les options)
    expect(find.byType(ViewModeSwitch), findsNothing);
    expect(find.byType(BlockWeekGrid), findsOneWidget);
    // on ouvre les options (roue crantée) : le switch y est, UNE SEULE FOIS
    await tester.scrollUntilVisible(find.byIcon(Icons.settings), 60, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.byType(ViewModeSwitch), findsOneWidget, reason: 'le switch est dans les options, et nulle part ailleurs');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    // droite = Calendrier -> acalendarMode ON, vue agenda (index 1)
    await switchMode(tester, 1);
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(store.settings.acalendarMode, isTrue, reason: 'droite = Calendrier -> acalendarMode ON');
    expect(find.byType(AgendaView), findsOneWidget);

    // gauche = Time Blocking -> acalendarMode OFF, weekBlockMode ON, grille blocs
    await switchMode(tester, 0);
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(store.settings.weekBlockMode, isTrue, reason: 'gauche = Time Blocking -> weekBlockMode ON (blocs)');
    expect(store.settings.acalendarMode, isFalse);
    expect(find.byType(BlockWeekGrid), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets('tap sur le track du toggle : bascule + animation pilotée (pas de blocage)', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    // ouvre les options
    await tester.scrollUntilVisible(find.byIcon(Icons.settings), 60, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(store.settings.acalendarMode, isFalse, reason: 'par défaut = Time Blocking (gauche)');
    // tap sur le track -> Calendrier
    await tester.tap(find.byKey(const ValueKey('switch_track')));
    await tester.pump(const Duration(milliseconds: 100)); // milieu d'animation : une frame est prévue
    expect(tester.binding.hasScheduledFrame, isTrue, reason: "l'animation du pouce doit être en cours");
    // le menu est OUVERT : le widget switch doit déjà refléter le nouveau mode (ListenableBuilder)
    expect(tester.widget<ViewModeSwitch>(find.byType(ViewModeSwitch)).mode, 1,
        reason: 'le switch du menu ouvert doit suivre le réglage en direct');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(store.settings.acalendarMode, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    // rouvre et tap à nouveau -> retour Time Blocking
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('switch_track')));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(store.settings.acalendarMode, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('drag du pouce (glisser) : gauche->droite bascule en Calendrier, droite->gauche revient', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    // ouvre les options
    await tester.scrollUntilVisible(find.byIcon(Icons.settings), 60, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(store.settings.acalendarMode, isFalse);
    // GLISSER le pouce vers la droite -> Calendrier
    await tester.drag(find.byKey(const ValueKey('switch_track')), const Offset(300, 0));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(store.settings.acalendarMode, isTrue, reason: 'drag gauche->droite = Calendrier');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    // rouvre et GLISSER vers la gauche -> Time Blocking
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.drag(find.byKey(const ValueKey('switch_track')), const Offset(-300, 0));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(store.settings.acalendarMode, isFalse, reason: 'drag droite->gauche = Time Blocking');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  test('traductions EN du switch présentes', () {
    gLocale = 'en';
    expect(T('Calendrier'), 'Calendar');
    expect(enLiterals.containsKey('Time Blocking'), isTrue);
  });
}
