import io

def edit(path, subs):
    raw = io.open(path, encoding='utf-8', newline='').read()
    nl = '\r\n' if '\r\n' in raw else '\n'
    s = raw.replace('\r\n', '\n')
    for old, new in subs:
        old = old.replace('\n', '\n')
        assert old in s, f"NOT FOUND in {path}: {old[:60]!r}"
        s = s.replace(old, new, 1)
    io.open(path, 'w', encoding='utf-8', newline='').write(s.replace('\n', nl))

edit('lib/recurrence.dart', [(
    "      return years % r.interval == 0 && d.month == s.month && d.day == s.day;\n  }\n}",
    "      return years % r.interval == 0 && d.month == s.month && d.day == s.day;\n  }\n  return false;\n}",
)])

edit('lib/views/event_editor.dart', [(
    "    final s = widget.store.settings;\n    final isTask = !_timed;\n",
    "    final s = widget.store.settings;\n",
)])

edit('lib/views/month_view.dart', [(
    "import '../models.dart';\nimport '../store.dart';",
    "import '../store.dart';",
)])

edit('test/app_test.dart', [(
    "await tester.pumpWidget(const MaterialApp(home: _ShellProbe()));",
    "await tester.pumpWidget(MaterialApp(home: _ShellProbe()));",
)])
print('ok')
