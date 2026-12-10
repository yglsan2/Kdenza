import re, glob, io, sys
sys.path.insert(0, '_tools2')
from lex import string_spans

FR = re.compile(r"[éèêëàâäôöùûüçÉÈÊËÀÂÄÔÖÙÛÜÇœŒ’]")
SKIP_FILES = {'lib/i18n.dart', 'lib/i18n_en.dart', 'lib/i18n_en2.dart', 'lib/i18n_en3.dart', 'lib/i18n_en4.dart',
              'lib/emojis.dart', 'lib/products_catalog.dart', 'lib/product_suggestions.dart', 'lib/dev_jargon.dart',
              'lib/assistant/ai_client.dart'}  # prompt IA : à envoyer tel quel en FR


def has_i18n_import(src):
    return re.search(r"^import\s+'[^']*i18n\.dart';", src, re.M) is not None


def add_i18n_import(f, src):
    if has_i18n_import(src):
        return src
    lines = src.split('\n')
    imports = [i for i, l in enumerate(lines) if l.startswith('import ')]
    rel = '../' * (f.count('/') - 1) + 'i18n.dart'
    if imports:
        lines.insert(imports[-1] + 1, "import '%s';" % rel)
    else:
        # fichier sans import (ex. part) : insère après 'library;' ou en tête
        lib = next((i for i, l in enumerate(lines) if l.startswith('library')), 0)
        lines.insert(lib + 1, "import '%s';" % rel)
    return '\n'.join(lines)


# ---------- phase 1 : DateFormat('...', 'fr') -> gLocale ----------
PAT_DATE = re.compile(r"DateFormat\(\s*('[^']*')\s*,\s*'fr'\s*\)")
n1 = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    new, n = PAT_DATE.subn(r'DateFormat(\1, gLocale)', src)
    if n:
        new = add_i18n_import(f, new)
        open(f, 'w', encoding='utf-8').write(new)
        n1 += n
print('phase1 DateFormat:', n1)

# ---------- phase 2 : littéraux simples FR -> T('...') ----------
n2 = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f in SKIP_FILES or f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    com, spans = string_spans(src)
    edits = []
    for a, b, q, ia, ib in spans:
        if any(com[k] for k in range(a, b)):
            continue
        val = src[ia:ib]
        line_start = src.rfind('\n', 0, a) + 1
        nl = src.find('\n', a)
        line = src[line_start: nl if nl != -1 else len(src)]
        pre = src[max(0, a-3):a]
        if pre.endswith('T('):
            continue
        if '$' in val:
            continue
        if line.lstrip().startswith('import '):
            continue
        if val.startswith('[') or val.startswith('^'):
            continue
        if re.match(r'^[a-zA-Z_][a-zA-Z0-9_ ]*:\s', val):
            continue
        if not (FR.search(val) or (re.match(r'^[A-ZÀ-Þ]', val) and ' ' in val) or val in ('Focus', 'Appel', 'Perso', 'Sport', 'Lecture', 'Plat', 'Dessert', 'Entrée')):
            continue
        if 'debugPrint' in line or 'print(' in line:
            continue
        rest = src[b:b+4]
        if rest.lstrip().startswith(':'):
            continue
        edits.append((a, b, q + val + q))
    if not edits:
        continue
    edits.sort(reverse=True)
    out = src
    for a, b, lit in edits:
        out = out[:a] + 'T(' + lit + ')' + out[b:]
    out = add_i18n_import(f, out)
    open(f, 'w', encoding='utf-8').write(out)
    n2 += len(edits)
print('phase2 literals:', n2)

# ---------- phase 3 : fragments FR dans les interpolations ----------
def split_interp(inner):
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
                if ch in '\'"':
                    q2 = ch
                    j += 1
                    while j < n and inner[j] != q2:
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
            parts.append(('e', inner[i:j+1]))  # garde '${...}' tel quel
            i = j + 1
            continue
        if inner[i] == '$' and i + 1 < n and (inner[i+1].isalpha() or inner[i+1] == '_'):
            j = i + 1
            while j < n and (inner[j].isalnum() or inner[j] == '_'):
                j += 1
            parts.append(('t', buf)); buf = ''
            parts.append(('e', inner[i:j]))  # garde '$var'
            i = j
            continue
        buf += inner[i]
        i += 1
    parts.append(('t', buf))
    return parts


n3 = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f in SKIP_FILES or f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    com, spans = string_spans(src)
    edits = []
    for a, b, q, ia, ib in spans:
        if any(com[k] for k in range(a, b)):
            continue
        inner = src[ia:ib]
        if '$' not in inner:
            continue
        pre = src[max(0, a-3):a]
        if pre.endswith('T('):
            continue
        parts = split_interp(inner)
        new_inner = ''
        changed = False
        for kind, val in parts:
            if kind == 'e':
                new_inner += val
                continue
            if FR.search(val) and val.strip():
                frag = val.replace("'", "\\'") if q == '"' else val
                new_inner += "${T('" + frag + "')}"
                changed = True
            else:
                new_inner += val
        if not changed:
            continue
        edits.append((a, b, q + new_inner + q))
    if not edits:
        continue
    edits.sort(reverse=True)
    out = src
    for a, b, rep in edits:
        out = out[:a] + rep + out[b:]
    out = add_i18n_import(f, out)
    open(f, 'w', encoding='utf-8').write(out)
    n3 += len(edits)
print('phase3 interp:', n3)
