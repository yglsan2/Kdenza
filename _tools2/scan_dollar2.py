import re, glob, io, sys
sys.path.insert(0, '_tools2')
from lex import string_spans

FR = re.compile(r"[éèêëàâäôöùûüçÉÈÊËÀÂÄÔÖÙÛÜÇœŒ’]")
out = io.open('_tools2/dollar_fr2.txt', 'w', encoding='utf-8')
total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n') or f in ('lib/emojis.dart', 'lib/products_catalog.dart', 'lib/product_suggestions.dart', 'lib/dev_jargon.dart', 'lib/assistant/ai_client.dart'):
        continue
    src = open(f, encoding='utf-8').read()
    com, spans = string_spans(src)
    for a, b, q, ia, ib in spans:
        if any(com[k] for k in range(a, min(b, len(com)))):
            continue
        inner = src[ia:ib]
        if '$' not in inner:
            continue
        if src[max(0, a-3):a].endswith('T('):
            continue
        # ignore si tous les fragments FR sont déjà dans des T(...) internes
        stripped = re.sub(r"\$\{T\('[^']*'\)\}", '', inner)
        if not FR.search(stripped):
            continue
        line = src[:a].count('\n') + 1
        total += 1
        out.write('%s:%d\t%s\n' % (f, line, inner[:130]))
out.close()
print('restantes:', total)
