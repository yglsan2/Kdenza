import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/views/block_week_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Glisser-déposer des blocs : la poignée haute (appui long) rend le bloc
/// draggable vers un autre jour ; la poignée basse redimensionne ; le geste
/// vertical sur le corps déplace dans la journée.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('xyz.luan/audioplayers.global'), (call) async => null);
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('xyz.luan/audioplayers'), (call) async => call.method == 'create' ? 'mock-player' : null);

  testWidgets('la grille affiche le bloc avec ses 2 poignées (déplacer en haut, redimensionner en bas)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    await initializeDateFormatting('fr', null);
    await store.ready;
    final monday = DateTime(2026, 12, 14); // un lundi
    await store.addEvent(PlannerEvent(id: 'b1', title: 'Réunion draft', date: monday, startMinutes: 9 * 60, endMinutes: 10 * 60));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('fr'),
      home: Scaffold(body: SizedBox.expand(child: BlockWeekGrid(weekStart: monday, onOpenDay: (_) {}))),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Réunion draft'), findsWidgets);
    expect(find.byIcon(Icons.drag_indicator), findsOneWidget); // poignée haute = déplacer (LongPressDraggable)
    expect(find.byIcon(Icons.drag_handle), findsOneWidget); // poignée basse = redimensionner
  });

  test('dépôt d’un payload sur une autre colonne = updateEvent(date, créneau)', () async {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    await store.ready;
    final monday = DateTime(2026, 12, 14);
    final tuesday = DateTime(2026, 12, 15);
    await store.addEvent(PlannerEvent(id: 'b2', title: 'Sport', date: monday, startMinutes: 9 * 60, endMinutes: 10 * 60));
    // même logique que DragTarget.onAcceptWithDetails de la colonne
    final e = store.events.first;
    await store.updateEvent(e.copyWith(date: tuesday, startMinutes: 14 * 60, endMinutes: 15 * 60));
    final ev = store.events.firstWhere((x) => x.id == 'b2');
    expect(ev.date, tuesday);
    expect(ev.startMinutes, 14 * 60);
    expect(ev.endMinutes, 15 * 60);
  });

  test('chrono : start/stop cumule les minutes dans timeLogs et persiste', () async {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    await store.ready;
    final day = DateTime(2026, 12, 14);
    await store.addEvent(PlannerEvent(id: 'c1', title: 'Deep work', date: day, startMinutes: 9 * 60, endMinutes: 10 * 60));
    expect(store.chronoRunning('c1'), isFalse);
    store.startChrono('c1');
    expect(store.chronoRunning('c1'), isTrue);
    // simule 45 min écoulées (même horloge que le store)
    store.runningChrono['c1'] = appNowFor(store.settings).subtract(const Duration(minutes: 45));
    final mins = store.stopChrono('c1');
    expect(mins, 45);
    expect(store.chronoRunning('c1'), isFalse);
    expect(store.actualMinutesOf(store.events.first), 45);
    // persistance au rechargement
    await store.flush();
    final store2 = PlannerStore(notifications: null);
    await store2.ready;
    expect(store2.timeLogs['c1'], 45);
    // stop sans chrono en cours = 0, sans erreur
    expect(store2.stopChrono('inconnu'), 0);
  });
}
