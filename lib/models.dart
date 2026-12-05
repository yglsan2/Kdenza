import 'dart:convert';

/// Fréquence de récurrence d'un événement.
enum RecurrenceFreq { none, daily, weekly, monthly, yearly }

/// Mode de récurrence mensuelle : le même jour du mois, ou le n-ième jour
/// de la semaine du mois (ex. « 2e mardi »).
enum MonthlyMode { dayOfMonth, nthWeekday }

class Recurrence {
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

/// Catégorie colorée (perso, pro, famille…), couleur libre.
class Category {
  const Category({required this.id, required this.name, required this.color});

  final String id;
  final String name;
  final int color; // ARGB

  Category copyWith({String? name, int? color}) =>
      Category(id: id, name: name ?? this.name, color: color ?? this.color);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color};

  factory Category.fromJson(Map<String, dynamic> j) {
    return Category(
        id: j['id'] as String,
        name: j['name'] as String,
        color: (j['color'] as num).toInt(),
      );
  }
}

/// Événement / tâche planifié. `done` = case cochée (tâche accomplie).
class PlannerEvent {
  const PlannerEvent({
    required this.id,
    required this.title,
    required this.date, // jour de l'occurrence de référence
    this.startMinutes,
    this.endMinutes,
    this.categoryId,
    this.recurrence = const Recurrence(),
    this.reminderMinutes, // minutes avant le début ; null = pas de rappel
    this.done = false,
    this.note = '',
    this.customColor, // couleur propre à l'événement (null = couleur de la catégorie)
    this.emoji, // emoji facultatif affiché devant le titre (tâches façon planner)
  });

  final String id;
  final String title;
  final DateTime date;
  final int? startMinutes; // minutes depuis minuit
  final int? endMinutes;
  final String? categoryId;
  final Recurrence recurrence;
  final int? reminderMinutes;
  final bool done;
  final String note;
  final int? customColor;
  final String? emoji;

  bool get isTask => startMinutes == null;

  PlannerEvent copyWith({
    String? title,
    DateTime? date,
    int? startMinutes,
    int? endMinutes,
    String? categoryId,
    Recurrence? recurrence,
    int? reminderMinutes,
    bool? done,
    String? note,
    int? customColor,
    String? emoji,
  }) =>
      PlannerEvent(
        id: id,
        title: title ?? this.title,
        date: date ?? this.date,
        startMinutes: startMinutes ?? this.startMinutes,
        endMinutes: endMinutes ?? this.endMinutes,
        categoryId: categoryId ?? this.categoryId,
        recurrence: recurrence ?? this.recurrence,
        reminderMinutes: reminderMinutes ?? this.reminderMinutes,
        done: done ?? this.done,
        note: note ?? this.note,
        customColor: customColor ?? this.customColor,
        emoji: emoji ?? this.emoji,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': DateTime(date.year, date.month, date.day).toIso8601String(),
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
        'categoryId': categoryId,
        'recurrence': recurrence.toJson(),
        'reminderMinutes': reminderMinutes,
        'done': done,
        'note': note,
        'customColor': customColor,
        'emoji': emoji,
      };

  factory PlannerEvent.fromJson(Map<String, dynamic> j) {
    return PlannerEvent(
        id: j['id'] as String,
        title: j['title'] as String,
        date: DateTime.parse(j['date'] as String),
        startMinutes: j['startMinutes'] as int?,
        endMinutes: j['endMinutes'] as int?,
        categoryId: j['categoryId'] as String?,
        recurrence: Recurrence.fromJson(j['recurrence'] as Map<String, dynamic>),
        reminderMinutes: j['reminderMinutes'] as int?,
        done: j['done'] as bool? ?? false,
        note: j['note'] as String? ?? '',
        customColor: (j['customColor'] as num?)?.toInt(),
        emoji: j['emoji'] as String?,
      );
  }
}

/// Note libre « à ne pas oublier », sans date.
class NoteItem {
  const NoteItem({required this.id, required this.text, this.done = false, this.createdAt});

  final String id;
  final String text;
  final bool done;
  final DateTime? createdAt;

  NoteItem copyWith({String? text, bool? done}) =>
      NoteItem(id: id, text: text ?? this.text, done: done ?? this.done, createdAt: createdAt);

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'done': done,
        'createdAt': createdAt?.toIso8601String(),
      };

  factory NoteItem.fromJson(Map<String, dynamic> j) {
    return NoteItem(
        id: j['id'] as String,
        text: j['text'] as String,
        done: j['done'] as bool? ?? false,
        createdAt: j['createdAt'] == null ? null : DateTime.tryParse(j['createdAt'] as String),
      );
  }
}

