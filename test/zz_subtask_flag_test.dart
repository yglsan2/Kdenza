import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/views/block_week_view.dart';
import 'package:agenda_libre/views/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('bouton + sous-tâche : champ vide -> ajoute « Nouvelle sous-tâche »', (tester) async {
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
    await tester.tapAt(tester.getCenter(find.byType(BlockWeekGrid)) + const Offset(24, 100));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.byType(TextField), findsWidgets);
    // champ sous-tâche vide + clic sur + (section possiblement sous la pli -> scroll)
    final plus = find.byIcon(Icons.add_circle_outline).last;
    await tester.scrollUntilVisible(plus, 120, scrollable: find.byType(Scrollable).last);
    await tester.tap(plus);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('Nouvelle sous-tâche'), findsWidgets,
        reason: 'le + doit ajouter une sous-tâche par défaut quand le champ est vide');
    expect(tester.takeException(), isNull);
  });

  testWidgets('copier le lien visio : bouton présent et ne plante pas', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    await tester.tapAt(tester.getCenter(find.byType(BlockWeekGrid)) + const Offset(24, 100));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    // pose un lien Meet (scroll si sous la pli)
    final meet = find.text('Meet');
    await tester.scrollUntilVisible(meet, 120, scrollable: find.byType(Scrollable).last);
    await tester.tap(meet);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('copy_visio_link')), findsWidgets,
        reason: 'bouton « Copier le lien » absent de la ligne visio');
    // mock presse-papiers pour le test
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      if (call.method == 'Clipboard.getData') return null;
      return null;
    });
    await tester.tap(find.byKey(const ValueKey('copy_visio_link')));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(copied, 'https://meet.google.com/new', reason: 'le lien copié devrait être le lien Meet généré');
    expect(tester.takeException(), isNull);
  });

  testWidgets('flagFor rend une image PNG (pas les lettres FR/GB de Windows)', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Row(children: [
      flagFor('fr', size: 19),
      flagFor('en', size: 19),
    ]))));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNWidgets(2), reason: 'les drapeaux doivent être des images PNG');
    expect(find.text('🇫🇷'), findsNothing);
  });
}
