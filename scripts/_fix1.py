import io
p = 'lib/store.dart'
s = io.open(p, encoding='utf-8').read()
s = s.replace(
    "import 'package:flutter_local_notifications/flutter_local_notifications.dart';",
    "import 'package:flutter_local_notifications/flutter_local_notifications.dart';\nimport 'package:timezone/data/latest.dart' as tz_data;\nimport 'package:timezone/timezone.dart' as tz;",
)
s = s.replace(
    "      await plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));",
    "      tz_data.initializeTimeZones();\n      await plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));",
)
s = s.replace(
    """  static dynamic _tzDateTime(DateTime dt) {
    // flutter_local_notifications expose TZDateTime via timeago… on reste
    // compatible sans import supplémentaire : conversion via fromMillisecondsSinceEpoch
    return dt;
  }""",
    """  static tz.TZDateTime _tzDateTime(DateTime dt) => tz.TZDateTime.from(dt, tz.local);""",
)
io.open(p, 'w', encoding='utf-8', newline='').write(s)
print('ok')
