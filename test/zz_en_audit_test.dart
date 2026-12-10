import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/views/settings_view.dart';
import 'package:agenda_libre/views/block_week_view.dart';
import 'package:agenda_libre/views/widgets.dart' show Pressable;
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

/// La barre d'actions est scrollable horizontalement (cap 62 % de l'écran) :
/// on scrolle jusqu'au bouton avant de taper (petits écrans).
Future<void> tapAction(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 60, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle(const Duration(milliseconds: 200));
  await tester.tap(f, warnIfMissed: false);
  await tester.pumpAndSettle(const Duration(milliseconds: 400));
}

/// Audit EN : après bascule FR→EN, AUCUN texte affiché ne doit rester une clé FR
/// (toute chaîne encore en français = traduction manquante).
List<String> frRestants(WidgetTester tester) {
  final keys = enLiterals.keys.toSet();
  return tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? '')
      .where((s) => s.isNotEmpty && keys.contains(s) && enLiterals[s] != s) // traduction identique = OK
      .toSet()
      .toList();
}

/// En mode EN, aucun texte rendu ne doit contenir le mot « réunion » (sauf le nom
/// propre « La Réunion », nom de région à ne PAS traduire). attrape les libellés
/// oubliés même à l'intérieur de phrases plus longues.
List<String> reunionRestants(WidgetTester tester) {
  final re = RegExp(r'réunion', caseSensitive: false);
  return tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? '')
      .where((s) => re.hasMatch(s) && !s.contains('La Réunion'))
      .toSet()
      .toList();
}

/// En mode EN, aucun texte rendu ne doit contenir « RAS » (abbréviation FR de
/// « Rien à Signaler ») : elle doit être traduite (« NTR » en anglais).
List<String> rasRestants(WidgetTester tester) {
  final re = RegExp(r'\bRAS\b');
  return tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? '')
      .where((s) => re.hasMatch(s))
      .toSet()
      .toList();
}

void main() {
  testWidgets('audit EN complet : accueil + éditeur + sélecteur emoji + réglages', (tester) async {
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
    await tapAction(tester, find.byKey(const ValueKey('lang_button')));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(gLocale, 'en');
    expect(frRestants(tester), isEmpty,
        reason: 'accueil: textes FR non traduits: ${frRestants(tester)}');
    // gouttière d'heures en AM/PM en anglais (format auto), pas en 24 h
    final all = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').toList();
    final ampm = all.where((s) => RegExp(r'^\d{1,2}:\d{2} (AM|PM)$').hasMatch(s)).toList();
    debugPrint('Heures AM/PM rendues: $ampm');
    expect(ampm, isNotEmpty, reason: 'gouttière 24 h en mode EN (devrait être AM/PM)');
    // « Semaine 50 » -> « Week 50 » (jamais « Week w » : DateFormat('w') seul ne marche pas)
    final weekLabel = all.where((s) => RegExp(r'^(Week \d+|\d+(st|nd|rd|th) week)').hasMatch(s)).toList();
    debugPrint('Label semaine EN: $weekLabel');
    expect(weekLabel, isNotEmpty, reason: '« Week N » introuvable (bug DateFormat w ?)');

    // parcourt TOUTES les vues via le menu Visualisation en EN : 0 texte FR restant partout
    // (les clés view_$i n'existent que quand le menu popup est ouvert ; la vue « Agenda » (i=1)
    // n'est plus dans le menu : on y va via le switch de la barre du haut)
    Future<void> checkVue(String nom) async {
      final rest = frRestants(tester);
      expect(rest, isEmpty, reason: '$nom: textes FR non traduits: $rest');
      final reunions = reunionRestants(tester);
      expect(reunions, isEmpty, reason: '$nom: « réunion » non traduit: $reunions');
      final ras = rasRestants(tester);
      expect(ras, isEmpty, reason: '$nom: « RAS » non traduit: $ras');
      expect(tester.takeException(), isNull, reason: '$nom: exception');
    }
    // vue Agenda via le switch de la barre du haut
    await switchMode(tester, 1);
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    await checkVue('vue Agenda (switch)');
    await switchMode(tester, 0);
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    for (var i = 0; i < 7; i++) {
      if (i == 1) continue; // « Agenda » : atteinte via le switch (testé juste au-dessus)
      await tapAction(tester, find.byIcon(Icons.dashboard_customize_rounded));
      await tester.tap(find.byKey(ValueKey('view_$i')), warnIfMissed: false);
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      await checkVue('vue $i');
    }
    // retour à la vue semaine pour la suite
    await tapAction(tester, find.byIcon(Icons.dashboard_customize_rounded));
    await tester.tap(find.byKey(const ValueKey('view_0')), warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    // ouvre l'éditeur (tap sur une case de la grille)
    final grid = find.byType(BlockWeekGrid);
    await tester.tapAt(tester.getCenter(grid) + const Offset(24, 100));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull, reason: 'éditeur: exception à l’ouverture');
    expect(find.byType(TextField), findsWidgets, reason: 'éditeur non ouvert');
    final editorFr = frRestants(tester);
    expect(editorFr, isEmpty, reason: 'éditeur: textes FR non traduits: $editorFr');
    final editorReunions = reunionRestants(tester);
    expect(editorReunions, isEmpty, reason: 'éditeur: « réunion » non traduit: $editorReunions');
    final editorRas = rasRestants(tester);
    expect(editorRas, isEmpty, reason: 'éditeur: « RAS » non traduit: $editorRas');

    // ouvre le sélecteur d'emoji depuis l'éditeur : AUCUNE erreur, la feuille s'ouvre
    await tester.tap(find.byIcon(Icons.emoji_emotions_outlined), warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull, reason: 'sélecteur emoji: exception (bug _cat traduit)');
    expect(find.text('Choose an emoji'), findsWidgets, reason: 'sélecteur emoji non ouvert');
    // choisit le 1er emoji de la grille du sélecteur
    await tester.tap(find.byType(Pressable).first);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull, reason: 'sélecteur emoji: exception au choix');

    // ferme l'éditeur
    await tester.tap(find.byIcon(Icons.close).last, warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);

    // panneau réglages en EN
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsView())));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    final settingsFr = frRestants(tester);
    expect(settingsFr, isEmpty, reason: 'réglages: textes FR non traduits: $settingsFr');
    final settingsReunions = reunionRestants(tester);
    expect(settingsReunions, isEmpty, reason: 'réglages: « réunion » non traduit: $settingsReunions');
    final settingsRas = rasRestants(tester);
    expect(settingsRas, isEmpty, reason: 'réglages: « RAS » non traduit: $settingsRas');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Menus de la semaine EN : case vide = « NTR », jamais « RAS »', (tester) async {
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
    // bascule EN puis ouvre la vue Menus (semaine vide → toutes les cases = RAS)
    await tapAction(tester, find.byKey(const ValueKey('lang_button')));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    await tester.tap(find.byIcon(Icons.restaurant_menu), warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.text('NTR'), findsWidgets, reason: 'cases vides doivent afficher « NTR » en EN');
    expect(rasRestants(tester), isEmpty, reason: '« RAS » affiché en EN dans les menus: ${rasRestants(tester)}');
    // numéros de jour avec ordinal anglais : « 8th », « 9th »…
    final allTexts = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').toList();
    expect(allTexts.any((s) => RegExp(r'^\d{1,2}(st|nd|rd|th)$', caseSensitive: false).hasMatch(s)), isTrue,
        reason: 'pas de jour ordinal EN dans les menus: $allTexts');
    expect(tester.takeException(), isNull);
  });
}
