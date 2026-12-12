# -*- coding: utf-8 -*-
"""Génère lib/fun/fun_en.dart à partir des parties FR->EN de _tools2/fun_en_parts/."""
import os, glob, json

ROOT = "C:/Users/Super/Kdanz"
SRC = "C:/tmp/fun_clean.txt"
OUT = os.path.join(ROOT, "lib/fun/fun_en.dart")
PARTS_DIR = os.path.join(ROOT, "_tools2/fun_en_parts")

def unescape(t):
    return t.replace("\\'", "'").replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")

keys = []
with open(SRC, encoding="utf-8") as fh:
    for line in fh:
        line = line.rstrip("\r\n")
        if line:
            keys.append(unescape(line))

D = {}
for p in sorted(glob.glob(os.path.join(PARTS_DIR, "part*.py"))):
    ns = {}
    with open(p, encoding="utf-8") as fh:
        exec(compile(fh.read(), p, "exec"), ns)
    D.update(ns["PART"])

# identity for non-translatable template fragments + libellés UI gérés par T() + logs
sheet_src = open(os.path.join(ROOT, "lib/fun/fun_sheet.dart"), encoding="utf-8").read()
auto = []
for k in keys:
    if ("${" in k) or ("locFun(" in k) or ("fun_sheet" in k) or k.startswith("« ") \
       or ("T('" + k.replace("'", "\\'") + "'") in sheet_src:
        D.setdefault(k, k)
        auto.append(k)

missing = [k for k in keys if k not in D]

def dart_str(s):
    out = []
    for ch in s:
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "$":
            out.append("\\$")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\t":
            out.append("\\t")
        else:
            out.append(ch)
    return '"' + "".join(out) + '"'

lines = []
lines.append("// Fichier généré par _tools2/gen_fun_en.py — ne pas éditer à la main.")
lines.append("// Table FR -> EN du mode fun (horoscope + gâteaux de chance).")
lines.append("import '../i18n.dart' show gLocale;")
lines.append("")
lines.append("const Map<String, String> funEn = {")
entries = sorted("%s: %s," % (dart_str(k), dart_str(D[k])) for k in D)
# emballe les entrées sur des lignes de ~110 caractères pour compacter le source
buf = "  "
for e in entries:
    if len(buf) + len(e) + 1 > 110:
        lines.append(buf.rstrip())
        buf = "  "
    buf += e + " "
lines.append(buf.rstrip())
lines.append("};")
lines.append("")
lines.append("/// Localise un littéral du mode fun selon la langue active (repli sur le FR).")
lines.append("String locFun(String fr) => gLocale == 'en' ? (funEn[fr] ?? fr) : fr;")
lines.append("")

os.makedirs(os.path.dirname(OUT), exist_ok=True)
with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
    fh.write("\n".join(lines))

with open("C:/tmp/fun_missing.txt", "w", encoding="utf-8") as fh:
    for m in missing:
        fh.write(m.replace("\n", "\\n") + "\n")

print("KEYS:", len(keys), "DICT:", len(D), "AUTO:", len(auto), "MISSING:", len(missing))
