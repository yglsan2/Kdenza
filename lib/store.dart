import 'dart:convert';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'recurrence.dart';

const String kStorageKey = 'agenda_libre_v1';

/// Store global de l'app (initialisé dans main.dart).
late PlannerStore store; // réassignable dans les tests

/// Catégories par défaut, façon code couleur papier.
List<Category> defaultCategories() => const [
      Category(id: 'perso', name: 'Perso', color: 0xFF1E88E5),
      Category(id: 'pro', name: 'Pro', color: 0xFFFB8C00),
      Category(id: 'famille', name: 'Famille', color: 0xFF43A047),
      Category(id: 'sante', name: 'Santé', color: 0xFFE53935),
      Category(id: 'loisirs', name: 'Loisirs', color: 0xFF8E24AA),
      Category(id: 'divers', name: 'Divers', color: 0xFF90A4AE),
    ];

/// Store central : événements, notes, catégories, réglages + persistance
/// locale (100 % hors-ligne, aucun compte, aucune donnée envoyée ailleurs).
class PlannerStore extends ChangeNotifier {
  PlannerStore({FlutterLocalNotificationsPlugin? notifications})
      : _notifications = notifications {
    load();
  }

  final FlutterLocalNotificationsPlugin? _notifications;

  final List<PlannerEvent> events = [];
  final List<NoteItem> notes = [];
  final List<Category> categories = [];
  final Map<String, String> weekGoals = {}; // clé = lundi de la semaine (ISO)
  final List<int> recentColors = []; // dernières couleurs choisies dans le panneau
  PlannerSettings settings = const PlannerSettings();
  bool loaded = false;

