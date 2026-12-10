import 'package:agenda_libre/i18n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('weekOfLabel EN : ordinal calculé pour CHAQUE numéro (jamais en dur)', () {
    gLocale = 'en';
    const expected = {
      1: '1st week', 2: '2nd week', 3: '3rd week', 4: '4th week',
      11: '11th week', 12: '12th week', 13: '13th week',
      21: '21st week', 22: '22nd week', 23: '23rd week',
      50: '50th week', 52: '52nd week', 53: '53rd week',
    };
    for (final e in expected.entries) {
      expect(weekOfLabel(e.key), e.value, reason: 'weekOfLabel(${e.key})');
    }
  });

  test('weekOfLabel FR : « Semaine N » quel que soit N', () {
    gLocale = 'fr';
    expect(weekOfLabel(1), 'Semaine 1');
    expect(weekOfLabel(50), 'Semaine 50');
    expect(weekOfLabel(53), 'Semaine 53');
  });
}
