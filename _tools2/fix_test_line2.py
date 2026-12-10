import io
p = 'test/zz_integrations_test.dart'
s = io.open(p, encoding='utf-8').read()
bs = chr(92)
# cible : les 2 lignes cassées autour de 'final key = s.replaceAll'
bad_start = s.find('final key = s.replaceAll')
assert bad_start != -1
bad_end = s.find("if (!enLiterals.containsKey(key))", bad_start)
assert bad_end != -1
good = ("final key = s.replaceAll('" + bs * 2 + "n', '" + bs + "n');\n          ")
s = s[:bad_start] + good + s[bad_end:]
io.open(p, 'w', encoding='utf-8').write(s)
print('fixed')
