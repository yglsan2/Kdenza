import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/views/agenda_view.dart';
import 'package:agenda_libre/views/block_week_view.dart';
import 'package:agenda_libre/views/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

    // un seul switch visible (menu fermé) : celui de la barre du haut
    expect(find.byType(ViewModeSwitch), findsOneWidget);
    expect(find.byType(BlockWeekGrid), findsOneWidget);

    // droite = Calendrier -> acalendarMode ON, vue agenda (index 1)
    await tester.tap(find.byKey(const ValueKey('viewmode_1')));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(store.settings.acalendarMode, isTrue, reason: 'droite = Calendrier -> acalendarMode ON');
    expect(find.byType(AgendaView), findsOneWidget);

    // gauche = Time Blocking -> acalendarMode OFF, weekBlockMode ON, grille blocs
    await tester.tap(find.byKey(const ValueKey('viewmode_0')));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(store.settings.weekBlockMode, isTrue, reason: 'gauche = Time Blocking -> weekBlockMode ON (blocs)');
    expect(store.settings.acalendarMode, isFalse);
    expect(find.byType(BlockWeekGrid), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  test('traductions EN du switch présentes', () {
    gLocale = 'en';
    expect(T('Calendrier'), 'Calendar');
    expect(enLiterals.containsKey('Time Blocking'), isTrue);
  });
}
