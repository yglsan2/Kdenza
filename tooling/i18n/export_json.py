"""export_json.py [code] — exporte les traductions en JSON (pour traduire via IA/DeepL).

  py tooling/i18n/export_json.py          -> tooling/i18n/out/fr.json (source) + en.json (référence)
  py tooling/i18n/export_json.py de       -> tooling/i18n/out/de.json (clés FR + valeurs actuelles, vides = à traduire)

Principe (cf. méthode FR->X) : on ne fait lire QUE ce JSON à l'IA/DeepL, jamais le code.
Ensuite : py tooling/i18n/import_json.py de out/de.json  -> régénère lib/i18n_de.dart
          py tooling/i18n/cov.py de                        -> vérifie la parité des clés (aucune perdue)
"""
import io, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from i18n_lib import ROOT, fr_literals, named_keys_for, locale_table, unescape, esc_dart

OUT = os.path.join(ROOT, 'tooling', 'i18n', 'out')


def table_values(code):
    """Valeurs actuelles de la table <code> (via lib/i18n_<code>.dart), clés FR -> valeur."""
    if code == 'en':
        # en est la fusion de i18n_en*.dart : on reconstruit clé -> valeur
        import re, glob
        vals = {}
        for f in sorted(glob.glob(os.path.join(ROOT, 'lib', 'i18n_en*.dart'))):
            src = io.open(f, encoding='utf-8').read()
            for m in re.finditer(r"'((?:[^'\\]|\\.)*)'\s*:\s*'((?:[^'\\]|\\.)*)'", src):
                vals[unescape(m.group(1))] = m.group(2)
        return vals
    p = os.path.join(ROOT, 'lib', 'i18n_%s.dart' % code)
    if not os.path.exists(p):
        return {}
    import re
    src = io.open(p, encoding='utf-8').read()
    return {unescape(m.group(1)): m.group(2) for m in re.finditer(r"'((?:[^'\\]|\\.)*)'\s*:\s*'((?:[^'\\]|\\.)*)'", src)}


def main():
    code = sys.argv[1] if len(sys.argv) > 1 else None
    os.makedirs(OUT, exist_ok=True)
    lits = fr_literals()
    named = named_keys_for('fr')
    src_vals = {unescape(k): unescape(k) for k in lits}  # fr.json : clé = valeur
    dst_vals = table_values(code) if code else {unescape(k): unescape(k) for k in lits}
    if code:
        # de.json : clés FR, valeurs = traduction courante (vide si manquante -> à traduire)
        out = {}
        for k in sorted(set(list(lits) + list(named))):
            ku = unescape(k)
            v = dst_vals.get(k, dst_vals.get(ku, ''))
            out[ku] = '' if v == ku else v  # vide = pas encore traduit
        path = os.path.join(OUT, '%s.json' % code)
        io.open(path, 'w', encoding='utf-8').write(json.dumps(out, ensure_ascii=False, indent=2))
        print('écrit', path, '(%d clés, %d déjà traduites)' % (len(out), sum(1 for v in out.values() if v)))
    # toujours exporter fr.json (source de vérité) et en.json (référence)
    fr = {unescape(k): unescape(k) for k in sorted(set(list(lits) + list(named)))}
    io.open(os.path.join(OUT, 'fr.json'), 'w', encoding='utf-8').write(json.dumps(fr, ensure_ascii=False, indent=2))
    en = {k: v for k, v in table_values('en').items()}
    io.open(os.path.join(OUT, 'en.json'), 'w', encoding='utf-8').write(json.dumps(en, ensure_ascii=False, indent=2))
    print('écrit', os.path.join(OUT, 'fr.json'), '(%d clés) et en.json (%d clés)' % (len(fr), len(en)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
