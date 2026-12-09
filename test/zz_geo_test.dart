import 'package:agenda_libre/geo/timezone_regions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('géo : région déduite du fuseau horaire', () {
    test('Abidjan -> Côte d’Ivoire (plus de liste française en dur)', () {
      expect(countryForZone('Africa/Abidjan'), 'Côte d’Ivoire');
      expect(subdivisionsForZone('Africa/Abidjan'), contains('Abidjan'));
      expect(defaultRegionForZone('Africa/Abidjan'), 'Abidjan');
    });
    test('Paris -> France + territoires', () {
      expect(countryForZone('Europe/Paris'), 'France');
      expect(subdivisionsForZone('Europe/Paris'), contains('France métropolitaine'));
      expect(defaultRegionForZone('Europe/Paris'), 'France métropolitaine');
    });
    test('zone inconnue -> repli propre (pas de crash)', () {
      expect(countryForZone('Mars/Olympus_Mons'), '');
      expect(subdivisionsForZone('Mars/Olympus_Mons'), isEmpty);
      expect(defaultRegionForZone('Mars/Olympus_Mons'), '');
      expect(effectiveZone('', 'Europe/Paris'), 'Europe/Paris');
      expect(effectiveZone('Africa/Abidjan', 'Europe/Paris'), 'Africa/Abidjan');
    });
  });
}
