import io, re

TW = re.compile(r"T\('((?:[^'\\]|\\.)*)'\)")

# store.dart : defaultFavFoods + listes guessCourse = données -> retirer T()
p = 'lib/store.dart'
s = io.open(p, encoding='utf-8').read()
s = s.replace("List<String> defaultFavFoods() => const [", "List<String> defaultFavFoods() => [")
for anchor in ["List<String> defaultFavFoods()", "const entrees = [", "const desserts = ["]:
    i = s.find(anchor)
    if i == -1:
        continue
    j = s.find("];", i)
    seg = TW.sub(lambda m: "'" + m.group(1) + "'", s[i:j])
    s = s[:i] + seg + s[j:]
s = s.replace("const entrees = [", "final entrees = [").replace("const desserts = [", "final desserts = [")
io.open(p, 'w', encoding='utf-8').write(s)

# sounds.dart : uiSounds const -> final
p = 'lib/sounds.dart'
s = io.open(p, encoding='utf-8').read()
s = s.replace("const uiSounds = <String, String>{", "final uiSounds = <String, String>{")
io.open(p, 'w', encoding='utf-8').write(s)

# agenda_view.dart : TextSpan const avec T()
p = 'lib/views/agenda_view.dart'
s = io.open(p, encoding='utf-8').read()
s = s.replace("if (isToday) const TextSpan(text: T(", "if (isToday) TextSpan(text: T(")
io.open(p, 'w', encoding='utf-8').write(s)

# color_picker.dart : paramètre par défaut non-const
p = 'lib/views/color_picker.dart'
s = io.open(p, encoding='utf-8').read()
s = s.replace("  String title = T('Choisir une couleur'),\n}) {",
              "  String? title,\n}) {\n  final effectiveTitle = title ?? T('Choisir une couleur');")
s = s.replace("builder: (_) => _ColorPickerDialog(initial: initial, title: title),",
              "builder: (_) => _ColorPickerDialog(initial: initial, title: effectiveTitle),")
io.open(p, 'w', encoding='utf-8').write(s)
print('ok')
