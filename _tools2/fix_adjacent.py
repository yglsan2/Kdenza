import io, glob, re

# motif : une ligne qui se termine par un littéral '...' suivie d'une ligne qui commence par T('...
# -> insère ' +' en fin de la première ligne (concaténation explicite)
PAT = re.compile(r"('\s*\n(\s*))T\('")
total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    s = io.open(f, encoding='utf-8').read()
    new, n = PAT.subn(lambda m: m.group(1) + '+\n' + m.group(2) + "T('", s)
    if n:
        io.open(f, 'w', encoding='utf-8').write(new)
        print(f, n)
        total += n
print('TOTAL', total)
