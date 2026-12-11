// ============================================================================
// Pont « calendriers externes » : format iCalendar (.ics, RFC 5545).
//
// Google Calendar, Outlook, Apple Calendrier, Thunderbird… importent tous
// le .ics (Google : Paramètres > Importer ; Outlook : Fichier > Ouvrir et
// exporter > Importer un calendrier). Kdenza exporte sa semaine/son mois en
// .ics et réimporte des .ics venant de ces agendas : c'est le pont universel,
// sans API payante ni compte tiers obligatoire.
//
// Tout est en Dart pur (testable hors ligne) : buildIcs / parseIcs.
// ============================================================================

import 'dart:math';

import '../models.dart';
import '../recurrence.dart' show occurrencesInRange;
import '../store.dart' show appNow;

/// Échappement RFC 5545 d'une valeur texte (\ ; , et retours à la ligne).
String icsEscape(String s) => s
    .replaceAll('\\', '\\\\')
    .replaceAll(';', '\\;')
    .replaceAll(',', '\\,')
    .replaceAll('\r\n', '\\n')
    .replaceAll('\n', '\\n');

/// Inverse de [icsEscape].
String icsUnescape(String s) => s
    .replaceAll('\\n', '\n')
    .replaceAll('\\N', '\n')
    .replaceAll('\\,', ',')
    .replaceAll('\\;', ';')
    .replaceAll('\\\\', '\\');

/// Replie une ligne longue à 75 octets (RFC 5545 §3.1) : « CRLF + espace ».
String icsFold(String line) {
  if (line.length <= 75) return line;
  final out = StringBuffer();
  var rest = line;
  while (rest.length > 75) {
    out.write(rest.substring(0, 75));
    out.write('\r\n ');
    rest = rest.substring(75);
  }
  out.write(rest);
  return out.toString();
}

