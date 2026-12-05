import io
# store.dart : declare le global
p = 'lib/store.dart'
s = io.open(p, encoding='utf-8').read()
s = s.replace("const String kStorageKey = 'agenda_libre_v1';",
              "const String kStorageKey = 'agenda_libre_v1';\n\n/// Store global de l'app (initialisé dans main.dart).\nlate final PlannerStore store;")
io.open(p, 'w', encoding='utf-8', newline='').write(s)

# main.dart : plus de déclaration locale
p = 'lib/main.dart'
s = io.open(p, encoding='utf-8').read()
s = s.replace("final _notifications = FlutterLocalNotificationsPlugin();\nlate final PlannerStore store;\n",
              "final _notifications = FlutterLocalNotificationsPlugin();\n")
io.open(p, 'w', encoding='utf-8', newline='').write(s)

# week_view.dart : import store.dart au lieu de main.dart
p = 'lib/views/week_view.dart'
s = io.open(p, encoding='utf-8').read()
s = s.replace("import '../main.dart' show store;\n", "")
io.open(p, 'w', encoding='utf-8', newline='').write(s)
print('ok')
