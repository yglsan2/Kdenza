import re, glob, io

# clés t('...') utilisées dans lib/
KEYS = re.compile(r"\bt\(\s*'((?:[^'\\]|\\.)*)'")
keys = {}
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    for m in KEYS.finditer(src):
        keys.setdefault(m.group(1), f)

src = open('lib/i18n.dart', encoding='utf-8').read()
# extraire le bloc 'en' du map strings
m = re.search(r"'en':\s*\{", src)
enblock = src[m.start():] if m else ''
# clés du bloc en (jusqu'à la fermeture du map en) — heuristique : toutes les 'key': avant la prochaine entrée 'fr'/'en' de niveau 1 ; on prend tout puis on filtre par présence dans bloc fr
fr = re.search(r"'fr':\s*\{", src)
frblock = src[fr.start():m.start()] if (fr and m and fr.start() < m.start()) else src
frkeys = set(re.findall(r"'((?:[^'\\]|\\.)*)'\s*:", frblock))
enkeys = set(re.findall(r"'((?:[^'\\]|\\.)*)'\s*:", enblock))

missing_en = sorted(k for k in keys if k in frkeys and k not in enkeys)
out = io.open('_tools2/missing_t_en.txt', 'w', encoding='utf-8')
out.write('t() keys utilisés: %d, clés fr: %d, en: %d, manquantes EN: %d\n' % (len(keys), len(frkeys), len(enkeys), len(missing_en)))
for k in missing_en:
    out.write('FILE %s\nKEY %s\n---\n' % (keys[k], k))
out.close()
print('t() utilisés:', len(keys), '| manquantes EN:', len(missing_en))
