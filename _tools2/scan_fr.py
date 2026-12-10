import re, glob, io

LIT = r"'(?:[^'\\$]|\\.)*'"
ALL = re.compile(LIT)
FR = re.compile(r"[éèêëàâäôöùûüçÉÈÊËÀÂÄÔÖÙÛÜÇ]|œ|Œ|’")

out = io.open('_tools2/fr_literals.txt', 'w', encoding='utf-8')
total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    for m in ALL.finditer(src):
        val = m.group(0)[1:-1]
        if not FR.search(val):
            continue
        # ignore si le littéral est l'argument d'un T('...')
        pre = src[max(0, m.start()-3):m.start()]
        if pre.endswith('T('):
            continue
        line = src[:m.start()].count('\n') + 1
        total += 1
        out.write('%s:%d\t%s\n' % (f, line, val[:120]))
out.close()
print('littéraux FR hors T():', total)
