src = open('lib/views/week_view.dart', encoding='utf-8').read()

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
            i += 2 if src[i] == '\\' else 1
        i += 1
        continue
    if c == '/' and i + 1 < n and src[i + 1] == '/':
        while i < n and src[i] != '\n':
            i += 1
        continue
    if c.isalpha() or c == '_':
        j = i
        while j < n and (src[j].isalnum() or src[j] == '_'):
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
        if not c.isspace() and c != ',':
            pending = False
            pendingPos = -1
    i += 1

for probe in ["Text('toucher pour aujourd", "Aucune activité cette semaine"]:
    p = src.find(probe)
    print(probe[:25], 'pos', p, 'kw', inConstKw[p] if p >= 0 else '-')
    if p >= 0:
        print('   ctx:', repr(src[max(0, p - 100):p + 20]))
