import 'package:agenda_libre/fun/fortune_cookie_service.dart';
import 'package:agenda_libre/fun/fun_en.dart';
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
    // quota gâteaux : nouveaux champs avec round-trip JSON
    expect(store.settings.funFortuneDay, '');
    expect(store.settings.funFortuneCount, 0);
    final s3 = store.settings.copyWith(funFortuneDay: '2026-12-12', funFortuneCount: 2);
    final rt2 = PlannerSettings.fromJson(s3.toJson());
    expect(rt2.funFortuneDay, '2026-12-12');
    expect(rt2.funFortuneCount, 2);
    final old2 = PlannerSettings.fromJson({'startOfWeek': 1});
    expect(old2.funFortuneDay, '');
    expect(old2.funFortuneCount, 0);
  });

  testWidgets('quota gâteaux de chance : 2 max par jour, puis bouton « demain » désactivé', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    await store.updateSettings(store.settings.copyWith(funFortuneCookie: true));
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showFunSheet(ctx), child: const Text('fun'))),
    ))));
    await tester.tap(find.text('fun'));
    await tester.pumpAndSettle();
    // 1er gâteau
    await tester.tap(find.textContaining('Ouvrir un gâteau de chance'));
    await tester.pumpAndSettle();
    expect(store.settings.funFortuneCount, 1, reason: 'le compteur doit être incrémenté et persisté');
    expect(find.textContaining('Encore un !'), findsOneWidget);
    // 2e gâteau
    await tester.tap(find.textContaining('Encore un !'));
    await tester.pumpAndSettle();
    expect(store.settings.funFortuneCount, 2);
    // plus de gâteau aujourd'hui : bouton désactivé avec le libellé « demain »
    expect(find.textContaining('Demain, un nouveau gâteau'), findsOneWidget);
    expect(find.textContaining('Gâteaux restants aujourd’hui : 0/2'), findsOneWidget);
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

  test('horoscope du mois : non vide et déterministe', () {
    final sign = HoroscopeService.getSignForDate(DateTime(1985, 12, 25));
    final day = DateTime(2026, 12, 12);
    final a = HoroscopeService.monthlyHoroscope(sign, day);
    expect(a, isNotEmpty);
    expect(a, HoroscopeService.monthlyHoroscope(sign, day));
    expect(HoroscopeService.monthlyHoroscope(sign, day, decan: HoroscopeService.getDecanForDate(DateTime(1985, 12, 25))), isNot(contains('{{ruler}}')));
  });

  testWidgets('feuille fun : sections semaine/mois/année/chinois + guidage date de naissance', (tester) async {
    await initializeDateFormatting('fr', null);
    SharedPreferences.setMockInitialValues({});
    store = PlannerStore(notifications: null);
    gLocale = 'fr';
    // horoscope ON mais aucune date de naissance -> CTA guidé vers « Moi »
    await store.updateSettings(store.settings.copyWith(funHoroscope: true));
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(
      body: Center(child: TextButton(onPressed: () => showFunSheet(ctx), child: const Text('fun'))),
    ))));
    await tester.tap(find.text('fun'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Renseigner ma date de naissance'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close)); // ferme la feuille fun
    await tester.pumpAndSettle();
    // avec une date de naissance -> sections repliées semaine/mois/année/chinois
    await store.updateSettings(store.settings.copyWith(moiBirthdate: '1985-12-25'));
    await tester.tap(find.text('fun'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Horoscope du jour'), findsOneWidget);
    expect(find.textContaining('Semaine'), findsOneWidget);
    expect(find.textContaining('Mois'), findsOneWidget);
    expect(find.textContaining('Année'), findsOneWidget);
    expect(find.textContaining('Horoscope chinois'), findsOneWidget);
    expect(find.textContaining('Capricorne'), findsWidgets);
  });

  test('traduction EN : locFun couvre tout le vocabulaire du mode fun', () {
    gLocale = 'en';
    try {
      // signes, éléments, animaux chinois, planètes, phases lunaires
      expect(locFun('Bélier'), 'Aries');
      expect(locFun('Capricorne'), 'Capricorn');
      expect(locFun('Sagittaire'), 'Sagittarius');
      expect(locFun('Verseau'), 'Aquarius');
      expect(locFun('Feu'), 'Fire');
      expect(locFun('Eau'), 'Water');
      expect(locFun('Terre'), 'Earth');
      expect(locFun('Air'), 'Air');
      expect(locFun('Métal'), 'Metal');
      expect(locFun('Bœuf'), 'Ox');
      expect(locFun('Cochon'), 'Pig');
      expect(locFun('Soleil'), 'Sun');
      expect(locFun('Lune'), 'Moon');
      expect(locFun('Mercure'), 'Mercury');
      expect(locFun('Vénus'), 'Venus');
      expect(locFun('Saturne'), 'Saturn');
      expect(locFun('Pluton'), 'Pluto');
      expect(locFun('Nouvelle Lune'), 'New Moon');
      expect(locFun('Pleine Lune'), 'Full Moon');
      expect(locFun('Premier croissant'), 'Waxing Crescent');
      expect(locFun('Dernier quartier'), 'Last Quarter');
      expect(locFun('Gibbeuse croissante'), 'Waxing Gibbous');
      expect(locFun('Gibbeuse décroissante'), 'Waning Gibbous');
      // phrases avec placeholders : les {{...}} doivent être préservés
      final tpl = locFun('Ton thème astral : {{sign}} {{symbol}}, {{element}}.');
      expect(tpl, contains('{{sign}}'));
      expect(tpl, contains('{{element}}'));
      expect(tpl, contains('birth chart'));
      // table complète : tous les littéraux FR du mode fun sont traduits
      expect(funEn.length, greaterThanOrEqualTo(800));
      // repli : une chaîne inconnue retombe sur le FR sans erreur
      expect(locFun('chaîne inconnue xyz'), 'chaîne inconnue xyz');
    } finally {
      gLocale = 'fr';
    }
    expect(locFun('Bélier'), 'Bélier', reason: 'en français, locFun est transparent');
  });

  test('traduction EN : gâteau de chance et horoscope sortent en anglais', () {
    gLocale = 'en';
    try {
      final frAccents = RegExp(r'[àâäéèêëîïôöùûüçÀÂÄÉÈÊËÎÏÔÖÙÛÜÇ]');
      for (var i = 0; i < 30; i++) {
        final f = FortuneCookieService.drawFortune();
        expect(funEn.containsValue(f), isTrue, reason: 'le tirage EN doit être une valeur de funEn : $f');
        // les entrées « Learn Chinese » conservent le pinyin accentué (romanisation chinoise volontaire)
        if (!f.startsWith('Learn Chinese:')) {
          expect(frAccents.hasMatch(f), isFalse, reason: 'plus aucun accent français attendu en EN : $f');
        }
      }
      final sign = HoroscopeService.getSignForDate(DateTime(1985, 12, 25));
      final day = DateTime(2026, 12, 12);
      final h = HoroscopeService.dailyHoroscope(sign, day);
      expect(frAccents.hasMatch(h), isFalse, reason: 'horoscope EN sans accent FR : $h');
      expect(h, isNot(contains('{{')));
      final podcast = HoroscopeService.getPodcastAstroBlock(DateTime(1985, 12, 25));
      expect(podcast, contains('Capricorn'));
      expect(frAccents.hasMatch(podcast), isFalse, reason: 'bloc podcast EN sans accent FR : $podcast');
      final transit = HoroscopeService.getPodcastTransitBlock(day);
      expect(frAccents.hasMatch(transit), isFalse, reason: 'bloc transits EN sans accent FR : $transit');
      final yearly = HoroscopeService.yearlyHoroscope(sign, 2027);
      expect(frAccents.hasMatch(yearly), isFalse, reason: 'horoscope annuel EN sans accent FR : $yearly');
      final msg = HoroscopeService.compatibilityMessage(DateTime(1985, 12, 25), DateTime(1990, 6, 15));
      expect(frAccents.hasMatch(msg), isFalse, reason: 'message de compatibilité EN sans accent FR : $msg');
      final monthly = HoroscopeService.monthlyHoroscope(sign, day);
      expect(monthly, isNotEmpty);
      expect(frAccents.hasMatch(monthly), isFalse, reason: 'horoscope du mois EN sans accent FR : $monthly');
      // le mois doit être localisé en EN quand le gabarit contient {{month}}
      final jan = HoroscopeService.monthlyHoroscope(sign, DateTime(2026, 1, 15));
      expect(frAccents.hasMatch(jan), isFalse, reason: 'janvier EN sans accent FR : $jan');
    } finally {
      gLocale = 'fr';
    }
  });
}
