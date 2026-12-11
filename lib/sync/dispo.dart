// ============================================================================
// Disponibilités partageables & sondages de créneaux (P4 + P8).
// S'appuie sur le partage existant (codes d'invitation + commentaires) :
//   • un « lien de dispo » = code d'invitation (planning en lecture seule)
//     + un commentaire spécial qui liste les prochains trous libres ;
//   • un sondage = commentaire « 🗳️ POLL … A) … B) … » ; les invités votent
//     en répondant « +A » / « +B » ; [parsePollVotes] compte les votes (pur).
// ============================================================================

import 'package:intl/intl.dart';

import '../assistant/tools.dart';
import '../engine.dart';
import '../i18n.dart';
import '../store.dart';
import 'share_service.dart';
import 'sync_service.dart';

/// Libellé d'un créneau : « lun 15 déc · 9h00–10h00 ».
String formatSlotLabel(FreeSlot s, {String locale = 'fr'}) {
  String hm(int m) {
    if (store.settings.use24hEffective) {
      return '${(m ~/ 60).toString().padLeft(2, '0')}h${(m % 60).toString().padLeft(2, '0')}';
    }
    final h12 = m ~/ 60 % 12 == 0 ? 12 : m ~/ 60 % 12;
    final ap = m < 12 * 60 ? 'AM' : 'PM';
    return '$h12:${(m % 60).toString().padLeft(2, '0')} $ap';
  }

  final day = DateFormat('EEE d MMM', locale).format(s.day);
  return '$day · ${hm(s.startMinutes)}–${hm(s.endMinutes)}';
}

/// Texte de disponibilité : liste des prochains trous libres.
String buildAvailabilityText(List<FreeSlot> slots, {String label = ''}) {
  final head = label.isEmpty ? T('Mes prochaines disponibilités :') : '${T('Disponibilités de ')}$label :';
  final lines = [for (final s in slots) '• ${formatSlotLabel(s, locale: gLocale)}'];
  return '$head\n${lines.join('\n')}';
}

/// Texte d'un sondage : options A/B/C…
String buildPollText(List<FreeSlot> slots, String question) {
  const letters = 'ABCDEFGH';
  final lines = [for (var i = 0; i < slots.length; i++) '${letters[i]}) ${formatSlotLabel(slots[i], locale: gLocale)}'];
  return '🗳️ ${T('Sondage')} : $question\n${lines.join('\n')}\n${T('Votez en répondant « +A », « +B »…')}';
}

/// Compte les votes d'un sondage dans les réponses (corps « +A », « +1 A »…).
/// Pure et testée. Retourne lettre -> nombre de votes.
Map<String, int> parsePollVotes(List<String> bodies) {
  final votes = <String, int>{};
  final re = RegExp(r'\+\s*([A-H])\b', caseSensitive: false);
  for (final b in bodies) {
    for (final m in re.allMatches(b)) {
      final letter = m.group(1)!.toUpperCase();
      votes[letter] = (votes[letter] ?? 0) + 1;
    }
  }
  return votes;
}

/// Crée un lien de disponibilité : code d'invitation + commentaire « dispos ».
/// Retourne le code (ou null si hors ligne).
Future<String?> createAvailabilityShare({int slots = 5, String label = ''}) async {
  final svc = ShareService.instance;
  final code = await svc.createShareCode(label.isEmpty ? T('Mes disponibilités') : label);
  if (code == null) return null;
  // commentaire spécial « DISPO » à la racine du planning partagé
  final free = findFreeTime(durationMinutes: 60, daysAhead: 14, maxResults: slots);
  await svc.addComment(SyncService.instance.uid ?? '', 'DISPO', buildAvailabilityText(free, label: label));
  return code;
}

/// Poste un sondage de créneaux (3–5 propositions) en commentaire « POLL ».
Future<bool> postPoll(String question, {int slots = 3, int durationMinutes = 60}) async {
  final svc = ShareService.instance;
  final free = findFreeTime(durationMinutes: durationMinutes, daysAhead: 14, maxResults: slots);
  if (free.isEmpty) return false;
  return svc.addComment(SyncService.instance.uid ?? '', 'POLL', buildPollText(free, question));
}
