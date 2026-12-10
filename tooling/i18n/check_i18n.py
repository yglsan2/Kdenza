#!/usr/bin/env python3
# check_i18n.py — vérifications AUTOMATIQUES de la couche i18n (FR-first).
# Usage : py -3 tooling/i18n/check_i18n.py   (exit 1 si violation)
# Couvre 5 classes de bugs vues sur Kdenza :
#  1. T('...') sans traduction dans les tables de la langue cible
#  2. libellés de listes const de données (Jargon(...)) sans traduction
#  3. T() dans une DÉCLARATION (static final / late final / final ... = [...]) → locale figée
#  4. T() sur une CLÉ DE STOCKAGE (var slots/keys/kind + T('matin')…) → casse la persistance
#  5. TextEditingController(text: <champ stocké>) sans T() ; sauvegarde de nom sans canonicalFr
import re, glob, sys, io, os

ROOT = os.environ.get('I18N_ROOT', os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..')))
os.chdir(ROOT)
errors = []

def err(msg):
    errors.append(msg)
    print('VIOLATION:', msg)

# ---------- 1. couverture des T() ----------
LIT = r"'(?:[^'\\$]|\\.)*'"
lits = {}
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    for m in re.finditer(r"T\(\s*(" + LIT + r")", src):
        lits.setdefault(m.group(1)[1:-1].replace('\\\\', '\\'), f)
en = ''
for f in glob.glob('lib/i18n_en*.dart'):
    en += open(f, encoding='utf-8').read()
have = set(k.replace('\\\\', '\\') for k in re.findall(r"'((?:[^'\\]|\\.)*)'\s*:", en))
missing = sorted(l for l in lits if l not in have)
if missing:
    err('T() sans traduction EN: %d (ex. %s)' % (len(missing), missing[:3]))
else:
    print('OK 1. couverture T(): %d libellés, 0 manquante' % len(lits))

# ---------- 2. libellés de listes const de données ----------
if os.path.exists('lib/dev_jargon.dart'):
    src = open('lib/dev_jargon.dart', encoding='utf-8').read()
    labels = set(re.findall(r"Jargon\('[^']*',\s*'((?:[^'\\]|\\.)*)'\)", src))
    labels |= set(re.findall(r"JargonGroup\('((?:[^'\\]|\\.)*)'", src))
    labels |= set(re.findall(r"JargonCategory\('[^']*',\s*'((?:[^'\\]|\\.)*)'", src))
    labels = {l.replace("\\'", "'") for l in labels}
    miss = sorted(l for l in labels if l not in have)
    if miss:
        err('libellés de données sans traduction EN: %s' % miss[:5])
    else:
        print('OK 2. jargon/données: %d libellés, 0 manquant' % len(labels))

# ---------- 3. T() dans une déclaration (locale figée au 1er accès) ----------
# seulement les déclarations VRAIMENT gelées : top-level (colonne 0) ou static/late final
DECL = re.compile(r"^(?:static\s+|late\s+)?final\s+[^=]*=\s*\[|(?:static|late)\s+final\s+[^=]*=\s*\[", re.M)
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    for m in DECL.finditer(src):
        # Cherche T('...') dans les 400 caractères suivant la déclaration de liste
        chunk = src[m.start():m.start() + 400]
        if re.search(r"T\('[^']*'\)", chunk):
            line = src[:m.start()].count('\n') + 1
            err('%s:%d  T() dans une déclaration final [...] → locale figée, mettre le FR canonique' % (f, line))

# ---------- 4. T() sur une clé de stockage ----------
KEYVAR = re.compile(r"(?:slots|keys|kinds|categories_keys)\s*=\s*\[[^\]]*T\(", re.I)
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    for m in KEYVAR.finditer(src):
        line = src[:m.start()].count('\n') + 1
        err("%s:%d  T() appliqué à une variable de clés de stockage (%s) → persistance cassée en EN" % (f, line, m.group(0)[:40]))

# ---------- 5. champs remplis avec une donnée stockée sans T(), saves sans canonicalFr ----------
CTRL = re.compile(r"TextEditingController\(text:\s*([^)]+)\)")
STORED = re.compile(r"\.(name|Goal|profileName\w*|weekGoalFor)")
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    for m in CTRL.finditer(src):
        expr = m.group(1)
        if STORED.search(expr) and 'T(' not in expr:
            line = src[:m.start()].count('\n') + 1
            err('%s:%d  TextEditingController(text: %s) sans T() → champ en FR quand EN' % (f, line, expr.strip()[:40]))
SAVE = re.compile(r"(?:name|profileName\w*|setWeekGoal|setMonthGoal|addShop|addHabit|addCustomProduct)[^\n]*?\.text(?:\.trim\(\))?\)?[,)]")
for f in glob.glob('lib/**/*.dart', recursive=True):
    f = f.replace('\\', '/')
    if f.startswith('lib/i18n'):
        continue
    src = open(f, encoding='utf-8').read()
    for line_no, line in enumerate(src.split('\n'), 1):
        if '.text' in line and re.search(r"name:|Goal\(|addShop\(|addHabit\(|addCustomProduct\(", line) and 'canonicalFr' not in line and 'T(' not in line:
            err('%s:%d  sauvegarde d’un nom sans canonicalFr: %s' % (f, line_no, line.strip()[:60]))

print()
if errors:
    print('%d VIOLATION(S)' % len(errors))
    sys.exit(1)
print('check_i18n: tout est vert')
