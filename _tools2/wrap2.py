import re, glob, io

SKIP_FILES = {'lib/i18n.dart', 'lib/i18n_en.dart', 'lib/i18n_en2.dart', 'lib/i18n_en3.dart', 'lib/i18n_en4.dart',
              'lib/emojis.dart', 'lib/products_catalog.dart', 'lib/product_suggestions.dart', 'lib/dev_jargon.dart'}
FR = re.compile(r"[éèêëàâäôöùûüçÉÈÊËÀÂÄÔÖÙÛÜÇœŒ’]")

def masks(src):
    """Renvoie (comment_mask, string_spans) : positions en commentaire et spans des chaînes."""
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
                com[i] = True
                i += 1
            continue
        if c == '/' and i + 1 < n and src[i+1] == '*':
            com[i] = com[i+1] = True
            i += 2
            while i + 1 < n and not (src[i] == '*' and src[i+1] == '/'):
                com[i] = True
                i += 1
            if i + 1 < n:
                com[i] = com[i+1] = True
                i += 2
            continue
        i += 1
    return com, spans

LIT = re.compile(r"'(?:[^'\\$]|\\.)*'|\"(?:[^\"\\$]|\\.)*\"")
report = io.open('_tools2/wrap2_report.txt', 'w', encoding='utf-8')
with_dollar = io.open('_tools2/wrap2_dollar.txt', 'w', encoding='utf-8')

total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if any(f == s or f.startswith('lib/i18n') for s in SKIP_FILES):
        continue
    src = open(f, encoding='utf-8').read()
    com, spans = masks(src)
    span_set = set()
    for a, b in spans:
        for k in range(a, b):
            span_set.add(k)
    edits = []
    for m in LIT.finditer(src):
        a, b = m.start(), m.end()
        if any(com[k] for k in range(a, b)):
            continue
        q = src[a]
        val = src[a+1:b-1]
        line_start = src.rfind('\n', 0, a) + 1
        line = src[line_start:src.find('\n', a) if src.find('\n', a) != -1 else len(src)]
        # déjà argument de T(
        pre = src[max(0, a-3):a]
        if pre.endswith('T('):
            continue
        # interpolation : on ne touche pas ici (liste séparée)
        if '$' in val:
            with_dollar.write('%s:%d\t%s\n' % (f, src[:a].count('\n')+1, val[:120]))
            continue
        # ignore : import, clé de map ( 'x': ), regex [..], préfixe de log 'xxx:', id ascii pur
        if line.lstrip().startswith('import '):
            continue
        if re.match(r"^\s*(['\"])", line) and re.search(r"['\"]\s*:", line[a-line_start:]):
            continue
        if val.startswith('[') or val.startswith('^'):
            continue
        if re.match(r'^[a-zA-Z_][a-zA-Z0-9_ ]*:\s', val):
            continue
        if not (FR.search(val) or (re.match(r'^[A-ZÀ-Þ]', val) and ' ' in val) or val in ('Focus', 'Appel', 'Perso', 'Sport', 'Lecture', 'Plat', 'Dessert', 'Entrée')):
            continue
        if 'debugPrint' in line or 'print(' in line:
            continue
        # position "clé de map" : le littéral est suivi de ':' sur la même ligne
        rest = src[b:b+4]
        if rest.lstrip().startswith(':'):
            continue
        edits.append((a, b, q))
    if not edits:
        continue
    edits.sort(reverse=True)
    out = src
    for a, b, q in edits:
        lit = src[a:b]
        out = out[:a] + 'T(' + lit + ')' + out[b:]
    # import i18n si besoin
    if 'i18n.dart' not in out:
        lines = out.split('\n')
        idx = max(i for i, l in enumerate(lines) if l.startswith('import '))
        rel = '../' * (f.count('/') - 1) + 'i18n.dart'
        lines.insert(idx + 1, "import '%s';" % rel)
        out = '\n'.join(lines)
    open(f, 'w', encoding='utf-8').write(out)
    report.write('%s\t%d\n' % (f, len(edits)))
    total += len(edits)
report.close()
with_dollar.close()
print('wrappés:', total)
