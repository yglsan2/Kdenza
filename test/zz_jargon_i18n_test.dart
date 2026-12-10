import 'package:agenda_libre/dev_jargon.dart';
import 'package:agenda_libre/i18n.dart';
import 'package:flutter_test/flutter_test.dart';

/// Anti-régression : CHAQUE libellé du pack jargon (catégories, groupes, puces)
/// doit avoir une traduction EN distincte — plus aucun terme IT en dur en mode EN.
void main() {
  test('tous les libellés jargon ont une traduction EN', () {
    gLocale = 'en';
    var total = 0;
    for (final c in infoCategories) {
      total++;
      expect(enLiterals[c.label], isNotNull, reason: 'catégorie sans EN: ${c.label}');
      for (final g in c.groups) {
        total++;
        expect(enLiterals[g.label], isNotNull, reason: 'groupe sans EN: ${g.label}');
        for (final j in g.jargons) {
          total++;
          expect(enLiterals[j.label], isNotNull, reason: 'puce sans EN: ${j.label}');
          // si le libellé FR diffère de l'anglais, le titre stocké « 🐛 label » doit se traduire
          final en = enLiterals[j.label]!;
          if (en != j.label) {
            expect(T('${j.emoji} ${j.label}'), '${j.emoji} $en',
                reason: 'titre stocké non traduit: ${j.label}');
          }
        }
      }
    }
    expect(total, greaterThan(60));
  });
}
