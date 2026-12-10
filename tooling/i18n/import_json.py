"""import_json.py <code> <fichier.json> — importe un JSON traduit (IA/DeepL) vers lib/i18n_<code>.dart.

  py tooling/i18n/export_json.py de                 -> out/de.json (à traduire)
  ... traduire out/de.json avec une IA / DeepL ...
  py tooling/i18n/import_json.py de out/de.json     -> régénère lib/i18n_de.dart
  py tooling/i18n/cov.py de                         -> parité des clés (aucune clé FR perdue/oubliée)

Le script vérifie que le JSON contient EXACTEMENT les clés FR attendues (ni plus, ni moins,
les clés en trop sont signalées et ignorées) puis régénère le fichier Dart.
"""
import io, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from i18n_lib import ROOT, fr_literals, named_keys_for, unescape, esc_dart


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    code, jpath = sys.argv[1], sys.argv[2]
    data = json.loads(io.open(jpath, encoding='utf-8').read())
    lits = fr_literals()
    expected = {unescape(k) for k in set(list(lits) + list(named_keys_for('fr')))}
    got = set(data.keys())
    missing = sorted(expected - got)
    extra = sorted(got - expected)
    if missing:
        print('CLÉS MANQUANTES dans le JSON (%d):' % len(missing))
        for k in missing[:50]:
            print('  -', k[:100])
        return 1
    if extra:
        print('clés en trop (ignorées):', extra[:10])
    # régénère lib/i18n_<code>.dart
    p = os.path.join(ROOT, 'lib', 'i18n_%s.dart' % code)
    out = io.open(p, 'w', encoding='utf-8')
    out.write('/// Traductions "%s" — généré depuis %s (import_json.py).\n' % (code, jpath))
    out.write('library i18n_%s;\n\n' % code)
    out.write('const Map<String, String> %sLiterals = {\n' % code)
    empty = 0
    for k in sorted(expected):
        v = data.get(k, '')
        if not v:
            empty += 1
        out.write("  '%s': '%s',\n" % (esc_dart(k), esc_dart(v)))
    out.write('};\n')
    out.close()
    print('écrit %s (%d clés, %d vides -> repli EN/FR)' % (p, len(expected), empty))
    print('suite : py tooling/i18n/cov.py %s && flutter test --no-pub' % code)
    return 0


if __name__ == '__main__':
    sys.exit(main())
