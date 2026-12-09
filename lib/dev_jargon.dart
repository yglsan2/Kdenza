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

/// Pack MUSICIENS & ARTISTES (concerts, spectacles, expos, cachets…).
const artistJargon = <Jargon>[
  Jargon('🎵', 'Concert'),
  Jargon('🎭', 'Spectacle'),
  Jargon('🖼️', 'Expo / exposition'),
  Jargon('🎬', 'Vernissage'),
  Jargon('🎤', 'Performance'),
  Jargon('🤝', 'Meeting / entretien'),
  Jargon('💰', 'Négocier le cachet'),
  Jargon('🎸', 'Répét / répétition'),
  Jargon('🎫', 'Vendre les tickets'),
  Jargon('🚪', 'Entrée (guichet)'),
  Jargon('🥂', 'Première partie / showcase'),
  Jargon('🎺', 'Boeuf (jam session)'),
  Jargon('📚', 'Cours / lesson'),
  Jargon('🎟️', 'Guso (feuilles de route)'),
  Jargon('🎹', 'Balance / check son'),
  Jargon('✅', 'Contrat signé'),
];

/// Pack actif : 0 = désactivé, 1 = Dev, 2 = DevOps, 3 = AdminSys, 4 = tous, 5 = Musiciens & Artistes.
int clampInfoPack(int v) => v.clamp(0, 5);

/// Expressions du pack demandé (vide si désactivé).
List<Jargon> jargonForPack(int pack) {
  switch (clampInfoPack(pack)) {
    case 1:
      return devJargon;
    case 2:
      return devopsJargon;
    case 3:
      return adminsysJargon;
    case 5:
      return artistJargon;
    case 4:
      return [...devJargon, ...devopsJargon, ...adminsysJargon, ...artistJargon];
    default:
      return const [];
  }
}

/// Libellé du pack pour l'UI des réglages.
String infoPackLabel(int pack) => switch (clampInfoPack(pack)) {
      1 => 'Dev',
      2 => 'DevOps',
      3 => 'AdminSys',
      5 => 'Musiciens',
      4 => 'Tous',
      _ => 'Désactivé',
    };
