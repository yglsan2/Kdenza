import io
p = 'lib/models.dart'
raw = io.open(p, encoding='utf-8', newline='').read()
nl = '\r\n' if '\r\n' in raw else '\n'
s = raw.replace('\r\n', '\n')
old = "        daySpan: (j['daySpan'] as int?) ?? 7,\n      );\n\n  static String encode(Object? o) => jsonEncode(o);\n}"
new = "        daySpan: (j['daySpan'] as int?) ?? 7,\n      );\n  }\n}"
assert old in s
s = s.replace(old, new, 1)
io.open(p, 'w', encoding='utf-8', newline='').write(s.replace('\n', nl))
print('ok')
