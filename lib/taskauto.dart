// ============================================================================
// TÂCHES AUTO (100 % local, pur, testé) : suggestions intelligentes à la
// création d'une tâche, à partir du texte saisi (titre + note) :
//   • [suggestPriority]  : urgent/!! → haute (2), important → moyenne (1) ;
//   • [suggestCategory]  : meilleur match catégorie par mots-clés ;
//   • [suggestEmoji]     : emoji le plus parlant pour le texte.
// Utilisé par l'éditeur d'événements quand les champs sont laissés vides.
// ============================================================================

import 'models.dart';

String _norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[àâä]'), 'a')
    .replaceAll(RegExp(r'[éèêë]'), 'e')
    .replaceAll(RegExp(r'[îï]'), 'i')
    .replaceAll(RegExp(r'[ôö]'), 'o')
    .replaceAll(RegExp(r'[ùûü]'), 'u')
    .replaceAll(RegExp(r'[ç]'), 'c');

/// Priorité suggérée : 2 = haute (urgent !!), 1 = moyenne (important), 0 = aucune.
int suggestPriority(String text) {
  final t = _norm(text);
  if (t.contains('!!') || RegExp(r'\burgent\b').hasMatch(t) || t.contains('asap')) return 2;
  if (RegExp(r'\bimportant\b').hasMatch(t)) return 1;
  return 0;
}

/// Meilleure catégorie pour un texte : la catégorie dont le nom (ou ses mots)
/// apparaît dans le texte ; ex. « dentiste » → catégorie « Santé » si elle
/// contient « santé », « médecin », « dentiste »… Retourne null si aucun match.
Category? suggestCategory(String text, List<Category> categories) {
  final t = _norm(text);
  Category? best;
  var bestScore = 0;
  for (final c in categories) {
    final name = _norm(c.name);
    var score = 0;
    if (name.isNotEmpty && t.contains(name)) score += 10;
    // mots du nom de la catégorie présents dans le texte
    for (final w in name.split(RegExp(r'[^a-z]+')).where((w) => w.length >= 4)) {
      if (t.contains(w)) score += 3;
    }
    // mots-clés usuels de la catégorie
    const kw = {
      'sante': ['dentiste', 'medecin', 'docteur', 'pharmacie', 'hopital', 'kine', 'vaccin'],
      'sport': ['sport', 'yoga', 'course', 'gym', 'muscu', 'foot', 'velo', 'piscine'],
      'travail': ['reunion', 'appel', 'mail', 'rapport', 'deadline', 'rdv pro', 'entretien'],
      'courses': ['courses', 'supermarche', 'magasin', 'acheter', 'liste de courses'],
      'maison': ['menage', 'lessive', 'reparer', 'bricolage', 'jardinage', 'nettoyer'],
      'voyage': ['valise', 'avion', 'train', 'hotel', 'vacances', 'voyage'],
      'famille': ['famille', 'enfant', 'maman', 'papa', 'anniversaire', 'fete'],
      'finance': ['impot', 'banque', 'budget', 'facture', 'loyer', 'salaire'],
      'projets': ['projet', 'code', 'dev', 'github', 'deploiement', 'release'],
    };
    for (final w in kw[name] ?? const []) {
      if (t.contains(w)) score += 5;
    }
    if (score > bestScore) {
      bestScore = score;
      best = c;
    }
  }
  return bestScore >= 5 ? best : null;
}

/// Emoji le plus parlant pour un texte (mots-clés FR/EN). null si rien de concluant.
String? suggestEmoji(String text) {
  final t = _norm(text);
  const map = [
    ['dentiste', '🦷'], ['medecin', '💊'], ['pharmacie', '💊'], ['hopital', '🏥'], ['sante', '🩺'],
    ['sport', '🏃'], ['yoga', '🧘'], ['gym', '🏋️'], ['foot', '⚽'], ['velo', '🚴'], ['piscine', '🏊'], ['ski', '⛷️'],
    ['reunion', '👥'], ['appel', '📞'], ['visio', '📹'], ['entretien', '🤝'], ['mail', '📧'],
    ['courses', '🛒'], ['magasin', '🏪'], ['menage', '🧹'], ['lessive', '🧺'], ['cuisine', '🍳'], ['repas', '🍽️'],
    ['travail', '💼'], ['projet', '📁'], ['code', '💻'], ['github', '🐙'], ['deploiement', '🚀'],
    ['voyage', '✈️'], ['vacances', '🏖️'], ['avion', '✈️'], ['train', '🚆'], ['hotel', '🏨'],
    ['famille', '👨‍👩‍👧'], ['anniversaire', '🎂'], ['fete', '🎉'], ['mariage', '💒'],
    ['voiture', '🚗'], ['essence', '⛽'], ['reparation', '🔧'], ['bricolage', '🛠️'], ['jardin', '🌱'],
    ['argent', '💰'], ['banque', '🏦'], ['impot', '🧾'], ['facture', '🧾'], ['loyer', '🏠'],
    ['lecture', '📚'], ['livre', '📖'], ['musique', '🎵'], ['concert', '🎤'], ['film', '🎬'], ['serie', '📺'],
    ['idee', '💡'], ['note', '📝'], ['rappel', '⏰'], ['rdv', '📅'], ['mail', '📧'],
  ];
  for (final e in map) {
    if (t.contains(e[0])) return e[1];
  }
  return null;
}
