import re, glob, io

FR = re.compile(r"[éèêëàâäôöùûüçÉÈÊËÀÂÄÔÖÙÛÜÇ]|œ|Œ|’")

def strip_comments(src):
    # retire les commentaires // et /* */ en respectant les chaînes
    out = []
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if c == "'" or c == '"':
            q = c
            out.append(c)
            i += 1
            while i < n and src[i] != q:
                if src[i] == '\\':
                    out.append(src[i]); i += 1
                    if i < n: out.append(src[i]); i += 1
                else:
                    out.append(src[i]); i += 1
            if i < n:
                out.append(src[i]); i += 1
            continue
        if c == '/' and i + 1 < n and src[i+1] == '/':
            while i < n and src[i] != '\n':
                i += 1
            continue
        if c == '/' and i + 1 < n and src[i+1] == '*':
            i += 2
            while i + 1 < n and not (src[i] == '*' and src[i+1] == '/'):
                i += 1
            i += 2
            continue
        out.append(c)
        i += 1
    return ''.join(out)

LIT = re.compile(r"'(?:[^'\\$]|\\.)*'|\"(?:[^\"\\$]|\\.)*\"")
out = io.open('_tools2/fr_code.txt', 'w', encoding='utf-8')
total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    src = strip_comments(open(f, encoding='utf-8').read())
    for m in LIT.finditer(src):
        q = m.group(0)[0]
        val = m.group(0)[1:-1]
        if not FR.search(val):
            continue
        pre = src[max(0, m.start()-3):m.start()]
        if pre.endswith('T('):
            continue
        line = src[:m.start()].count('\n') + 1
        total += 1
        out.write('%s:%d\t%s\n' % (f, line, val[:140]))
out.close()
print('littéraux FR en code (hors T(), hors commentaires):', total)
