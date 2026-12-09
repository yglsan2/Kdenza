"""Bibliothèque commune aux scripts d'i18n Kdenza.

Source de vérité : les littéraux FR écrits dans T('...') dans lib/ (hors fichiers i18n*)
+ les clés nommées t('...') du bloc 'fr' de lib/i18n.dart.
Chaque langue X vit dans lib/i18n_<code>.dart (map <code>Literals).
Repli à l'exécution : X -> en -> fr (jamais de crash).
"""
import re, glob, io, sys, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SKIP_PREFIX = 'lib/i18n'
SKIP_FILES = {'lib/emojis.dart', 'lib/products_catalog.dart', 'lib/product_suggestions.dart',
              'lib/dev_jargon.dart', 'lib/assistant/ai_client.dart'}

LIT = re.compile(r"T\(\s*'((?:[^'\\]|\\.)*)'")


def fr_literals():
    """Tous les littéraux FR actuellement enveloppés dans T('...') dans lib/."""
    lits = {}
    for f in glob.glob(os.path.join(ROOT, 'lib/**/*.dart'), recursive=True):
        f = f.replace('\\', '/')
        rel = f[len(ROOT) + 1:]
        if rel.startswith('lib/i18n') or rel in SKIP_FILES:
            continue
        src = io.open(f, encoding='utf-8').read()
        for m in LIT.finditer(src):
            lits.setdefault(m.group(1).replace('\\\\', '\\'), rel)
    return lits


def named_keys_for(code):
    """Clés t('...') du bloc '<code>' du map strings de lib/i18n.dart."""
    src = io.open(os.path.join(ROOT, 'lib/i18n.dart'), encoding='utf-8').read()
    m = re.search(r"'%s':\s*\{" % re.escape(code), src)
    if not m:
        return set()
    end = src.find("\n  },", m.start())
    block = src[m.start(): end if end != -1 else len(src)]
    keys = set(re.findall(r"'((?:[^'\\]|\\.)*)'\s*:", block))
    keys.discard(code)
    return keys


def fr_named_keys():
    return named_keys_for('fr')


def unescape(s):
    return s.replace('\\\\', '\\').replace("\\'", "'").replace('\\n', '\n')


def esc_dart(s):
    return s.replace('\\', '\\\\').replace("'", "\\'").replace('\n', '\\n').replace('\r', '')


def locale_table(code):
    """Clés présentes dans la table d'une langue. 'en' = fusion de tous les i18n_en*.dart."""
    if code == 'en':
        keys = set()
        for f in glob.glob(os.path.join(ROOT, 'lib', 'i18n_en*.dart')):
            keys |= set(re.findall(r"'((?:[^'\\]|\\.)*)'\s*:", io.open(f, encoding='utf-8').read()))
        return keys
    p = os.path.join(ROOT, 'lib', 'i18n_%s.dart' % code)
    if not os.path.exists(p):
        return set()
    return set(re.findall(r"'((?:[^'\\]|\\.)*)'\s*:", io.open(p, encoding='utf-8').read()))
