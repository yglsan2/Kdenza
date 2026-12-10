import io
p = 'test/zz_integrations_test.dart'
lines = io.open(p, encoding='utf-8').read().split('\n')
new_line = "          final key = s.replaceAll('\\\\n', '\\n').replaceAll('\\n', '\\n');"
out = []
skip_next = False
for i, l in enumerate(lines):
    if 'final key = s.replaceAll' in l:
        out.append(new_line)
        # supprime les restes cassés éventuels (ligne suivante commençant par "').replaceAll" ou "', '")
        j = i + 1
        while j < len(lines) and (lines[j].strip().startswith("').replaceAll") or lines[j].strip().startswith("', '")):
            j += 1
        skip_until = j
        lines = lines[:i+1] + lines[j:]
        break
io.open(p, 'w', encoding='utf-8').write('\n'.join(lines))
print('done')
