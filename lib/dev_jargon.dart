// ============================================================================
// Pack « expressions d'informaticien » (optionnel, activable dans les
// réglages) : jargon + emojis par métier — Dev, DevOps, AdminSys.
// Utilisé dans la fenêtre d'édition des tâches (puces rapides) quand le pack
// est activé. 100 % local, aucune ressource externe.
// ============================================================================

/// Une expression type : emoji + libellé (cliqué = rempli dans le titre).
class Jargon {
  const Jargon(this.emoji, this.label);
  final String emoji;
  final String label;
}

/// Pack DEV (développement logiciel).
const devJargon = <Jargon>[
  Jargon('🐛', 'Chasser le bug'),
  Jargon('🚀', 'Ship it !'),
  Jargon('🔥', 'Hotfix en prod'),
  Jargon('🧠', 'Deep work / focus'),
  Jargon('🔧', 'Refacto en cours'),
  Jargon('🧪', 'Écrire les tests'),
  Jargon('📦', 'Mise en release'),
  Jargon('⏳', 'CI en cours…'),
  Jargon('🔀', 'Review de PR'),
  Jargon('🧹', 'Nettoyer le code legacy'),
  Jargon('📝', 'Documenter l’API'),
  Jargon('🐢', 'La codebase rame'),
  Jargon('💡', 'Idée / spike'),
  Jargon('🤯', 'Bug incompréhensible'),
  Jargon('✅', 'Ça passe les tests'),
];

/// Pack DEVOPS (CI/CD, infra, conteneurs).
const devopsJargon = <Jargon>[
  Jargon('🐳', 'Docker / conteneurs'),
  Jargon('☸️', 'Déployer sur Kubernetes'),
  Jargon('🚰', 'La pipeline CI/CD'),
  Jargon('🚨', 'Incident en cours'),
  Jargon('🔄', 'Rollback nécessaire'),
  Jargon('📈', 'Surveiller les métriques'),
  Jargon('🧯', 'Extinction d’incident'),
  Jargon('🔁', 'Redéployer le service'),
  Jargon('🗄️', 'Migration de BDD'),
  Jargon('⏱️', 'Optimiser les temps de build'),
  Jargon('🌍', 'Mise à l’échelle (scale)'),
  Jargon('🧪', 'Tests d’intégration infra'),
  Jargon('📜', 'Voir les logs'),
  Jargon('🛠️', 'Mettre à jour la stack'),
  Jargon('✅', 'Déploiement réussi'),
];

/// Pack ADMINSYS (systèmes, réseau, sécurité, postes).
const adminsysJargon = <Jargon>[
  Jargon('🖥️', 'Poste utilisateur à dépanner'),
  Jargon('🔐', 'Réinitialiser un mot de passe'),
  Jargon('🌐', 'Problème réseau'),
  Jargon('💾', 'Sauvegarde à vérifier'),
  Jargon('🗄️', 'Maintenance BDD'),
  Jargon('👤', 'Créer un compte utilisateur'),
  Jargon('🛡️', 'Mise à jour sécurité / patch'),
  Jargon('📡', 'Configurer le Wi-Fi / VPN'),
  Jargon('🖨️', 'L’imprimante fait des siennes'),
  Jargon('🔌', 'Poste / serveur à redémarrer'),
  Jargon('📊', 'Audit des accès'),
  Jargon('🧯', 'Intervention urgente'),
  Jargon('📀', 'Restaurer une sauvegarde'),
  Jargon('🧾', 'Inventaire du parc info'),
  Jargon('✅', 'Système nominal'),
];

/// Pack MUSICIENS & ARTISTES, organisé en sous-catégories.
const artistLive = <Jargon>[
  Jargon('🎵', 'Concert'),
  Jargon('🎭', 'Spectacle'),
  Jargon('🖼️', 'Expo / exposition'),
  Jargon('🎬', 'Vernissage'),
  Jargon('🎤', 'Performance'),
  Jargon('🤝', 'Meeting / entretien'),
  Jargon('💰', 'Négocier le cachet'),
  Jargon('🎫', 'Vendre les tickets'),
  Jargon('🚪', 'Entrée (guichet)'),
  Jargon('🥂', 'Première partie / showcase'),
  Jargon('🎺', 'Boeuf (jam session)'),
  Jargon('🎹', 'Balance / check son'),
  Jargon('✅', 'Contrat signé'),
];
const artistRepet = <Jargon>[
  Jargon('🎸', 'Répét / répétition'),
  Jargon('📚', 'Cours / lesson'),
];
const artistAdmin = <Jargon>[
  Jargon('🎟️', 'Guso (feuilles de route)'),
];
/// Liste plate historique (compatibilité).
const artistJargon = <Jargon>[...artistLive, ...artistRepet, ...artistAdmin];

/// Sous-catégorie de jargon : libellé + expressions.
class JargonGroup {
  const JargonGroup(this.label, this.jargons);
  final String label;
  final List<Jargon> jargons;
}

/// Rubrique de niveau 1 : emoji + libellé + sous-catégories.
class JargonCategory {
  const JargonCategory(this.emoji, this.label, this.groups);
  final String emoji;
  final String label;
  final List<JargonGroup> groups;
}

/// Arborescence des packs info : 2 rubriques (Informatique, Musique & artistes).
const infoCategories = <JargonCategory>[
  JargonCategory('💻', 'Informatique', <JargonGroup>[
    JargonGroup('Dev', devJargon),
    JargonGroup('DevOps', devopsJargon),
    JargonGroup('AdminSys', adminsysJargon),
  ]),
  JargonCategory('🎵', 'Musique & artistes', <JargonGroup>[
    JargonGroup('Concerts & scène', artistLive),
    JargonGroup('Répétitions & cours', artistRepet),
    JargonGroup('Feuilles de route', artistAdmin),
  ]),
];

/// Pack actif : 0 = désactivé, 1 = Informatique, 2 = Musique & artistes, 3 = Tous.
/// (migration : anciennes valeurs 1/2/3 -> 1, 4 -> 3, 5 -> 2, voir models.dart)
int clampInfoPack(int v) => v.clamp(0, 3);

/// Rubriques affichées pour le pack demandé (vide si désactivé).
List<JargonCategory> categoriesForPack(int pack) {
  switch (clampInfoPack(pack)) {
    case 1:
      return [infoCategories[0]];
    case 2:
      return [infoCategories[1]];
    case 3:
      return infoCategories;
    default:
      return const [];
  }
}

/// Expressions du pack demandé, à plat (vide si désactivé) — compatibilité.
List<Jargon> jargonForPack(int pack) {
  final cats = categoriesForPack(pack);
  if (cats.isEmpty) return const [];
  final out = <Jargon>[];
  for (final c in cats) {
    for (final g in c.groups) {
      out.addAll(g.jargons);
    }
  }
  return out;
}

/// Libellé du pack pour l'UI des réglages.
String infoPackLabel(int pack) => switch (clampInfoPack(pack)) {
      1 => 'Informatique',
      2 => 'Musique & artistes',
      3 => 'Tous',
      _ => 'Off',
    };
