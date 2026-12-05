import io, re
p = 'lib/models.dart'
raw = io.open(p, encoding='utf-8', newline='').read()
nl = '\r\n' if '\r\n' in raw else '\n'
s = raw.replace('\r\n', '\n')

# Transforme chaque "factory X.fromJson(...) => X(" en corps bloc avec return,
# et ajoute l'accolade de fermeture manquante avant la fin de classe.
# Pattern simple : factory <Name>.fromJson(<params>) => <Name>(
pattern = re.compile(r"factory (\w+)\.fromJson\(([^)]*)\) => \1\(")
s2, n = pattern.subn(r"factory \1.fromJson(\2) {\n    return \1(", s)
print('factories converties:', n)
# Pour chacune, l'ancien ");\n}" de fin devient ");\n  }\n}" :
# on remplace chaque occurrence de "      );\n  }\n}" ... plus simple :
# chaque fromJson se termine par "      );\n}" (fin de classe) sauf le dernier.
# On compte les fromJson et on ajuste: on remplace "      );\n}" -> "      );\n  }\n}"
# uniquement pour ceux qui suivent un "return <Name>(".
parts = s2.split('      );\n}')
print('morceaux:', len(parts))
# reconstruit : pour chaque fromJson, fermer le corps de méthode avant la fin de classe
out = []
count = 0
for i, part in enumerate(parts):
    out.append(part)
    if i < len(parts) - 1:
        count += 1
        out.append('      );\n  }\n}')
s2 = ''.join(out)
io.open(p, 'w', encoding='utf-8', newline='').write(s2.replace('\n', nl))
print('ok')
