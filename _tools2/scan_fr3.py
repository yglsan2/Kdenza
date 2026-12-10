import re, glob, io, sys
sys.path.insert(0, '_tools2')
from lex import string_spans

FR = re.compile(r"[éèêëàâäôöùûüçÉÈÊËÀÂÄÔÖÙÛÜÇœŒ’]")
SKIP = ('lib/i18n', 'lib/emojis.dart', 'lib/products_catalog.dart', 'lib/product_suggestions.dart', 'lib/dev_jargon.dart', 'lib/assistant/ai_client.dart')

out = io.open('_tools2/fr_code3.txt', 'w', encoding='utf-8')
total = 0
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith(SKIP[:1]) or f in SKIP[1:]:
        continue
    src = open(f, encoding='utf-8').read()
    com, spans = string_spans(src)
    for a, b, q, ia, ib in spans:
        if any(com[k] for k in range(a, min(b, len(com)))):
            continue
        inner = src[ia:ib]
        if src[max(0, a-3):a].endswith('T('):
            continue
        if not FR.search(inner):
            continue
        # ignorer : classes de regex, préfixes de log, lignes de log
        if inner.startswith('[') or inner.startswith('^'):
            continue
        line_start = src.rfind('\n', 0, a) + 1
        nl = src.find('\n', a)
        line = src[line_start: nl if nl != -1 else len(src)]
        if re.match(r'^[a-zA-Z_][a-zA-Z0-9_ ]*:\s', inner):
            continue
        if 'debugPrint' in line or 'print(' in line or 'log(' in line:
            continue
        # chaînes purement dans des interpolations déjà traduites ou sans intérêt UI (ex. 'àâä' déjà exclu)
        line_no = src[:a].count('\n') + 1
        total += 1
        out.write('%s:%d\t%s\n' % (f, line_no, inner[:130]))
out.close()
print('FR restants (hors T(), data, logs, regex):', total)
