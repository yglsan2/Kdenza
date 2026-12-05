import io
p = 'lib/models.dart'
raw = io.open(p, encoding='utf-8', newline='').read()
nl = '\r\n' if '\r\n' in raw else '\n'
s = raw.replace('\r\n', '\n')
start = s.index('class Recurrence {')
end = s.index('/// Catégorie colorée')
new_class = '''class Recurrence {
  const Recurrence({
    this.freq = RecurrenceFreq.none,
    this.interval = 1,
    this.weekdays = const [],
    this.monthlyMode = MonthlyMode.dayOfMonth,
    this.nth = 1,
    this.monthDay = 1,
    this.endDate,
    this.count,
  });

  final RecurrenceFreq freq;
  final int interval;
  final List<int> weekdays;
  final MonthlyMode monthlyMode;
  final int nth;
  final int monthDay;
  final DateTime? endDate;
  final int? count;

  bool get isNone => freq == RecurrenceFreq.none;

  Recurrence copyWith({
    RecurrenceFreq? freq,
    int? interval,
    List<int>? weekdays,
    MonthlyMode? monthlyMode,
    int? nth,
    int? monthDay,
    DateTime? endDate,
    int? count,
  }) {
    return Recurrence(
      freq: freq ?? this.freq,
      interval: interval ?? this.interval,
      weekdays: weekdays ?? this.weekdays,
      monthlyMode: monthlyMode ?? this.monthlyMode,
      nth: nth ?? this.nth,
      monthDay: monthDay ?? this.monthDay,
      endDate: endDate ?? this.endDate,
      count: count ?? this.count,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'freq': freq.index,
      'interval': interval,
      'weekdays': weekdays,
      'monthlyMode': monthlyMode.index,
      'nth': nth,
      'monthDay': monthDay,
      'endDate': endDate?.toIso8601String(),
      'count': count,
    };
  }

  factory Recurrence.fromJson(Map<String, dynamic> j) {
    return Recurrence(
      freq: RecurrenceFreq.values[(j['freq'] as int).clamp(0, RecurrenceFreq.values.length - 1)],
      interval: (j['interval'] as int?) ?? 1,
      weekdays: ((j['weekdays'] as List?) ?? const []).map((e) => e as int).toList(),
      monthlyMode: MonthlyMode.values[((j['monthlyMode'] as int?) ?? 0).clamp(0, MonthlyMode.values.length - 1)],
      nth: (j['nth'] as int?) ?? 1,
      monthDay: (j['monthDay'] as int?) ?? 1,
      endDate: j['endDate'] == null ? null : DateTime.tryParse(j['endDate'] as String),
      count: j['count'] as int?,
    );
  }
}

'''
s = s[:start] + new_class + s[end:]
io.open(p, 'w', encoding='utf-8', newline='').write(s.replace('\n', nl))
print('ok')
