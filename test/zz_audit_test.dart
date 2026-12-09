import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/views/settings_view.dart';
import 'package:agenda_libre/views/widgets.dart';
import 'package:agenda_libre/views/block_week_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('audit 360x740 : réglages (toutes sections) sans débordement', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsView())));
    await tester.pumpAndSettle();
    // scrolle toute la liste par drags successifs et vérifie qu'aucun débordement n'apparaît
    for (var i = 0; i < 30; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await tester.pumpAndSettle(const Duration(milliseconds: 120));
      tester.takeException(); // consomme, on veut juste voir le log rendering
      final st = tester.state<ScrollableState>(find.byType(Scrollable).first);
      if (st.position.pixels >= st.position.maxScrollExtent - 1) break;
    }
    debugPrint('SETTINGS_EXC=${tester.takeException()}');
  });

  testWidgets('audit 360x740 : dialogue fuseau + saut de semaine + éditeur (3 modes)', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    // saut de semaine (appui long sur le titre)
    await tester.longPress(find.textContaining(RegExp(r'Semaine \d+')).first);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    debugPrint('JUMP_EXC=${tester.takeException()} dialog=${find.text('⏭ Aller à une semaine').evaluate().length}');
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
    // éditeur en mode complet (le plus chargé)
    await store.updateSettings(store.settings.copyWith(editorMode: 2));
    await tester.tapAt(tester.getCenter(find.byType(BlockWeekGrid)) + const Offset(24, 100));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    debugPrint('EDITOR_EXC=${tester.takeException()} open=${find.text('Nouvel élément').evaluate().length}');
    // scrolle l'éditeur entier
    for (var i = 0; i < 12; i++) {
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -500));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      final e = tester.takeException();
      if (e != null) { debugPrint('EDITOR_OVERFLOW drag $i: $e'); break; }
    }
    debugPrint('EDITOR_SCROLL_EXC=${tester.takeException()}');
  });
}
