import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/safe.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/views/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TEST SPÉCIAL « sécurité du switch » : la bascule Time Blocking ⇄ Calendrier
/// ne doit JAMAIS laisser fuir une exception (pattern 4 blocs + Safe.run + logs),
/// même si le callback ou le son plante.
void main() {
  testWidgets('ViewModeSwitch isolé : onMode qui THROW -> aucune exception ne fuit, le widget tient', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    var appels = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: ViewModeSwitch(
            mode: 0,
            onMode: (m) {
              appels++;
              throw Exception('boom simulé dans onMode');
            },
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    // tap sur le track : le callback throw, mais Safe.run absorbe -> pas d'exception
    await tester.tap(find.byKey(const ValueKey('switch_track')));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(appels, 1, reason: 'le callback a bien été appelé');
    expect(tester.takeException(), isNull, reason: 'aucune exception ne doit fuir du tap');
    // tap sur le côté Calendrier : idem
    await tester.tap(find.byKey(const ValueKey('viewmode_1')));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(appels, 2);
    expect(tester.takeException(), isNull);
  });

  test('Safe.run absorbe une exception (et logue) sans la propager', () {
    var attrape = false;
    Safe.run('test-boom', () {
      attrape = true;
      throw StateError('boom');
    });
    expect(attrape, isTrue);
    // si on arrive ici, aucune exception n'a fuité
  });

  testWidgets('app complète : bascule du switch dans les options, 2 allers-retours, 0 exception', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    for (var i = 0; i < 2; i++) {
      // droite = Calendrier
      await tester.scrollUntilVisible(find.byIcon(Icons.settings), 60, scrollable: find.byType(Scrollable).first);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byIcon(Icons.settings));
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('viewmode_1')));
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(store.settings.acalendarMode, isTrue, reason: 'aller $i -> Calendrier');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      // gauche = Time Blocking
      await tester.tap(find.byIcon(Icons.settings));
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('viewmode_0')));
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(store.settings.acalendarMode, isFalse, reason: 'retour $i -> Time Blocking');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
    }
    expect(tester.takeException(), isNull, reason: 'aucune exception sur 2 allers-retours du switch');
  });
}
