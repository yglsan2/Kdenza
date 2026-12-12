import 'package:agenda_libre/fun/fortune_cookie_service.dart';
import 'package:agenda_libre/fun/fun_sheet.dart';
import 'package:agenda_libre/fun/horoscope_service.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mode fun : horoscope (services repris de MoodCast) + gâteau de chance,
/// activables dans les options (settings funHoroscope / funFortuneCookie).
void main() {
  test('signe solaire : 1er janvier -> Capricorne, 15 juillet -> Cancer', () {
    expect(HoroscopeService.getSignForDate(DateTime(2000, 1, 1)).name, 'Capricorne');
    expect(HoroscopeService.getSignForDate(DateTime(2000, 7, 15)).name, 'Cancer');
    expect(HoroscopeService.getSignForDate(DateTime(2000, 3, 21)).name, 'Bélier');
  });

  test('décan + signe chinois cohérents et non vides', () {
    final b = DateTime(1990, 6, 15);
    final d = HoroscopeService.getDecanForDate(b);
    expect(d.decanNumber >= 1 && d.decanNumber <= 3, isTrue);
    expect(d.ruler, isNotEmpty);
    final c = HoroscopeService.getChineseZodiacForDate(b);
    expect(c.animal, isNotEmpty);
    expect(c.element, isNotEmpty);
  });

  test('horoscope du jour : non vide et déterministe pour une même date', () {
    final sign = HoroscopeService.getSignForDate(DateTime(1985, 12, 25));
    final day = DateTime(2026, 12, 12);
    final a = HoroscopeService.dailyHoroscope(sign, day);
    final b = HoroscopeService.dailyHoroscope(sign, day);
    expect(a, isNotEmpty);
    expect(a, b);
    for (final t in HoroscopeService.dailyThemes) {
      expect(HoroscopeService.dailyHoroscopeByTheme(sign, day, t), isNotEmpty);
    }
    expect(HoroscopeService.moonPhaseName(HoroscopeService.moonPhase(day)), isNotEmpty);
  });

  test('gâteau de chance : tire une phrase non vide', () {
    final f = FortuneCookieService.drawFortune();
    expect(f.trim(), isNotEmpty);
    expect(f.length, greaterThan(20));
  });

  test('settings : funHoroscope / funFortuneCookie off par défaut, copyWith + JSON round-trip', () async {
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    expect(store.settings.funHoroscope, isFalse);
    expect(store.settings.funFortuneCookie, isFalse);
    final s2 = store.settings.copyWith(funHoroscope: true, funFortuneCookie: true);
    expect(s2.funHoroscope, isTrue);
    expect(s2.funFortuneCookie, isTrue);
    final rt = PlannerSettings.fromJson(s2.toJson());
    expect(rt.funHoroscope, isTrue, reason: 'le flag doit survivre à la persistance JSON');
    expect(rt.funFortuneCookie, isTrue);
    // ancien JSON sans les clés -> false (pas de régression)
    final old = PlannerSettings.fromJson({'startOfWeek': 1});
    expect(old.funHoroscope, isFalse);
  });

  testWidgets('feuille mode fun : s’ouvre, affiche le gâteau de chance quand activé', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    await store.updateSettings(store.settings.copyWith(funFortuneCookie: true, moiBirthdate: '1990-06-15'));
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showFunSheet(ctx), child: const Text('fun'))),
    ))));
    await tester.tap(find.text('fun'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mode fun'), findsOneWidget);
    expect(find.textContaining('Gâteau de chance'), findsOneWidget);
    await tester.tap(find.textContaining('Ouvrir un gâteau de chance'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Encore un'), findsOneWidget, reason: 'après ouverture, le bouton devient « Encore un ! » et une phrase s’affiche');
  });
}