  // ---------------------------------------------------------------- load/save

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(kStorageKey);
      if (raw != null && raw.isNotEmpty) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        settings = PlannerSettings.fromJson(j['settings'] as Map<String, dynamic>);
        categories
          ..clear()
          ..addAll((j['categories'] as List).map((e) => Category.fromJson(e as Map<String, dynamic>)));
        events
          ..clear()
          ..addAll((j['events'] as List).map((e) => PlannerEvent.fromJson(e as Map<String, dynamic>)));
        notes
          ..clear()
          ..addAll((j['notes'] as List).map((e) => NoteItem.fromJson(e as Map<String, dynamic>)));
        weekGoals
          ..clear()
          ..addAll((j['weekGoals'] as Map<String, dynamic>? ?? const {}).map((k, v) => MapEntry(k, v as String)));
        recentColors
          ..clear()
          ..addAll(((j['recentColors'] as List?) ?? const []).map((e) => (e as num).toInt()));
      }
    } catch (_) {
      // données corrompues : on repart proprement plutôt que de planter
    }
    if (categories.isEmpty) categories.addAll(defaultCategories());
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        kStorageKey,
        jsonEncode({
          'settings': settings.toJson(),
          'categories': categories.map((c) => c.toJson()).toList(),
          'events': events.map((e) => e.toJson()).toList(),
          'notes': notes.map((n) => n.toJson()).toList(),
          'weekGoals': weekGoals,
          'recentColors': recentColors,
        }),
      );
    } catch (_) {
      // échec d'écriture : on garde l'état en mémoire, on ne plante pas
    }
  }

  // ---------------------------------------------------------------- helpers

  Category? categoryOf(PlannerEvent e) {
    for (final c in categories) {
      if (c.id == e.categoryId) return c;
    }
    return null;
  }

  /// Événements (occurrences) d'un jour donné, triés : horaires d'abord
  /// par heure, puis tâches non cochées, puis cochées.
  List<PlannerEvent> eventsOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    final out = <PlannerEvent>[];
    for (final e in events) {
      if (occurrencesInRange(e, d, d).isNotEmpty) out.add(e);
    }
    out.sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      final sa = a.startMinutes ?? 25 * 60;
      final sb = b.startMinutes ?? 25 * 60;
      if (sa != sb) return sa.compareTo(sb);
      return a.title.compareTo(b.title);
    });
    return out;
  }

  List<PlannerEvent> eventsBetween(DateTime a, DateTime b) {
    final out = <PlannerEvent>[];
    for (final e in events) {
      for (final occ in occurrencesInRange(e, a, b)) {
        out.add(e.copyWith(date: occ));
      }
    }
    out.sort((x, y) {
      final c = x.date.compareTo(y.date);
      if (c != 0) return c;
      return (x.startMinutes ?? 25 * 60).compareTo(y.startMinutes ?? 25 * 60);
    });
    return out;
  }

  List<PlannerEvent> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    return events
        .where((e) => e.title.toLowerCase().contains(q) || e.note.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  // ---------------------------------------------------------------- events

  Future<void> addEvent(PlannerEvent e) async {
    events.add(e);
    await _scheduleReminder(e);
    await _save();
    notifyListeners();
  }

  Future<void> updateEvent(PlannerEvent e) async {
    final i = events.indexWhere((x) => x.id == e.id);
    if (i >= 0) events[i] = e;
    await _cancelReminder(e.id);
    await _scheduleReminder(e);
    await _save();
    notifyListeners();
  }

  Future<void> removeEvent(String id) async {
    events.removeWhere((x) => x.id == id);
    await _cancelReminder(id);
    await _save();
    notifyListeners();
  }

  Future<void> toggleDone(String id) async {
    final i = events.indexWhere((x) => x.id == id);
    if (i < 0) return;
    events[i] = events[i].copyWith(done: !events[i].done);
    await _save();
    notifyListeners();
  }

  /// Duplique un événement vers un autre jour (copier/déplacer façon planner).
  Future<void> moveEventTo(String id, DateTime newDay) async {
    final i = events.indexWhere((x) => x.id == id);
    if (i < 0) return;
    final e = events[i];
    events[i] = e.copyWith(date: DateTime(newDay.year, newDay.month, newDay.day));
    await _cancelReminder(id);
    await _scheduleReminder(events[i]);
    await _save();
    notifyListeners();
  }

  // ---------------------------------------------------------------- notes

  Future<void> addNote(String text) async {
    notes.insert(
      0,
      NoteItem(id: DateTime.now().millisecondsSinceEpoch.toString(), text: text, createdAt: DateTime.now()),
    );
    await _save();
    notifyListeners();
  }

  Future<void> toggleNote(String id) async {
    final i = notes.indexWhere((n) => n.id == id);
    if (i < 0) return;
    notes[i] = notes[i].copyWith(done: !notes[i].done);
    await _save();
    notifyListeners();
  }

  Future<void> removeNote(String id) async {
    notes.removeWhere((n) => n.id == id);
    await _save();
    notifyListeners();
  }

  // ---------------------------------------------------------------- categories

  Future<void> addCategory(Category c) async {
    categories.add(c);
    await _save();
    notifyListeners();
  }

  Future<void> updateCategory(Category c) async {
    final i = categories.indexWhere((x) => x.id == c.id);
    if (i >= 0) categories[i] = c;
    await _save();
    notifyListeners();
  }

  Future<void> removeCategory(String id) async {
    categories.removeWhere((c) => c.id == id);
    for (final e in events) {
      if (e.categoryId == id) {
        final i = events.indexOf(e);
        events[i] = e.copyWith(categoryId: null);
      }
    }
    await _save();
    notifyListeners();
  }

  // ---------------------------------------------------------------- settings

  Future<void> updateSettings(PlannerSettings s) async {
    settings = s;
    await _save();
    notifyListeners();
  }

  // ---------------------------------------------------------------- reminders

  Future<void> initNotifications() async {
    final plugin = _notifications;
    if (plugin == null || kIsWeb) return;
    try {
      tz_data.initializeTimeZones();
      await plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      await plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {
      // pas de notification si l'OS refuse : l'app continue sans
    }
  }

  int _notifId(String eventId) => eventId.hashCode & 0x7fffffff;

  Future<void> _scheduleReminder(PlannerEvent e) async {
    final plugin = _notifications;
    if (plugin == null || kIsWeb) return;
    if (e.reminderMinutes == null || e.startMinutes == null || e.done) return;
    try {
      final day = DateTime(e.date.year, e.date.month, e.date.day);
      final trigger = day.add(Duration(minutes: e.startMinutes! - e.reminderMinutes!));
      if (trigger.isBefore(DateTime.now())) return;
      await plugin.zonedSchedule(
        _notifId(e.id),
        'Rappel : ${e.title}',
        'Prévu à ${_fmtTime(e.startMinutes!)}',
        _tzDateTime(trigger),
        const NotificationDetails(android: AndroidNotificationDetails('rappels', 'Rappels', channelDescription: 'Rappels de vos événements')),
        androidScheduleMode: AndroidScheduleMode.inexact,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      // rappel non planifié : pas grave
    }
  }

  Future<void> _cancelReminder(String eventId) async {
    final plugin = _notifications;
    if (plugin == null || kIsWeb) return;
    try {
      await plugin.cancel(_notifId(eventId));
    } catch (_) {}
  }

  /// Mémorise une couleur récemment choisie (max 10, sans doublon).
  Future<void> addRecentColor(int c) async {
    recentColors.remove(c);
    recentColors.insert(0, c);
    if (recentColors.length > 10) recentColors.removeLast();
    await _save();
    notifyListeners();
  }

  // ---------------------------------------------------------------- objectifs de semaine

  String weekGoalFor(DateTime weekStart) {
    final key = DateTime(weekStart.year, weekStart.month, weekStart.day).toIso8601String();
    return weekGoals[key] ?? '';
  }

  Future<void> setWeekGoal(DateTime weekStart, String text) async {
    final key = DateTime(weekStart.year, weekStart.month, weekStart.day).toIso8601String();
    if (text.trim().isEmpty) {
      weekGoals.remove(key);
    } else {
      weekGoals[key] = text.trim();
    }
    await _save();
    notifyListeners();
  }

  // ---------------------------------------------------------------- backup JSON

  /// Sauvegarde complète (événements, notes, catégories, réglages, objectifs).
  String exportBackup() {
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'agenda_libre',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': settings.toJson(),
      'categories': categories.map((c) => c.toJson()).toList(),
      'events': events.map((e) => e.toJson()).toList(),
      'notes': notes.map((n) => n.toJson()).toList(),
      'weekGoals': weekGoals,
    });
  }

  /// Restaure une sauvegarde JSON (remplace l'état courant).
  Future<bool> importBackup(String raw) async {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      settings = PlannerSettings.fromJson(j['settings'] as Map<String, dynamic>);
      categories
        ..clear()
        ..addAll((j['categories'] as List).map((e) => Category.fromJson(e as Map<String, dynamic>)));
      events
        ..clear()
        ..addAll((j['events'] as List).map((e) => PlannerEvent.fromJson(e as Map<String, dynamic>)));
      notes
        ..clear()
        ..addAll((j['notes'] as List).map((e) => NoteItem.fromJson(e as Map<String, dynamic>)));
      weekGoals
        ..clear()
        ..addAll((j['weekGoals'] as Map<String, dynamic>? ?? const {}).map((k, v) => MapEntry(k, v as String)));
      await _save();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Import iCalendar : crée les événements dont l'UID n'existe pas déjà
  /// (pas de doublons). Renvoie le nombre d'événements importés.
  Future<int> importIcs(String content) async {
    var added = 0;
    final blocks = content.split('BEGIN:VEVENT');
    for (final b in blocks.skip(1)) {
      final end = b.indexOf('END:VEVENT');
      if (end < 0) continue;
      final body = b.substring(0, end);
      String? field(String name) {
        final m = RegExp('^$name[^:]*:(.*)\$', multiLine: true).firstMatch(body);
        return m?.group(1)?.trim();
      }
      final uid = field('UID');
      final summary = field('SUMMARY');
      final dtstart = field('DTSTART');
      if (uid == null || summary == null || dtstart == null) continue;
      final id = uid.replaceAll('@agenda-libre', '');
      if (events.any((e) => e.id == id)) continue; // déjà présent : pas de doublon
      // DTSTART:AAAAMMJJTHHMMSS
      final m = RegExp(r'(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})').firstMatch(dtstart);
      if (m == null) continue;
      final date = DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
      final minutes = int.parse(m.group(4)!) * 60 + int.parse(m.group(5)!);
      await addEvent(PlannerEvent(
        id: id,
        title: summary.replaceAll('\,', ',').replaceAll('\;', ';').replaceAll('\n', ' '),
        date: date,
        startMinutes: minutes,
      ));
      added++;
    }
    return added;
  }

  // ---------------------------------------------------------------- export ICS

  /// Export de tous les événements au format iCalendar (.ics).
  String exportIcs() {
    final buf = StringBuffer()
      ..writeln('BEGIN:VCALENDAR')
      ..writeln('VERSION:2.0')
      ..writeln('PRODID:-//AgendaLibre//FR');
    for (final e in events) {
      final dt = DateTime(e.date.year, e.date.month, e.date.day);
      buf
        ..writeln('BEGIN:VEVENT')
        ..writeln('UID:${e.id}@agenda-libre')
        ..writeln('DTSTART:${_icsDate(dt, e.startMinutes)}')
        ..writeln('SUMMARY:${_icsEscape(e.title)}')
        ..writeln('DESCRIPTION:${_icsEscape(e.note)}')
        ..writeln('END:VEVENT');
    }
    buf.writeln('END:VCALENDAR');
    return buf.toString();
  }

  static String _icsDate(DateTime d, int? minutes) {
    final m = minutes ?? 0;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}${two(d.month)}${two(d.day)}T${two(m ~/ 60)}${two(m % 60)}00';
  }

  static String _icsEscape(String s) => s.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,').replaceAll('\n', '\\n');

  static String _fmtTime(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  static tz.TZDateTime _tzDateTime(DateTime dt) => tz.TZDateTime.from(dt, tz.local);
}
