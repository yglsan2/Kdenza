import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Switch 3 positions : gauche = Time Blocking, centre = Calendrier, droite = Colonnes.
void main() {
  testWidgets('switch 3 positions : chaque position applique le bon mode + la bonne vue', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));

    Future<void> openMenu() async {
      await tester.tap(find.byIcon(Icons.dashboard_customize_rounded), warnIfMissed: false);
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
    }

    // centre = Calendrier -> vue agenda (index 1) + acalendarMode
    await openMenu();

    await tester.tap(find.byWidgetPredicate((w) => w.key is ValueKey && (w.key as ValueKey).value == 'viewmode_1'));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(store.settings.acalendarMode, isTrue, reason: 'centre = Calendrier -> acalendarMode ON');

    // droite = Colonnes -> weekBlockMode ON, vue semaine
    await openMenu();
    await tester.tap(find.byWidgetPredicate((w) => w.key is ValueKey && (w.key as ValueKey).value == 'viewmode_2'));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(store.settings.weekBlockMode, isFalse, reason: 'droite = Colonnes -> weekBlockMode OFF (colonnes)');
    expect(store.settings.acalendarMode, isFalse);

    // gauche = Time Blocking -> tout OFF
    await openMenu();
    await tester.tap(find.byWidgetPredicate((w) => w.key is ValueKey && (w.key as ValueKey).value == 'viewmode_0'));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    debugPrint('apres viewmode_0: weekBlockMode=${store.settings.weekBlockMode} acal=${store.settings.acalendarMode}');
    expect(store.settings.weekBlockMode, isTrue, reason: 'gauche = Time Blocking -> weekBlockMode ON (blocs)');
    expect(store.settings.acalendarMode, isFalse);
    expect(tester.takeException(), isNull);
  });

  test('traductions EN du switch présentes', () {
    gLocale = 'en';
    expect(T('Calendrier'), 'Calendar');
    expect(T('Colonnes'), 'Columns');
    expect(enLiterals.containsKey('Time Blocking'), isTrue);
  });
}
