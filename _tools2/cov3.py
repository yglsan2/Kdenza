import re, glob, io
LIT = r"'(?:[^'\\$]|\\.)*'"
PAT = re.compile(r"T\(\s*(" + LIT + r")")
lits = {}
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f in ('lib/i18n.dart', 'lib/i18n_en.dart', 'lib/i18n_en2.dart', 'lib/i18n_en3.dart', 'lib/i18n_en4.dart'):
        continue
    src = open(f, encoding='utf-8').read()
    for m in PAT.finditer(src):
        lits.setdefault(m.group(1)[1:-1].replace('\\\\', '\\'), f)
en = open('lib/i18n_en.dart', encoding='utf-8').read() + open('lib/i18n_en2.dart', encoding='utf-8').read() + open('lib/i18n_en3.dart', encoding='utf-8').read() + open('lib/i18n_en4.dart', encoding='utf-8').read()
have = set(k.replace('\\\\', '\\') for k in re.findall(r"'((?:[^'\\]|\\.)*)'\s*:", en))
missing = sorted(l for l in lits if l not in have)
out = io.open('_tools2/missing_en.txt', 'w', encoding='utf-8')
out.write('total T(): %d\nmissing EN: %d\n' % (len(lits), len(missing)))
for m in missing:
    out.write('FILE %s\nKEY %s\n---\n' % (lits[m], m))
out.close()
print('total', len(lits), 'missing', len(missing))
