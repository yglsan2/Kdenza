import re, glob, io, sys
sys.path.insert(0, '_tools2')
from lex import string_spans

# Cible : tooltip: '...' — enveloppe chaque fragment statique un peu long dans T()
# (un tooltip FR contient quasi toujours un espace et des mots courants)
FRWORDS = re.compile(r"[éèêëàâäôöùûüçœ’]|\b(le|la|les|de|des|du|une|un|et|ou|pour|dans|sur|avec|sans|au|aux|ce|cet|cette|vous|votre|son|sa|ses|est|sont|choisir|ajouter|supprimer|éditer|créer|régler|durée|titre|min|fin|ouvre|permet|affiche|définir|activer|désactiver|lequel|laquelle|quand|si|ne|pas|plus|tout|tous|ici|là)\b", re.I)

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
            parts.append(('e', inner[i:j+1]))
            i = j + 1
            continue
        if inner[i] == '$' and i + 1 < n and (inner[i+1].isalpha() or inner[i+1] == '_'):
            j = i + 1
            while j < n and (inner[j].isalnum() or inner[j] == '_'):
                j += 1
            parts.append(('t', buf)); buf = ''
            parts.append(('e', inner[i:j]))
            i = j
            continue
        buf += inner[i]
        i += 1
    parts.append(('t', buf))
    return parts

total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n') or f in ('lib/emojis.dart', 'lib/products_catalog.dart', 'lib/product_suggestions.dart', 'lib/dev_jargon.dart', 'lib/assistant/ai_client.dart'):
        continue
    src = open(f, encoding='utf-8').read()
    com, spans = string_spans(src)
    edits = []
    for a, b, q, ia, ib in spans:
        if any(com[k] for k in range(a, b)):
            continue
        # le littéral doit être précédé de 'tooltip:' (éventuellement sur la même ligne)
        pre = src[max(0, a-12):a]
        if 'tooltip:' not in pre:
            continue
        if src[max(0,a-3):a].endswith('T('):
            continue
        inner = src[ia:ib]
        if not FRWORDS.search(inner):
            continue
        if '$' not in inner:
            edits.append((a, b, 'T(' + q + inner + q + ')'))
            continue
        parts = split_interp(inner)
        new_inner = ''
        changed = False
        for kind, val in parts:
            if kind == 'e':
                new_inner += val
                continue
            if FRWORDS.search(val) and len(val.strip()) >= 3:
                frag = val.replace("'", "\\'") if q == '"' else val
                new_inner += "${T('" + frag + "')}"
                changed = True
            else:
                new_inner += val
        if changed:
            edits.append((a, b, q + new_inner + q))
    if not edits:
        continue
    edits.sort(reverse=True)
    out = src
    for a, b, rep in edits:
        out = out[:a] + rep + out[b:]
    if not re.search(r"^import\s+'[^']*i18n\.dart';", out, re.M):
        lines = out.split('\n')
        imports = [i for i, l in enumerate(lines) if l.startswith('import ')]
        rel = '../' * (f.count('/') - 1) + 'i18n.dart'
        lines.insert(imports[-1] + 1 if imports else 1, "import '%s';" % rel)
        out = '\n'.join(lines)
    open(f, 'w', encoding='utf-8').write(out)
    print(f, len(edits))
    total += len(edits)
print('TOTAL', total)
