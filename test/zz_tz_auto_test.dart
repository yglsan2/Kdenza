import 'package:agenda_libre/i18n.dart';
import 'package:agenda_libre/models.dart';
import 'package:agenda_libre/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Switch « Détection auto du fuseau horaire » : persistance + traduction EN prête
/// (clés dans les tables, prêtes pour les futures langues via scaffold_locale.py).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('autoTimezone : défaut true, persisté, copyWith ok', () async {
    SharedPreferences.setMockInitialValues({});
    final s = PlannerSettings();
    expect(s.autoTimezone, isTrue);
    final s2 = s.copyWith(autoTimezone: false, timeZoneName: 'Europe/Paris');
    expect(s2.autoTimezone, isFalse);
    expect(s2.timeZoneName, 'Europe/Paris');
    // round-trip JSON
    final j = s2.toJson();
    expect(j['autoTimezone'], isFalse);
    final s3 = PlannerSettings.fromJson(j);
    expect(s3.autoTimezone, isFalse);
    // ancien JSON sans la clé -> défaut true (rétrocompatible)
    expect(PlannerSettings.fromJson({'settingsVersion': 21}).autoTimezone, isTrue);
  });

  test('traductions EN des libellés du switch présentes', () {
    gLocale = 'en';
    expect(T('Détection auto du fuseau horaire'), 'Automatic time zone detection');
    expect(T('Utilise le fuseau détecté automatiquement par le téléphone'),
        'Uses the time zone detected automatically by the phone');
    gLocale = 'fr';
    expect(T('Détection auto du fuseau horaire'), 'Détection auto du fuseau horaire');
  });

  test('appNowFor respecte autoTimezone (ON -> heure locale système)', () {
    final s = PlannerSettings(autoTimezone: true, timeZoneName: 'Pacific/Kiritimati');
    final n = appNowFor(s);
    final sys = DateTime.now();
    // même jour/heure que l'heure système (fuseau ignoré quand auto ON)
    expect(n.year, sys.year);
    expect(n.hour, sys.hour);
  });
}