/// Déplie les lignes repliées (CRLF ou LF suivi d'un espace).
List<String> icsUnfold(String raw) {
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final lines = <String>[];
  for (final l in normalized.split('\n')) {
    if ((l.startsWith(' ') || l.startsWith('\t')) && lines.isNotEmpty) {
      lines[lines.length - 1] += l.substring(1);
    } else {
      lines.add(l);
    }
  }
  return lines;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Format compact UTC : yyyyMMddTHHmmssZ.
String _fmtUtc(DateTime d) =>
    '${d.year}${_two(d.month)}${_two(d.day)}T${_two(d.hour)}${_two(d.minute)}${_two(d.second)}Z';

/// Format « floating » local : yyyyMMddTHHmmss (heure du téléphone).
String _fmtLocal(DateTime d) =>
    '${d.year}${_two(d.month)}${_two(d.day)}T${_two(d.hour)}${_two(d.minute)}${_two(d.second)}';

DateTime _at(DateTime day, int? minutes) {
  final m = minutes ?? 0;
  return DateTime(day.year, day.month, day.day, m ~/ 60, m % 60);
}

/// Construit un VCALENDAR contenant les événements donnés (occurrences entre
/// [rangeStart] et [rangeEnd] si fournis, sinon l'occurrence de référence).
String buildIcs(
  List<PlannerEvent> events, {
  DateTime? rangeStart,
  DateTime? rangeEnd,
  String prodId = '-//Kdenza//Time Planner//FR',
  String? calName,
}) {
  final buf = StringBuffer();
  buf.write('BEGIN:VCALENDAR\r\n');
  buf.write('VERSION:2.0\r\n');
  buf.write(icsFold('PRODID:$prodId\r\n'));
  if (calName != null) buf.write(icsFold('X-WR-CALNAME:${icsEscape(calName)}\r\n'));
  buf.write('CALSCALE:GREGORIAN\r\n');
  buf.write('METHOD:PUBLISH\r\n');

  for (final e in events) {
    // horodatage propre à l'événement (latest-wins) : modifiedAt local sinon maintenant
    final stamp = _fmtUtc((e.modifiedAt ?? appNow()).toUtc());
    // occurrences dans la plage demandée (récurrence comprise)
    final occ = (rangeStart != null && rangeEnd != null)
        ? occurrencesInRange(e, rangeStart, rangeEnd)
        : [e.date];
    for (final day in occ) {
      final start = _at(day, e.startMinutes);
      final end = e.endMinutes != null ? _at(day, e.endMinutes) : start.add(const Duration(hours: 1));
      buf.write('BEGIN:VEVENT\r\n');
      buf.write('UID:${e.id}@kdenza\r\n');
      buf.write('DTSTAMP:$stamp\r\n');
      buf.write('LAST-MODIFIED:$stamp\r\n');
      // tâches sans horaire -> événement toute la journée (VALUE=DATE)
      if (e.startMinutes == null) {
        buf.write('DTSTART;VALUE=DATE:${day.year}${_two(day.month)}${_two(day.day)}\r\n');
      } else {
        buf.write('DTSTART:${_fmtLocal(start)}\r\n');
        buf.write('DTEND:${_fmtLocal(end)}\r\n');
      }
      final summary = '${e.emoji != null && e.emoji!.isNotEmpty ? '${e.emoji} ' : ''}${e.title}';
      buf.write(icsFold('SUMMARY:${icsEscape(summary)}\r\n'));
      final desc = [
        if (e.note.isNotEmpty) e.note,
        if (e.done) '✔ fait',
        if (e.reminderMinutes != null) 'Rappel ${e.reminderMinutes} min avant',
      ].join('\n');
      if (desc.isNotEmpty) buf.write(icsFold('DESCRIPTION:${icsEscape(desc)}\r\n'));
      if (e.categoryId != null) buf.write(icsFold('CATEGORIES:${icsEscape(e.categoryId!)}\r\n'));
      if (e.priority == 2) buf.write('PRIORITY:1\r\n');
      buf.write('END:VEVENT\r\n');
    }
  }
  buf.write('END:VCALENDAR\r\n');
  return buf.toString();
}

/// Analyse un fichier .ics et renvoie les événements (titre, jour, horaires).
/// Robuste : toute ligne ou tout VEVENT invalide est ignoré (jamais d'exception).
List<PlannerEvent> parseIcs(String raw, {String owner = 'moi'}) {
  final events = <PlannerEvent>[];
  final lines = icsUnfold(raw);
  Map<String, String>? cur;
  final params = <String, String>{};

  void flush() {
    final c = cur; // copie locale immuable : promotion sûre (cur est muté par la boucle)
    if (c == null) return;
    try {
      final summary = c['SUMMARY'];
      if (summary == null || summary.trim().isEmpty) return;
      final dtstart = c['DTSTART'];
      if (dtstart == null) return;
      final p = c['DTSTART_PARAMS'] ?? '';
      DateTime? day;
      int? startMin;
      if (p.contains('VALUE=DATE')) {
        // yyyyMMdd éventuel
        final m = RegExp(r'^(\d{4})(\d{2})(\d{2})').firstMatch(dtstart);
        if (m == null) return;
        day = DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
      } else {
        final m = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})?').firstMatch(dtstart);
        if (m == null) return;
        day = DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
        startMin = int.parse(m.group(4)!) * 60 + int.parse(m.group(5)!);
      }
      int? endMin;
      final dtend = c['DTEND'];
      if (dtend != null) {
        final m = RegExp(r'T(\d{2})(\d{2})').firstMatch(dtend);
        if (m != null) endMin = int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
      }
      final uid = c['UID'] ?? '';
      final id = uid.isNotEmpty
          ? 'ics-${uid.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')}'
          : 'ics-${Random().nextInt(1 << 30).toRadixString(36)}';
      // dédoublonnage : un UID déjà vu = le même événement réimporté
      if (events.any((e) => e.id == id)) {
        cur = null;
        return;
      }
      final st = c['LAST-MODIFIED'] ?? c['DTSTAMP'];
      DateTime? mod;
      if (st != null) mod = parseIcsStamp(st);
      events.add(PlannerEvent(
        id: id,
        title: icsUnescape(summary.trim()),
        modifiedAt: mod,
        date: day,
        startMinutes: startMin,
        endMinutes: endMin,
        note: c['DESCRIPTION'] != null ? icsUnescape(c['DESCRIPTION']!) : '',
        done: (c['STATUS'] ?? '').toUpperCase() == 'COMPLETED',
        owner: owner,
      ));
    } catch (_) {
      // VEVENT invalide : on l'ignore silencieusement
    }
    cur = null;
  }

  for (final line in lines) {
    if (line.isEmpty) continue;
    if (line == 'BEGIN:VEVENT') {
      cur = {};
      params.clear();
      continue;
    }
    if (line == 'END:VEVENT') {
      flush();
      continue;
    }
    final c = cur;
    if (c == null) continue;
    final ci = line.indexOf(':');
    if (ci < 0) continue;
    final head = line.substring(0, ci);
    final value = line.substring(ci + 1);
    final semi = head.indexOf(';');
    final name = (semi < 0 ? head : head.substring(0, semi)).toUpperCase();
    if (semi >= 0) {
      for (final part in head.substring(semi + 1).split(';')) {
        final eq = part.indexOf('=');
        if (eq > 0) params[part.substring(0, eq).toUpperCase()] = part.substring(eq + 1).toUpperCase();
      }
    }
    c[name] = value;
    if (name == 'DTSTART') c['DTSTART_PARAMS'] = params.entries.map((e) => '${e.key}=${e.value}').join(';');
  }
  flush();
  return events;
}


/// Extrait l'horodatage UTC d'une valeur DTSTAMP/LAST-MODIFIED (.ics, format basic
/// « 20260112T093000Z » ou local « 20260112T093000 »). Pure, tolérante (null si absent).
DateTime? parseIcsStamp(String value) {
  try {
    final m = RegExp(r'(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})').firstMatch(value);
    if (m == null) return null;
    return DateTime.utc(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!),
        int.parse(m.group(4)!), int.parse(m.group(5)!), int.parse(m.group(6)!));
  } catch (_) {
    return null;
  }
}

