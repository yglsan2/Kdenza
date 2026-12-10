import re, glob, io

FR = re.compile(r"[éèêëàâäôöùûüçÉÈÊËÀÂÄÔÖÙÛÜÇœŒ’]")

def masks(src):
    n = len(src)
    com = [False] * n
    spans = []
    i = 0
    while i < n:
        c = src[i]
        if c == "'" or c == '"':
            q = c
            start = i
            i += 1
            while i < n and src[i] != q:
                i += 2 if src[i] == '\\' else 1
            i += 1
            spans.append((start, i))
            continue
        if c == '/' and i + 1 < n and src[i+1] == '/':
            while i < n and src[i] != '\n':
                com[i] = True; i += 1
            continue
        if c == '/' and i + 1 < n and src[i+1] == '*':
            com[i] = com[i+1] = True; i += 2
            while i + 1 < n and not (src[i] == '*' and src[i+1] == '/'):
                com[i] = True; i += 1
            if i + 1 < n:
                com[i] = com[i+1] = True; i += 2
            continue
        i += 1
    return com, spans

LIT = re.compile(r"'(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\"")
out = io.open('_tools2/dollar_fr.txt', 'w', encoding='utf-8')
total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n') or f in ('lib/emojis.dart','lib/products_catalog.dart','lib/product_suggestions.dart','lib/dev_jargon.dart'):
        continue
    src = open(f, encoding='utf-8').read()
    com, spans = masks(src)
    for a, b in spans:
        if any(com[k] for k in range(a, b)):
            continue
        val = src[a:b]
        inner = val[1:-1]
        if '$' not in inner:
            continue
        if not FR.search(inner) and not re.search(r"[A-ZÀ-Þ][a-zà-ÿ]+ [a-zà-ÿ]", inner):
            continue
        line = src[:a].count('\n') + 1
        pre = src[max(0, a-3):a]
        if pre.endswith('T('):
            continue
        total += 1
        out.write('%s:%d\t%s\n' % (f, line, inner[:150]))
out.close()
print('interpolées FR:', total)
