import re, glob, io

# littéraux encore BRUTS (non enveloppés dans T(...)) : Text('...'), Text("..."), kwarg: '...' / "..."
LIT1 = r"'(?:[^'\\$]|\\.)*'"
LIT2 = r'"(?:[^"\\$]|\\.)*"'
PAT = re.compile(
    r"(?:Text\(|labelText: |hintText: |tooltip: |title: |label: |subtitle: |content: |message: )[ \t\n]*(?:" + LIT1 + r"|" + LIT2 + r")"
)
# exclure ceux déjà dans T('...') : on retire les matchs précédés de T(
out = io.open('_tools2/raw_literals.txt', 'w', encoding='utf-8')
total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    for m in PAT.finditer(src):
        # saute si c'est T('...') ou T("...")
        pre = src[max(0, m.start()-3):m.start()]
        if pre.endswith('T('):
            continue
        lit = m.group(0)
        q = lit.index("'") if "'" in lit else lit.index('"')
        val = lit[q+1:lit.rindex(lit[q])]
        if '$' in val or len(val) < 2:
            continue
        total += 1
        out.write('%s\t%s\n' % (f, val))
out.close()
print('raw literals restants:', total)
