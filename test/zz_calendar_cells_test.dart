import 'package:agenda_libre/main.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/i18n.dart';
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

void main() {
  for (final size in [const Size(360, 740), const Size(1280, 800)]) {
    testWidgets('vue calendrier ${size.width.toInt()}x${size.height.toInt()} : les 8 cases ont largeur ET hauteur identiques', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());
    await tester.pumpWidget(const AgendaLibreApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    // passe en vue Calendrier via le switch de la barre du haut
    await switchMode(tester, 1);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    // grandes cases = InkWell de hauteur > 100 (les petites = cases du mini-cal)
    final rects = <Rect>[];
    for (final w in tester.widgetList<InkWell>(find.byType(InkWell))) {
      try {
        final r = tester.getRect(find.byWidget(w));
        if (r.height > 100) rects.add(r);
      } catch (_) {}
    }
    rects.sort((a, b) { final c = a.top.compareTo(b.top); return c != 0 ? c : a.left.compareTo(b.left); });
    debugPrint('nb grandes cases: ${rects.length}');
    for (final r in rects) { debugPrint('case w=${r.width.toStringAsFixed(1)} h=${r.height.toStringAsFixed(1)}'); }
    expect(rects.length, 8, reason: '8 cases attendues (7 jours + mini-cal)');
    final ws = rects.map((r) => r.width).toSet();
    final hs = rects.map((r) => r.height).toSet();
    expect(ws.length, 1, reason: 'largeurs inégales: $ws');
    expect(hs.length, 1, reason: 'hauteurs inégales: $hs');
    expect(tester.takeException(), isNull);
    });
  }
}
