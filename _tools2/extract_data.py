import re, io, json

out = io.open('_tools2/data_strings.json', 'w', encoding='utf-8')
data = {}

def add(group, s):
    data.setdefault(group, {})
    if s and len(s) >= 2 and s not in data[group]:
        data[group][s] = ''

FR = re.compile(r"[éèêëàâäôöùûüçÉÈÊËÀÂÄÔÖÙÛÜÇœŒ’]|[A-ZÀ-Ü]")

# catalogue : ProductCategory('emoji', 'Nom', ['p1', 'p2', ...])
src = open('lib/products_catalog.dart', encoding='utf-8').read()
for m in re.finditer(r"ProductCategory\(\s*'[^']*',\s*'((?:[^'\\]|\\.)*)',\s*\[(.*?)\]", src, re.S):
    add('catalogCat', m.group(1))
    for p in re.finditer(r"'((?:[^'\\]|\\.)*)'", m.group(2)):
        add('catalog', p.group(1))

src = open('lib/product_suggestions.dart', encoding='utf-8').read()
for m in re.finditer(r"'((?:[^'\\]|\\.)*)'", src):
    v = m.group(1)
    if re.search(r"[éèêëàâäôöùûüçœŒ’]", v) and len(v) >= 2:
        add('suggestions', v)

src = open('lib/dev_jargon.dart', encoding='utf-8').read()
for m in re.finditer(r"label:\s*'((?:[^'\\]|\\.)*)'", src):
    add('jargon', m.group(1))

src = open('lib/sounds.dart', encoding='utf-8').read()
m = re.search(r"availableSounds\s*=\s*<String, String>\{(.*?)\n\};", src, re.S)
if m:
    for mm in re.finditer(r"'([^']+)':\s*'((?:[^'\\]|\\.)*)'", m.group(1)):
        add('soundNames', mm.group(2))

src = open('lib/palette.dart', encoding='utf-8').read()
for m in re.finditer(r"<int, String>\{(.*?)\n  \};", src, re.S):
    for mm in re.finditer(r"'((?:[^'\\]|\\.)*)'", m.group(1)):
        add('pageThemes', mm.group(1))
for m in re.finditer(r"name:\s*'((?:[^'\\]|\\.)*)'", src):
    full = m.group(1)
    add('appTheme', full)
    if ' — ' in full:
        add('appThemeName', full.split(' — ')[0])
        add('appThemeDesc', full.split(' — ')[1])
add('pageThemes', 'Personnalisé')

src = open('lib/emojis.dart', encoding='utf-8').read()
m = re.search(r"emojiCategories\s*=\s*<String, List<String>>\{(.*?)\n\};", src, re.S)
if m:
    for mm in re.finditer(r"^\s*'((?:[^'\\]|\\.)*)':\s*\[", m.group(1), re.M):
        add('emojiCat', mm.group(1))
add('emojiCat', 'Récents')

src = open('lib/views/settings_view.dart', encoding='utf-8').read()
m = re.search(r"items: const \[([^\]]*)\]", src)
if m:
    for mm in re.finditer(r"'((?:[^'\\]|\\.)*)'", m.group(1)):
        add('regions', mm.group(1))

json.dump(data, out, ensure_ascii=False, indent=1)
out.close()
for g, d in sorted(data.items()):
    print(g, len(d))
