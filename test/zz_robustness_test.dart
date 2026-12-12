import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/views/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tests de robustesse des fonctions touchées : pattern 4 blocs (try/catch/finally + logs)
/// sur le switch de style, le SwipePager, handleSlotTap (suppression 🗑) et updateSettings (UI-first).
void main() {
  test('updateSettings notifie les listeners AVANT la persistance (UI-first, 0 latence)', () async {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    var notified = 0;
    store.addListener(() => notified++);
    final s = store.settings;
    // appel SANS await : la notification doit être synchrone (avant _save disque)
    final fut = store.updateSettings(s.copyWith(accentColor: 0xFF123456));
    expect(notified, greaterThanOrEqualTo(1), reason: 'notifyListeners() doit être appelé avant await _save()');
    expect(store.settings.accentColor, 0xFF123456);
    await fut; // la sauvegarde finit ensuite, sans bloquer l'UI
    expect(notified, greaterThanOrEqualTo(1)); // une 2e notif interne est possible, l'important est la 1re synchrone
  });

  testWidgets('SwipePager : swipe court mais net (>40 px) déclenche onSwipe, micro-glissement non', (tester) async {
    final calls = <int>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SwipePager(enabled: true, onSwipe: calls.add, child: Container(width: 300, height: 200, color: Colors.blue)),
    ))));
    // swipe gauche de 80 px -> SUIVANT (+1)
    final g1 = await tester.startGesture(const Offset(400, 300));
    await g1.moveBy(const Offset(-80, 0));
    await g1.up();
    await tester.pump();
    expect(calls, [1]);
    // swipe droite de 60 px -> PRÉCÉDENT (-1)
    final g2 = await tester.startGesture(const Offset(350, 300));
    await g2.moveBy(const Offset(60, 0));
    await g2.up();
    await tester.pump();
    expect(calls, [1, -1]);
    // micro-glissement de 10 px -> rien
    final g3 = await tester.startGesture(const Offset(400, 300));
    await g3.moveBy(const Offset(-10, 0));
    await g3.up();
    await tester.pump();
    expect(calls, [1, -1]);
  });

  testWidgets('ViewModeSwitch : tap bascule + onMode appelé ; drag du pouce puis relâché snappe et appelle onMode', (tester) async {
    var mode = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: StatefulBuilder(builder: (ctx, setSt) => ViewModeSwitch(
        mode: mode,
        onMode: (m) => setSt(() => mode = m),
      )),
    ))));
    // tap sur le track -> bascule 0 -> 1
    await tester.tap(find.byKey(const ValueKey('switch_track')));
    await tester.pumpAndSettle();
    expect(mode, 1);
    // drag du pouce vers la gauche puis relâché -> retour à 0
    final track = find.byKey(const ValueKey('switch_track'));
    final center = tester.getCenter(track);
    final g = await tester.startGesture(center);
    await g.moveBy(const Offset(-120, 0));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    expect(mode, 0, reason: 'un drag vers la gauche doit ramener le switch à Time Blocking');
  });

  testWidgets('handleSlotTap sur créneau occupé : fenêtre 🗑 avec Supprimer + confirmation -> bloc supprimé', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    await store.addEvent(PlannerEvent(id: 'occ1', title: 'Bloc existant', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60));
    var edited = 0, created = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (ctx) => Center(
      child: TextButton(
        onPressed: () => handleSlotTap(ctx, day: day, minutes: 9 * 60 + 15, snapMinutes: 15,
            onEditExisting: (_) => edited++, onCreateNew: () => created++),
        child: const Text('taper'),
      ),
    )))));
    await tester.tap(find.text('taper'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Créneau déjà occupé'), findsOneWidget);
    expect(find.text('Supprimer'), findsOneWidget, reason: 'le bouton Supprimer doit être présent');
    // tap Supprimer -> bulle de confirmation
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Voulez-vous vraiment supprimer'), findsOneWidget);
    // confirmation -> le bloc est supprimé
    await tester.tap(find.text('Supprimer').last);
    await tester.pumpAndSettle();
    expect(store.events.where((e) => e.id == 'occ1'), isEmpty, reason: 'le bloc doit être supprimé après confirmation');
    expect(edited, 0);
    expect(created, 0);
  });
}
