import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('bascule FR→EN : les textes de la vue semaine passent en anglais', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    List<String> texts() => tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    final fr = texts();
    // au moins un libellé français visible avant bascule
    expect(fr.where(enLiterals.containsKey).isNotEmpty, isTrue,
        reason: 'des libellés FR doivent être présents avant bascule');

    await tester.scrollUntilVisible(find.byKey(const ValueKey('lang_button')), 60, scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('lang_button')), warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    final en = texts();
    final enVals = enLiterals.values.toSet();
    final renderedEn = en.where(enVals.contains).length;
    // un texte est « resté en FR » seulement si sa traduction EN existe ET diffère du texte rendu
    // (ex. « Time Blocking » a la même traduction EN : ce n'est pas un oubli)
    final stillFr = en.where((s) => enLiterals.containsKey(s) && enLiterals[s] != s).length;
    // la majorité des libellés traduits doivent être rendus en anglais
    debugPrint('EN rendus: ${en.where(enVals.contains).toList()}');
    debugPrint('FR restants: ${en.where(enLiterals.containsKey).toList()}');
    // vue semaine par défaut : peu de libellés littéraux (jours/heures sont générés),
    // mais ceux qui existent doivent être en anglais et aucun ne doit rester en FR
    expect(renderedEn, greaterThanOrEqualTo(3),
        reason: 'trop peu de textes anglais rendus après bascule (EN=$renderedEn)');
    expect(stillFr, 0,
        reason: 'textes français non traduits après bascule : ${en.where((s) => enLiterals.containsKey(s) && enLiterals[s] != s).toList()}');
    expect(gLocale, 'en');
    // les noms de jours passent en anglais (DateFormat avec gLocale)
    final enDays = en.where((s) => RegExp(r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun)', caseSensitive: false).hasMatch(s)).toList();
    debugPrint('Jours EN rendus: $enDays');
    expect(enDays, isNotEmpty, reason: 'aucun nom de jour anglais rendu après bascule');
    expect(tester.takeException(), isNull);
  });
}