/// Réglages de l'app — tout est gratuit, rien n'est verrouillé.
class PlannerSettings {
  const PlannerSettings({
    this.startOfWeek = 1, // 1 = lundi, 7 = dimanche
    this.darkMode = false,
    this.pageColor = 0xFFFFFDF7, // papier crème
    this.accentColor = 0xFFA855F7, // violet Aviniti : contours, boutons, cases cochées
    this.fontScale = 1.0,
    this.showWeekNumber = true,
    this.use24h = true,
    this.defaultReminderMinutes = 15,
    this.daySpan = 7, // vue semaine : 7, 4, 2 ou 1 jour(s) affiché(s)
    this.weekdayColors = const [], // 7 couleurs, index = weekday-1 (vide = défauts)
    this.fontFamily = '', // '' = police système
    this.appLockPin, // PIN 4 chiffres si verrouillage activé (null = pas de verrou)
    this.useBiometric = false, // empreinte / Windows Hello en plus du PIN
    this.snapMinutes = 30, // aimantation des blocs : 15, 30 ou 60 min
    this.weekBlockMode = true, // vue semaine par défaut = grille time-blocking (façon Aviniti)
    this.gridStartHour = 8, // grille time-blocking : de 8 h à 0 h (0 = journée complète 24 h)
  });

  final int startOfWeek;
  final bool darkMode;
  final int pageColor;
  final int accentColor;
  final double fontScale;
  final bool showWeekNumber;
  final bool use24h;
  final int defaultReminderMinutes;
  final int daySpan;
  final List<int> weekdayColors; // index = weekday-1 (lundi = 0)
  final String fontFamily;
  final String? appLockPin;
  final bool useBiometric;
  final int snapMinutes;
  final bool weekBlockMode;
  final int gridStartHour; // heure de début de la grille time-blocking (8 = 8 h → 0 h)

  /// Couleur du jour [weekday] (1=lundi…7=dimanche), défauts vifs façon Aviniti.
  int weekdayColor(int weekday) {
    if (weekdayColors.length == 7) return weekdayColors[weekday - 1];
    const def = <int>[
      0xFFE53935, // lundi - rouge
      0xFFFB8C00, // mardi - orange
      0xFFFDD835, // mercredi - jaune
      0xFF43A047, // jeudi - vert
      0xFF558B2F, // vendredi - vert kaki sombre
      0xFF1E88E5, // samedi - bleu
      0xFF8E24AA, // dimanche - violet
    ];
    return def[(weekday - 1) % 7];
  }

  PlannerSettings copyWith({
    int? startOfWeek,
    bool? darkMode,
    int? pageColor,
    int? accentColor,
    double? fontScale,
    bool? showWeekNumber,
    bool? use24h,
    int? defaultReminderMinutes,
    int? daySpan,
    List<int>? weekdayColors,
    String? fontFamily,
    String? appLockPin,
    bool? useBiometric,
    int? snapMinutes,
    bool? weekBlockMode,
    int? gridStartHour,
  }) =>
      PlannerSettings(
        startOfWeek: startOfWeek ?? this.startOfWeek,
        darkMode: darkMode ?? this.darkMode,
        pageColor: pageColor ?? this.pageColor,
        accentColor: accentColor ?? this.accentColor,
        fontScale: fontScale ?? this.fontScale,
        showWeekNumber: showWeekNumber ?? this.showWeekNumber,
        use24h: use24h ?? this.use24h,
        defaultReminderMinutes: defaultReminderMinutes ?? this.defaultReminderMinutes,
        daySpan: daySpan ?? this.daySpan,
        weekdayColors: weekdayColors ?? this.weekdayColors,
        fontFamily: fontFamily ?? this.fontFamily,
        appLockPin: appLockPin ?? this.appLockPin,
        useBiometric: useBiometric ?? this.useBiometric,
        snapMinutes: snapMinutes ?? this.snapMinutes,
        weekBlockMode: weekBlockMode ?? this.weekBlockMode,
        gridStartHour: gridStartHour ?? this.gridStartHour,
      );

