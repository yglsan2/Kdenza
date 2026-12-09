"""scaffold_locale.py <code> "<drapeau>" — enregistre une nouvelle langue X.

  ex. py tooling/i18n/scaffold_locale.py de "🇩🇪"

Actions :
  1. génère lib/i18n_<code>.dart : template avec TOUTES les clés FR actuelles
     (valeurs vides '' → repli automatique en→fr tant que non traduites) ;
  2. enregistre la langue dans lib/i18n.dart (import + supportedLocales + literalTables,
     via les ancres @@I18N_IM Anwendungen@@) ;
  3. affiche la suite : traduire le template, puis `py tooling/i18n/cov.py <code>`.
"""
import io, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from i18n_lib import ROOT, fr_literals, fr_named_keys, esc_dart


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    code = sys.argv[1].strip().lower()
    flag = sys.argv[2]
    if not re_ok(code):
        print('code invalide (minuscules, ex. "de", "pt-br")')
        return 2
    lits = fr_literals()
    named = fr_named_keys()
    # 1) template
    p = os.path.join(ROOT, 'lib', 'i18n_%s.dart' % code)
    if os.path.exists(p):
        print('lib/i18n_%s.dart existe déjà — rien écrasé.' % code)
    else:
        out = io.open(p, 'w', encoding='utf-8')
        out.write('/// Traductions "%s" — template généré automatiquement.\n' % code)
        out.write('/// Source de vérité : les T(\'...\') FR du code. Remplir les valeurs (vide = repli EN/FR).\n')
        out.write('library i18n_%s;\n\n' % code)
        out.write('const Map<String, String> %sLiterals = {\n' % code)
        for k in sorted(lits):
            out.write("  '%s': '',\n" % esc_dart(k))
        for k in sorted(named):
            out.write("  '%s': '', // clé nommée t()\n" % esc_dart(k))
        out.write('};\n')
        out.close()
        print('template: %s (%d littéraux + %d clés nommées)' % (p, len(lits), len(named)))
    # 2) enregistrement dans i18n.dart
    ip = os.path.join(ROOT, 'lib', 'i18n.dart')
    s = io.open(ip, encoding='utf-8').read()
    if "i18n_%s.dart" % code in s:
        print('déjà enregistré dans i18n.dart')
        return 0
    s = s.replace('// @@I18N_IMPORT@@', "import 'i18n_%s.dart';\n// @@I18N_IMPORT@@" % code)
    s = s.replace('// @@I18N_LOCALE@@', "  '%s': '%s',\n  // @@I18N_LOCALE@@" % (code, flag))
    s = s.replace('// @@I18N_TABLE@@', "  '%s': %sLiterals,\n  // @@I18N_TABLE@@" % (code, code))
    # bloc de clés nommées : on amorce depuis l'anglais (référence), à traduire ensuite
    s = s.replace('// @@STRINGS_LOCALE@@', "  '%s': {...strings['en']}, // à traduire (amorcé depuis EN)\n  // @@STRINGS_LOCALE@@" % code)
    io.open(ip, 'w', encoding='utf-8').write(s)
    print('i18n.dart patché (import + supportedLocales + literalTables)')
    print('suite : traduire lib/i18n_%s.dart, puis : py tooling/i18n/cov.py %s' % (code, code))
    return 0


def re_ok(code):
    import re
    return bool(re.fullmatch(r'[a-z]{2,3}(-[a-z0-9]+)?', code))


if __name__ == '__main__':
    sys.exit(main())
