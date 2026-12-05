import io
p = "lib/models.dart"
s = io.open(p, encoding="utf-8").read()
i = s.index("/// Liste des occurrences")
s = s[:i].rstrip() + "\n"
io.open(p, "w", encoding="utf-8", newline="").write(s)
print("ok", len(s))
