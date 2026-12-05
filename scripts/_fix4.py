import io

def edit(path, subs):
    s = io.open(path, encoding='utf-8', newline='').read()
    for old, new in subs:
        assert old in s, f"NOT FOUND in {path}: {old[:60]!r}"
        s = s.replace(old, new, 1)
    io.open(path, 'w', encoding='utf-8', newline='').write(s)

edit('lib/models.dart', [(
    "  factory Recurrence.fromJson(Map<String, dynamic> j) => Recurrence(",
    "  factory Recurrence.fromJson(Map<String, dynamic> j) {\n    return Recurrence(",
), (
    "        count: j['count'] as int?,\n      );\n}",
    "        count: j['count'] as int?,\n      );\n  }\n}",
)])

edit('lib/store.dart', [(
    "import 'package:flutter/foundation.dart';",
    "import 'package:flutter/foundation.dart' hide Category;",
), (
    "        androidScheduleMode: AndroidScheduleMode.inexact,\n      );",
    "        androidScheduleMode: AndroidScheduleMode.inexact,\n        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,\n      );",
)])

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
