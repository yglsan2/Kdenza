import re, glob, io

FR = re.compile(r"[éèêëàâäôöùûüçÉÈÊËÀÂÄÔÖÙÛÜÇœŒ’]")
SKIP_PREFIX = ('lib/i18n',)
SKIP_FILES = {'lib/emojis.dart', 'lib/products_catalog.dart', 'lib/product_suggestions.dart', 'lib/dev_jargon.dart'}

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

def split_interpolations(inner):
    """Découpe 'aa ${x} bb ${y} cc' -> [('t','aa '),('e','x'),('t',' bb '),('e','y'),('t',' cc')]"""
    parts = []
    i, n = 0, len(inner)
    buf = ''
    while i < n:
        if inner[i] == '$' and i + 1 < n and inner[i+1] == '{':
            parts.append(('t', buf)); buf = ''
            depth = 1
            j = i + 2
            while j < n and depth:
                ch = inner[j]
                if ch == "'" or ch == '"':
                    q = ch
                    j += 1
                    while j < n and inner[j] != q:
                        j += 2 if inner[j] == '\\' else 1
                    j += 1
                    continue
                if ch == '{':
                    depth += 1
                elif ch == '}':
                    depth -= 1
                    if depth == 0:
                        break
                j += 1
            parts.append(('e', inner[i+2:j]))
            i = j + 1
            continue
        if inner[i] == '$' and i + 1 < n and (inner[i+1].isalpha() or inner[i+1] == '_'):
            # $var simple
            j = i + 1
            while j < n and (inner[j].isalnum() or inner[j] == '_'):
                j += 1
            parts.append(('t', buf)); buf = ''
            parts.append(('e', inner[i+1:j]))
            i = j
            continue
        buf += inner[i]
        i += 1
    parts.append(('t', buf))
    return parts

def esc_frag(s, q):
    # fragment extrait d'un littéral déjà échappé : on ne ré-échappe pas les backslashes
    if q == '"':
        return s.replace("'", "\\'")
    return s

total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith(SKIP_PREFIX) or f in SKIP_FILES:
        continue
    src = open(f, encoding='utf-8').read()
    com, spans = masks(src)
    edits = []
    for a, b in spans:
        if any(com[k] for k in range(a, b)):
            continue
        q = src[a]
        inner = src[a+1:b-1]
        if '$' not in inner:
            continue
        pre = src[max(0, a-3):a]
        if pre.endswith('T('):
            continue
        parts = split_interpolations(inner)
        new_inner = ''
        changed = False
        for kind, val in parts:
            if kind == 'e':
                new_inner += '${' + val + '}' if not val.startswith('$') else '$' + val
                # $var simple : on a consommé le '$'
                if not val.startswith('$'):
                    pass
                continue
            # fragment statique
            if FR.search(val) and val.strip():
                new_inner += "${T('" + esc_frag(val, q) + "')}"
                changed = True
            else:
                new_inner += val
        if not changed:
            continue
        # reconstruit : pour les $var simples, split_interpolations a ôté le '$'
        # -> on le remet
        fixed = ''
        i = 0
        while i < len(new_inner):
            if new_inner[i] == '$' and i + 1 < len(new_inner) and new_inner[i+1] == '{':
                fixed += '${'
                i += 2
                continue
            fixed += new_inner[i]
            i += 1
        # les $var simples ont été émis comme '${var}' — sémantiquement identique
        edits.append((a, b, q + fixed + q))
    if not edits:
        continue
    edits.sort(reverse=True)
    out = src
    for a, b, rep in edits:
        out = out[:a] + rep + out[b:]
    if 'i18n.dart' not in out:
        lines = out.split('\n')
        idx = max(i for i, l in enumerate(lines) if l.startswith('import '))
        rel = '../' * (f.count('/') - 1) + 'i18n.dart'
        lines.insert(idx + 1, "import '%s';" % rel)
        out = '\n'.join(lines)
    open(f, 'w', encoding='utf-8').write(out)
    print(f, len(edits))
    total += len(edits)
print('TOTAL', total)
