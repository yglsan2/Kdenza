import io, sys
sys.path.insert(0, '_tools2')

def esc(s):
    # on n'échappe QUE les apostrophes : les backslashes du source (ex. \n) doivent rester tels quels
    # pour compiler vers la même chaîne que le littéral T('...') côté code
    return s.replace("'", "\\'").replace('\r', '')

merged = {}
for p in ['en_p1', 'en_p2', 'en_p3', 'en_p4', 'en_p5', 'en_p6', 'en_p7']:
    mod = __import__(p)
    merged.update(mod.M)

out = io.open('lib/i18n_en4.dart', 'w', encoding='utf-8')
out.write('/// Traductions anglaises (lot D) — données affichées (catalogue, sons, thèmes,\n')
out.write('/// emojis, jargon, régions) et derniers libellés de vues. Fusionné dans [enLiterals].\n')
out.write('library i18n_en4;\n\n')
out.write('const Map<String, String> enLiteralsD = {\n')
for k in sorted(merged):
    out.write("  '%s': '%s',\n" % (esc(k), esc(merged[k])))
out.write('};\n')
out.close()
print('en4 entries:', len(merged))
