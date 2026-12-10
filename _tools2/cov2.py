import re, glob

LIT = r"'(?:[^'\\$]|\\.)*'"
PAT = re.compile(r"T\(\s*(" + LIT + r")")

lits = set()
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f in ('lib/i18n.dart', 'lib/i18n_en.dart', 'lib/i18n_en2.dart'):
        continue
    src = open(f, encoding='utf-8').read()
    for m in PAT.finditer(src):
        lits.add(m.group(1)[1:-1])

en = open('lib/i18n_en.dart', encoding='utf-8').read() + open('lib/i18n_en2.dart', encoding='utf-8').read()
have = set(re.findall(r"'((?:[^'\\]|\\.)*)'\s*:\s*", en))
# clés du map enLiterals : 'clé': 'valeur'
have = set(re.findall(r"'((?:[^'\\]|\\.)*)'\s*:", en))

missing = sorted(l for l in lits if l not in have)
print('total literals T():', len(lits))
print('missing EN:', len(missing))
for m in missing:
    print('MISSING\t' + m)
