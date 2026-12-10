import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('horloge : jamais de décalage de jour vs système', () {
    test('appNowFor sans fuseau = DateTime.now (même jour, même heure)', () {
      final a = appNowFor(const PlannerSettings());
      final b = DateTime.now();
      expect(a.day, b.day);
      expect(a.month, b.month);
      expect((a.difference(b)).inMinutes.abs(), lessThanOrEqualTo(1));
    });
    test('localTzName déduit du fuseau système (offset), pas UTC en dur', () {
      final off = DateTime.now().timeZoneOffset.inMinutes;
      expect(localTzName(), isNot('local'));
      if (off == 60) expect(localTzName(), 'Europe/Paris');
    });
  });
  group('format d’heure auto selon la langue', () {
    test('auto : 24 h en FR, 12 h (AM/PM) en EN ; 24h/12h explicites forcés', () {
      const s = PlannerSettings();
      gLocale = 'fr';
      expect(s.use24hEffective, isTrue);
      gLocale = 'en';
      expect(s.use24hEffective, isFalse);
      expect(const PlannerSettings(hourFormat: '24h').use24hEffective, isTrue);
      expect(const PlannerSettings(hourFormat: '12h').use24hEffective, isFalse);
      gLocale = 'fr';
    });
    test('migration : ancien use24h=false -> 12h ; true/absent -> auto', () {
      expect(PlannerSettings.fromJson({'use24h': false}).hourFormat, '12h');
      expect(PlannerSettings.fromJson({'use24h': true}).hourFormat, 'auto');
      expect(PlannerSettings.fromJson({}).hourFormat, 'auto');
      expect(PlannerSettings.fromJson({'hourFormat': '24h'}).hourFormat, '24h');
    });
  });
}
