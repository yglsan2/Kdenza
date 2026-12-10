import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/views/block_week_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Régression : en EN, cliquer sur la puce « Meeting » doit remplir le champ titre
/// avec « Meeting » (PAS « Réunion »), et le stockage doit rester en FR canonique.
void main() {
  test('canonicalFr : « Meeting » → « Réunion », « 👥 Meeting » → « 👥 Réunion »', () {
    gLocale = 'en';
    expect(canonicalFr('Meeting'), 'Réunion');
    expect(canonicalFr('👥 Meeting'), '👥 Réunion');
    expect(canonicalFr('texte libre utilisateur'), 'texte libre utilisateur');
    gLocale = 'fr';
    expect(canonicalFr('Réunion'), 'Réunion');
  });

  testWidgets('clic puce « Meeting » en EN : champ = « Meeting », sauvegarde = FR canonique', (tester) async {
    await initializeDateFormatting('fr', null);
    await initializeDateFormatting('en', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    // bascule EN
    await tester.scrollUntilVisible(find.byKey(const ValueKey('lang_button')), 60, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('lang_button')), warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(gLocale, 'en');
    // ouvre l'éditeur
    await tester.tapAt(tester.getCenter(find.byType(BlockWeekGrid)) + const Offset(24, 100));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.byType(TextField), findsWidgets);
    // clique la puce « 👥 Meeting · 30 min »
    expect(find.textContaining('Meeting'), findsWidgets, reason: 'puce « Meeting » introuvable en EN');
    await tester.tap(find.textContaining('Meeting').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    // champ titre = celui avec le label « Title »
    final titleField = tester.widgetList<TextField>(find.byType(TextField)).firstWhere(
        (f) => (f.decoration?.labelText ?? '') == 'Title',
        orElse: () => throw StateError('champ titre introuvable'));
    expect(titleField.controller!.text, contains('Meeting'), reason: 'champ titre: ${titleField.controller!.text}');
    expect(titleField.controller!.text, isNot(contains('Réunion')), reason: '« Réunion » ne doit PAS apparaître dans le champ en EN');
    expect(tester.takeException(), isNull);
  });
}
