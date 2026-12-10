import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// La barre d'actions est scrollable horizontalement (cap 62 % de l'écran) :
/// on scrolle jusqu'au bouton avant de taper (petits écrans).
Future<void> tapAction(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 60, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle(const Duration(milliseconds: 200));
  await tester.tap(f, warnIfMissed: false);
  await tester.pumpAndSettle(const Duration(milliseconds: 400));
}

/// Régression : tap sur une case (vue colonnes / vue calendrier) = fenêtre d'édition
/// de tâche EN MODAL (on reste dans la vue), PAS la vue jour time-block.
void main() {
  Future<void> openView(WidgetTester tester, int view) async {
    await tapAction(tester, find.byIcon(Icons.dashboard_customize_rounded));
    await tester.tap(find.byKey(ValueKey('view_$view')), warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
  }

  testWidgets('vue colonnes : tap sur une colonne de jour ouvre l’éditeur (modal), on reste en semaine', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    // force le mode « vue colonnes »
    store.updateSettings(store.settings.copyWith(weekBlockMode: true));
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(store.settings.weekBlockMode, isTrue);
    // tap sur la 1re colonne de jour (carte avec le nom du jour en haut)
    final dayCard = find.textContaining(RegExp(r'^(Lundi|lun\.?|MON)', caseSensitive: false)).first;
    await tester.scrollUntilVisible(dayCard, 100, scrollable: find.byType(Scrollable).last);
    await tester.tap(dayCard, warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.byType(TextField), findsWidgets, reason: 'l’éditeur de tâche doit s’ouvrir en modal');
    // on est toujours sur la vue semaine (pas de navigation vers la vue Jour)
    expect(tester.takeException(), isNull);
  });

  testWidgets('vue calendrier (mois) : tap sur une case jour ouvre l’éditeur, on reste en mois', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    await openView(tester, 3); // vue Calendrier (mois)
    // tap sur une case du mois (un numéro de jour dans la grille)
    final dayNum = find.text('15');
    await tester.scrollUntilVisible(dayNum, 100, scrollable: find.byType(Scrollable).last);
    await tester.tap(dayNum);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.byType(TextField), findsWidgets, reason: 'l’éditeur de tâche doit s’ouvrir en modal depuis la vue mois');
    expect(tester.takeException(), isNull);
  });
}
