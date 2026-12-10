import re, glob

SKIP = {'lib/i18n.dart', 'lib/i18n_en.dart', 'lib/i18n_en2.dart'}

# LITERAL : chaîne simple quote sans interpolation
LIT = r"'(?:[^'\\$]|\\.)*'"
# Text('a' 'b' ...) : capture toutes les chaînes adjacentes
PAT = re.compile(
    r"Text\([ \t\n]*(" + LIT + r")((?:[ \t\n]*" + LIT + r")*)"
    r"|(labelText|hintText|tooltip|title|label|subtitle|content|message):[ \t]*(" + LIT + r")((?:[ \t\n]*" + LIT + r")*)"
)


def lit_content(q):
    # contenu d'une chaîne quotée, échappements conservés tels quels
    return q[1:-1]


def scan(src):
    n = len(src)
    inConstKw = [None] * n
    stack = []
    pending = False
    pendingPos = -1
    i = 0
    while i < n:
        c = src[i]
        kw = None
        for isC, pos in reversed(stack):
            if isC:
                kw = pos
                break
        if pending and kw is None:
            kw = pendingPos
        inConstKw[i] = kw
        if c == "'":
            i += 1
            while i < n and src[i] != "'":
                inConstKw[i] = kw
                i += 2 if src[i] == '\\' else 1
            i += 1
            continue
        if c == '/' and i + 1 < n and src[i + 1] == '/':
            while i < n and src[i] != '\n':
                inConstKw[i] = kw
                i += 1
            continue
        if c.isalpha() or c == '_':
            j = i
            while j < n and (src[j].isalnum() or src[j] == '_'):
                inConstKw[j] = kw
                j += 1
            if src[i:j] == 'const':
                pending = True
                pendingPos = i
            i = j
            continue
        if c in '([{':
            stack.append((pending, pendingPos if pending else None))
            pending = False
            pendingPos = -1
        elif c in ')]}':
            if stack:
                stack.pop()
            pending = False
            pendingPos = -1
        else:
            # < > ? , espaces : ne cassent pas un 'const' en attente (ex: const Foo<Bar?>())
            if not c.isspace() and c not in ',<>?':
                pending = False
                pendingPos = -1
        i += 1

    edits = []
    removedConst = set()
    for m in PAT.finditer(src):
        if m.group(1) is not None:
            lits = [m.group(1)] + re.findall(LIT, m.group(2) or '')
            prefix = 'Text('
        else:
            lits = [m.group(4)] + re.findall(LIT, m.group(5) or '')
            prefix = m.group(3) + ': '
        lit = ''.join(lit_content(q) for q in lits)
        if '$' in lit or len(lit) < 2:
            continue
        kw = inConstKw[m.start()]
        if kw is not None and kw not in removedConst:
            removedConst.add(kw)
            edits.append((kw, kw + 5, ''))
        if prefix == 'Text(':
            edits.append((m.start(), m.end(), "Text(T('%s')" % lit))
        else:
            kwd = prefix.strip().rstrip(':')
            edits.append((m.start(), m.end(), "%s: T('%s')" % (kwd, lit)))
    edits.sort(key=lambda e: e[0], reverse=True)
    out = src
    for s, e, r in edits:
        out = out[:s] + r + out[e:]
    return out


def rel_import(f):
    return '../' * (f.count('/') - 1) + 'i18n.dart'


total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f in SKIP:
        continue
    src = open(f, encoding='utf-8').read()
    new = scan(src)
    if new == src:
        continue
    n = new.count("T('") - src.count("T('")
    if 'i18n.dart' not in new:
        lines = new.split('\n')
        idx = max(i for i, l in enumerate(lines) if l.startswith('import '))
        lines.insert(idx + 1, "import '%s';" % rel_import(f))
        new = '\n'.join(lines)
    open(f, 'w', encoding='utf-8').write(new)
    print(f, n)
    total += n
print('TOTAL', total)
