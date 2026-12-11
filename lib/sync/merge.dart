// ============================================================================
// Fusion d'événements en « latest-wins » (édition collaborative temps réel) :
// par id, la version au modifiedAt le plus récent gagne ; égalité ou stamp
// absent → la version locale gagne (on n'écrase jamais à l'aveugle).
// Pure et testée.
// ============================================================================

import '../models.dart';

List<PlannerEvent> mergeEventLists(List<PlannerEvent> local, List<PlannerEvent> remote) {
  final byId = <String, PlannerEvent>{};
  for (final e in local) {
    byId[e.id] = e;
  }
  for (final r in remote) {
    final l = byId[r.id];
    if (l == null) {
      byId[r.id] = r;
      continue;
    }
    final lw = l.modifiedAt;
    final rw = r.modifiedAt;
    final remoteWins = lw != null && rw != null && rw.isAfter(lw);
    byId[r.id] = remoteWins ? r : l;
  }
  final out = byId.values.toList();
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}
