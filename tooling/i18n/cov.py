"""cov.py [code] — couverture de traduction.

Liste les littéraux FR qui manquent (ou sont vides) dans la table d'une langue.
Sans argument : contrôle TOUTES les langues enregistrées dans lib/i18n.dart (sauf 'fr').

Usage :
  py tooling/i18n/cov.py        # toutes les langues
  py tooling/i18n/cov.py de     # seulement l'allemand
Sortie : nombre de clés FR, manquantes, et leur liste (fichier d'origine).
Code retour 0 = tout est couvert, 1 = des traductions manquent.
"""
import io, re, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from i18n_lib import ROOT, fr_literals, named_keys_for, locale_table, unescape


def registered_locales():
    src = io.open(os.path.join(ROOT, 'lib/i18n.dart'), encoding='utf-8').read()
    m = re.search(r'supportedLocales\s*=\s*<String, String>\{(.*?)\};', src, re.S)
    return re.findall(r"'([a-z-]+)':", m.group(1)) if m else ['fr']


def main():
    try:
        sys.stdout.reconfigure(encoding='utf-8')
    except Exception:
        pass
    only = sys.argv[1] if len(sys.argv) > 1 else None
    lits = fr_literals()
    named = named_keys_for('fr')
    locales = registered_locales()
    if only:
        locales = [only]
    rc = 0
    for code in locales:
        if code == 'fr':
            continue
        have = locale_table(code)
        have = {unescape(h) for h in have}
        # valeurs vides = à traduire (sauf pour 'en', référence)
        empty = set()
        if code != 'en':
            import re
            p = os.path.join(ROOT, 'lib', 'i18n_%s.dart' % code)
            if os.path.exists(p):
                src = io.open(p, encoding='utf-8').read()
                empty = {unescape(m.group(1)) for m in re.finditer(r"'((?:[^'\\]|\\.)*)'\s*:\s*''", src)}
        missing = sorted(k for k in lits if unescape(k) not in have or unescape(k) in empty)
        have_named = named_keys_for(code)
        missing_named = sorted(k for k in named if k not in have_named)
        print('[%s] littéraux FR: %d, manquants: %d | clés nommées: %d, manquantes: %d'
              % (code, len(lits), len(missing), len(named), len(missing_named)))
        for k in missing[:400]:
            print('  MISSING %s   (%s)' % (k[:90], lits[k]))
        for k in missing_named[:200]:
            print('  MISSING_KEY %s' % k)
        if missing or missing_named:
            rc = 1
    print('RESULT:', 'OK' if rc == 0 else 'INCOMPLET')
    return rc


if __name__ == '__main__':
    sys.exit(main())
