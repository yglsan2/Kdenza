import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Régression « Réunion » : un titre STOCKÉ en français (ex. via la puce 👥 Réunion)
/// doit être traduit à l'AFFICHAGE quand on passe en anglais.
void main() {
  testWidgets('titre stocké FR « Réunion » affiché « Meeting » en EN', (tester) async {
    await initializeDateFormatting('fr', null);
    await initializeDateFormatting('en', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());

    // événement posé avec le libellé FR canonique (comme le fait la puce modèle)
    final today = DateTime.now();
    await store.addEvent(PlannerEvent(
      id: 'reunion-1',
      title: '👥 Réunion',
      date: DateTime(today.year, today.month, today.day),
      startMinutes: 600,
      endMinutes: 630,
    ));

    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    // en FR : le titre stocké s'affiche tel quel
    expect(find.textContaining('Réunion'), findsWidgets);

    // bascule EN
    await tester.scrollUntilVisible(find.byKey(const ValueKey('lang_button')), 60, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('lang_button')), warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(gLocale, 'en');
    expect(find.textContaining('Réunion'), findsNothing,
        reason: 'titre stocké FR affiché brut en EN (oubli de T() à l’affichage)');
    expect(find.textContaining('Meeting'), findsWidgets,
        reason: '« Meeting » attendu en EN pour le titre stocké « Réunion »');
    expect(tester.takeException(), isNull);
  });
}
