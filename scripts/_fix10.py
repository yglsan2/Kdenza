import io
p = 'lib/recurrence.dart'
raw = io.open(p, encoding='utf-8', newline='').read()
nl = '\r\n' if '\r\n' in raw else '\n'
s = raw.replace('\r\n', '\n')
old = """  final start = DateTime(e.date.year, e.date.month, e.date.day);
  final rangeBegin = DateTime(rangeStart.year, rangeStart.month, rangeStart.day);
  final rangeEndDay = DateTime(rangeEnd.year, rangeEnd.month, rangeEnd.day);
  final endLimit = rangeEndDay.isAfter(start) ? rangeEndDay : start;
  var count = 0;
  final endDate = e.recurrence.endDate;
  final maxCount = e.recurrence.count;
  for (var cursor = start; !cursor.isAfter(endLimit); cursor = cursor.add(const Duration(days: 1))) {"""
new = """  final start = DateTime(e.date.year, e.date.month, e.date.day);
  final rangeBegin = DateTime(rangeStart.year, rangeStart.month, rangeStart.day);
  final rangeEndDay = DateTime(rangeEnd.year, rangeEnd.month, rangeEnd.day);
  if (rangeEndDay.isBefore(start)) return out;
  var count = 0;
  final endDate = e.recurrence.endDate;
  final maxCount = e.recurrence.count;
  for (var cursor = start; !cursor.isAfter(rangeEndDay); cursor = DateTime(cursor.year, cursor.month, cursor.day).add(const Duration(days: 1))) {"""
assert old in s
s = s.replace(old, new, 1)
io.open(p, 'w', encoding='utf-8', newline='').write(s.replace('\n', nl))
print('ok')
