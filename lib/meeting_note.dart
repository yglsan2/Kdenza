// ============================================================================
// Note de réunion automatique + statut « occupé » copiable (P9).
// Pas de bot externe (ça demanderait un token Slack/Teams) : on génère
// localement une note structurée à coller, et un texte de statut prêt à
// copier dans Slack/Teams/WhatsApp.
// Fonctions pures, testées.
// ============================================================================

import 'package:intl/intl.dart';

import '../i18n.dart';
import '../models.dart';
import 'store.dart';

String _hm(int m, bool use24h) {
  if (use24h) return '${(m ~/ 60).toString().padLeft(2, '0')}h${(m % 60).toString().padLeft(2, '0')}';
  final h12 = m ~/ 60 % 12 == 0 ? 12 : m ~/ 60 % 12;
  final ap = m < 12 * 60 ? 'AM' : 'PM';
  return '$h12:${(m % 60).toString().padLeft(2, '0')} $ap';
}

/// Modèle de note de réunion, ajouté à la note existante de l'événement.
String meetingNoteTemplate(PlannerEvent e, {String locale = 'fr'}) {
  final use24h = store.settings.use24hEffective;
  final day = DateFormat('EEEE d MMMM yyyy', locale).format(e.date);
  final time = e.startMinutes == null
      ? ''
      : ' · ${_hm(e.startMinutes!, use24h)}${e.endMinutes != null ? '–${_hm(e.endMinutes!, use24h)}' : ''}';
  // participants : « avec X » dans la note
  final withRe = RegExp(r'avec\s+(\w+)', caseSensitive: false);
  final parts = [for (final m in withRe.allMatches(e.note)) m.group(1)!];
  final buf = StringBuffer();
  buf.writeln('📝 ${T('Note de réunion')} — ${e.title}');
  buf.writeln('$day$time');
  if (parts.isNotEmpty) buf.writeln('${T('Participants : ')}${parts.join(', ')}');
  if (e.videoLink != null) buf.writeln('${T('Lien visio : ')}${e.videoLink}');
  buf.writeln('');
  buf.writeln('${T('Ordre du jour :')}');
  buf.writeln('☐ ');
  buf.writeln('☐ ');
  buf.writeln('');
  buf.writeln('${T('Décisions / actions :')}');
  buf.writeln('☐ ');
  return buf.toString();
}

/// Statut « occupé » copiable (Slack/Teams/WhatsApp…) pour un bloc.
String busyStatusText(PlannerEvent e) {
  final use24h = store.settings.use24hEffective;
  if (e.startMinutes == null) return '📅 ${e.title}';
  final until = e.endMinutes != null ? _hm(e.endMinutes!, use24h) : _hm(e.startMinutes! + 60, use24h);
  return '🔴 ${T('Occupé jusqu’à ')}$until — ${e.title}';
}


/// Extrait les actions cochables (« ☐ … ») d'une note → liste de textes (pour sous-tâches). Pure.
List<String> extractActionItems(String note) {
  final out = <String>[];
  for (final line in note.split('\n')) {
    final t = line.trim();
    if (t.startsWith('☐')) {
      final a = t.substring(1).trim();
      if (a.isNotEmpty) out.add(a);
    }
  }
  return out;
}

