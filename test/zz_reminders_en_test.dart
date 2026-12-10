import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/views/panels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Panneau « Rappels » en EN : « 1 active reminder(s) », jour ordinal « TUE 8TH DECEMBER »,
/// heure au format AM/PM (pas 24 h forcé), plus de « rappel(s) actif(s) » en FR.
void main() {
  testWidgets('panneau rappels EN : ordinal jour + AM/PM + compteur traduit', (tester) async {
    await initializeDateFormatting('fr', null);
    await initializeDateFormatting('en', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'en';
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());

    final today = DateTime.now();
    await store.addEvent(PlannerEvent(
      id: 'r1',
      title: 'Dentist',
      date: DateTime(today.year, today.month, today.day),
      startMinutes: 15 * 60 + 30, // 15:30
      endMinutes: 16 * 60,
      reminderMinutes: 30,
    ));

    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      return Scaffold(body: Center(child: TextButton(onPressed: () => showRemindersSheet(context), child: const Text('open'))));
    })));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));

    final texts = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').toList();
    // compteur traduit
    expect(texts.any((s) => s.contains('active reminder(s)')), isTrue, reason: 'compteur: $texts');
    expect(texts.any((s) => s.contains('rappel(s)')), isFalse, reason: '« rappel(s) » FR encore affiché: $texts');
    // jour avec ordinal anglais : ex. « TUE 8TH DECEMBER »
    expect(texts.any((s) => RegExp(r'^[A-Z]{3} \d{1,2}(ST|ND|RD|TH) [A-Z]+$').hasMatch(s)), isTrue,
        reason: 'pas de jour ordinal EN (8th…): $texts');
    // heure en AM/PM (15:30 → 3:30 PM)
    expect(texts.any((s) => s == '3:30 PM'), isTrue, reason: 'heure AM/PM attendue (3:30 PM): $texts');
    expect(tester.takeException(), isNull);
  });
}
