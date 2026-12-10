import re, glob, io

# DateFormat('pattern', 'fr') -> DateFormat('pattern', gLocale)  (multiligne toléré)
PAT = re.compile(r"DateFormat\(\s*('[^']*')\s*,\s*'fr'\s*\)")
n_total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    src = open(f, encoding='utf-8').read()
    new, n = PAT.subn(r'DateFormat(\1, gLocale)', src)
    if n:
        if "gLocale" in new and "import" in new and 'i18n.dart' not in new:
            lines = new.split('\n')
            idx = max(i for i, l in enumerate(lines) if l.startswith('import '))
            rel = '../' * (f.count('/') - 1) + 'i18n.dart'
            lines.insert(idx + 1, "import '%s';" % rel)
            new = '\n'.join(lines)
        open(f, 'w', encoding='utf-8').write(new)
        print(f, n)
        n_total += n
print('TOTAL', n_total)
