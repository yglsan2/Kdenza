# Vérifie que CHAQUE libellé de lib/dev_jargon.dart (catégories, groupes, puces)
# a une traduction EN dans les tables finales (lib/i18n_en*.dart).
# Usage : py -3 _tools2/cov_jargon.py  -> exit 1 + liste si des libellés manquent.
import re, glob, sys, io

src = open('lib/dev_jargon.dart', encoding='utf-8').read()
# Jargon('emoji', 'label') / JargonGroup('label', ...) / JargonCategory('emoji', 'label', ...)
labels = set(re.findall(r"Jargon\('[^']*',\s*'((?:[^'\\]|\\.)*)'\)", src))
labels |= set(re.findall(r"JargonGroup\('((?:[^'\\]|\\.)*)'", src))
labels |= set(re.findall(r"JargonCategory\('[^']*',\s*'((?:[^'\\]|\\.)*)'", src))
labels = {l.replace("\\'", "'") for l in labels}

en = ''
for f in ['lib/i18n_en.dart', 'lib/i18n_en2.dart', 'lib/i18n_en3.dart', 'lib/i18n_en4.dart']:
    en += open(f, encoding='utf-8').read()
have = set(k.replace("\\'", "'") for k in re.findall(r"'((?:[^'\\]|\\.)*)'\s*:", en))

missing = sorted(l for l in labels if l not in have)
print('jargon labels: %d, missing EN: %d' % (len(labels), len(missing)))
for m in missing:
    print('MANQUANT:', m)
sys.exit(1 if missing else 0)