  Map<String, dynamic> toJson() => {
        'startOfWeek': startOfWeek,
        'darkMode': darkMode,
        'pageColor': pageColor,
        'accentColor': accentColor,
        'fontScale': fontScale,
        'showWeekNumber': showWeekNumber,
        'use24h': use24h,
        'defaultReminderMinutes': defaultReminderMinutes,
        'daySpan': daySpan,
        'weekdayColors': weekdayColors,
        'fontFamily': fontFamily,
        'appLockPin': appLockPin,
        'useBiometric': useBiometric,
        'snapMinutes': snapMinutes,
        'weekBlockMode': weekBlockMode,
        'gridStartHour': gridStartHour,
        'settingsVersion': 3,
      };

  factory PlannerSettings.fromJson(Map<String, dynamic> j) {
    return PlannerSettings(
        startOfWeek: (j['startOfWeek'] as int?) ?? 1,
        darkMode: j['darkMode'] as bool? ?? false,
        pageColor: (j['pageColor'] as num?)?.toInt() ?? 0xFFFFFDF7,
        accentColor: (j['accentColor'] as num?)?.toInt() ?? 0xFF5B8DEF,
        fontScale: (j['fontScale'] as num?)?.toDouble() ?? 1.0,
        showWeekNumber: j['showWeekNumber'] as bool? ?? true,
        use24h: j['use24h'] as bool? ?? true,
        defaultReminderMinutes: (j['defaultReminderMinutes'] as int?) ?? 15,
        daySpan: (j['daySpan'] as int?) ?? 7,
        weekdayColors: ((j['weekdayColors'] as List?)?.map((e) => (e as num).toInt()).toList() ?? const []),
        fontFamily: (j['fontFamily'] as String?) ?? '',
        appLockPin: j['appLockPin'] as String?,
        useBiometric: j['useBiometric'] as bool? ?? false,
        snapMinutes: (j['snapMinutes'] as int?) ?? 30,
        weekBlockMode: (j['settingsVersion'] as int? ?? 1) >= 2
            ? (j['weekBlockMode'] as bool? ?? true)
            : true, // migration v2 : la grille time-blocking devient la vue par défaut
        gridStartHour: (j['gridStartHour'] as int?) ?? 8, // grille 8 h → 0 h façon Aviniti
      );
  }
}

/// Calcule les jours de la semaine contenant [date], selon le premier jour
/// de semaine choisi (lundi=1 … dimanche=7).
/// Aimante [minutes] sur la grille [snap] (15/30/60), borné à 0..1439.
int snapMinutesOf(int minutes, int snap) {
  final s = snap <= 0 ? 15 : snap;
  return (minutes / s).round() * s < 0 ? 0 : ((minutes / s).round() * s > 1439 ? 1439 : (minutes / s).round() * s);
}

DateTime startOfWeekFor(DateTime date, int startOfWeek) {
  final weekday = date.weekday; // 1=lundi … 7=dimanche
  final diff = (weekday - startOfWeek) % 7;
  return DateTime(date.year, date.month, date.day).subtract(Duration(days: diff));
}

/// Jours affichés en vue semaine selon [span] :
/// 7 = semaine complète, 5 = lun–ven, 3 = ven–sam–dim (VSD), 2 = sam–dim (week-end),
/// 1 = un seul jour. Les vues 5/3/2 sont ancrées sur le lundi de la semaine.
List<DateTime> visibleDaysFor(DateTime weekStart, int span, int startOfWeek) {
  final base = startOfWeekFor(weekStart, startOfWeek);
  final monday = startOfWeekFor(weekStart, 1);
  switch (span) {
    case 5:
      return List.generate(5, (i) => monday.add(Duration(days: i)));
    case 3:
      return List.generate(3, (i) => monday.add(Duration(days: 4 + i)));
    case 2:
      return List.generate(2, (i) => monday.add(Duration(days: 5 + i)));
    case 1:
      return [base];
    default:
      return List.generate(7, (i) => base.add(Duration(days: i)));
  }
}

/// Numéro de semaine ISO 8601.
int isoWeekNumber(DateTime date) {
  final monday = startOfWeekFor(date, 1);
  final thursday = monday.add(const Duration(days: 3));
  final firstThursday = DateTime(thursday.year, 1, 4);
  final firstMonday = startOfWeekFor(firstThursday, 1);
  return 1 + thursday.difference(firstMonday).inDays ~/ 7;
}
