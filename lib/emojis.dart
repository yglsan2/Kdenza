/// ============================================================================
/// Palette d'emojis de Kdenza, organisée par catégories avec filtre à puces
/// ET recherche par mots-clés (français) — indispensable avec un grand panel.
/// Les emojis récemment utilisés remontent en premier (« Récents »),
/// persistés dans les réglages ([PlannerSettings.recentEmojis]).
///
/// Le panel couvre trois usages : planning/agenda, todo-list et courses.
/// ============================================================================

/// Catégories d'emojis : nom affiché sur la puce → emojis de la catégorie.
const emojiCategories = <String, List<String>>{
  'Travail & études': [
    '⭐', '💼', '💻', '🖥️', '⌨️', '📚', '📖', '📝', '📒', '🗂️', '📊', '📈', '📉',
    '✉️', '📧', '📞', '📠', '🧑‍💼', '👔', '🎯', '💡', '🧠', '🧮', '📏', '✂️',
    '📎', '🖊️', '✏️', '🖍️', '🗒️', '📋', '📌', '✅', '🔬', '🎓', '🏫', '📐',
  ],
  'Agenda & temps': [
    '⏰', '⏱️', '⏲️', '⏳', '⌛', '🕐', '🕛', '🕧', '📅', '🗓️', '📆',
    '🔔', '🔕', '📢', '🧭', '🌅', '🌇', '🌃', '🌙', '☀️', '⭐',
  ],
  'Repas & boissons': [
    '🍽️', '☕', '🍵', '🫖', '🍺', '🍻', '🍷', '🥂', '🧃', '🥤', '🧋', '🍞', '🥖',
    '🧀', '🍎', '🍐', '🍊', '🍋', '🍌', '🍉', '🍇', '🍓', '🫐', '🍈', '🍒', '🍑',
    '🥭', '🍍', '🥥', '🥝', '🍅', '🥗', '🍕', '🍔', '🌭', '🌮', '🍟', '🍩', '🍪',
    '🧁', '🍰', '🥐', '🍫', '🍿', '🍯', '🥞', '🧇', '🍳', '🍲', '🍛', '🍜', '🍝',
    '🍣', '🍱', '🍙', '🍚', '🥟', '🍢', '🍡', '🍥', '🍼', '🍶', '🧊',
  ],
  'Courses & shopping': [
    '🛒', '🧺', '🛍️', '🧾', '🥛', '🍼', '🍚', '🍝', '🍞', '🥚', '🧈', '🧀', '🍖',
    '🐔', '🐟', '🦐', '🍗', '🥩', '🥓', '🌭', '🍓', '🍎', '🍌', '🍇', '🍉', '🍑',
    '🍒', '🍍', '🥭', '🥥', '🥑', '🍆', '🥕', '🥦', '🧅', '🧄', '🥔', '🍠', '🌽',
    '🥬', '🍄', '🫘', '🫑', '🧆', '🥒', '🫒', '🌶️', '🥜', '🍯', '🧂', '🫙', '🍫',
    '🍬', '🧃', '☕', '🍷', '🍺', '🧻', '🧼', '🧽', '🧹', '🪣', '🧴', '🪥', '🗑️',
    '♻️', '🪛', '🔨', '🧰', '💡', '🔦', '🕯️', '🧸', '📦', '🪴',
  ],
  'Santé & sport': [
    '💊', '🩹', '🩼', '🧴', '🪥', '🧼', '🚿', '🛁', '🏥', '🩺', '💉', '🦽', '🧘',
    '🏃', '🚶', '🚴', '🏋️', '🤸', '🤾', '⚽', '🏀', '🏈', '⚾', '🎾', '🏐', '🏉',
    '🎳', '🥊', '🥋', '⛳', '🏹', '🎣', '🤿', '🏄', '🚣', '🏊', '🧗', '🛹', '🛼',
    '🥅', '🤺', '🩰', '🧘‍♀️', '💆', '🛌', '😴',
  ],
  'Loisirs & culture': [
    '🎮', '🎲', '🃏', '🎯', '🎵', '🎸', '🎹', '🥁', '🎺', '🎻', '🎤', '🎬', '📺',
    '🎧', '🎨', '🧵', '🪡', '📷', '🎥', '🪄', '🎭', '🎪', '🎠', '🧸', '🪀',
    '🪁', '📖', '📚', '🖌️', '🖍️', '🎼',
  ],
  'Voyage & transport': [
    '✈️', '🚗', '🚕', '🚙', '🚌', '🚎', '🚑', '🚒', '🚓', '🚔', '🚜', '🛵', '🚲',
    '🧳', '🗺️', '🧭', '🏖️', '⛰️', '🏔️', '🏕️', '🌋', '🏜️', '🏰', '🗼', '🌉',
    '🚀', '🛸', '⛵', '🚤', '🛳️', '⚓', '🚂', '🚃', '🚋', '🚝', '🚁', '🛩️',
  ],
  'Maison & tâches': [
    '🏠', '🏡', '🚪', '🛋️', '🛏️', '🪑', '🚿', '🛁', '🪞', '🧸', '🕯️', '🪴',
    '🧹', '🧺', '🧼', '🧽', '🪣', '🗑️', '🔌', '💡', '🔦', '🧰', '🔨', '🪛', '🧵',
    '🪡', '🧷', '📦', '🔑', '🪟', '🛒', '🧾', '🖨️', '🗄️',
  ],
  'Fêtes & célébrations': [
    '🎁', '🎂', '🍾', '🎉', '🎊', '🎈', '🎏', '🎃', '🎄', '🕎', '🪔', '🎗️',
    '🏆', '🥇', '🥈', '🥉', '🎖️', '🎫', '🎟️', '🎶', '🎤', '🪩', '🎐', '🎑',
  ],
  'Famille & amis': [
    '👨‍👩‍👧‍👦', '👪', '👫', '👬', '👭', '🧑‍🤝‍🧑', '👶', '🧒', '👦', '👧', '🧑',
    '👨', '👩', '🧓', '👴', '👵', '🤰', '🍼', '💑', '👰', '🤵', '👸', '🤴',
  ],
  'Nature & animaux': [
    '🌱', '🌿', '🌳', '🌲', '🌴', '🌵', '🌻', '🌹', '🌷', '🌸', '🌼', '🍀',
    '🐶', '🐱', '🐭', '🐹', '🐰', '🦊', '🐻', '🐼', '🦁', '🐯', '🐸', '🐵',
    '🦄', '🐝', '🦋', '🐢', '🐙', '🦀', '🐬', '🦉', '🦅', '🐺', '🐗', '🐴',
  ],
  'Smileys & réactions': [
    '😊', '😄', '😁', '🤣', '😂', '😉', '😍', '🤩', '😎', '🤔', '😴', '🤯', '🙃',
    '😇', '🙂', '😮', '😲', '😳', '😥', '😢', '😭', '😤', '😠', '🤬', '🤡', '👻',
    '💀', '👍', '👎', '🙏', '👏', '💪', '🫶', '🤝', '✌️', '👋', '🤙', '👌', '🤞',
  ],
  'Cœurs & symboles': [
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '💔', '❣️', '💕', '💖',
    '✨', '🔥', '❄️', '🌧️', '☀️', '🌙', '⚡', '🚨', '✅', '❌', '❓', '❗', '💯',
    '🔒', '🔓', '🚫', '‼️', '⁉️', '🔔', '📛', '⭕', '🆗', '🆙', '🆒', '🆕',
  ],
  'Argent & admin': [
    '💶', '💵', '💴', '💷', '💳', '💰', '🪙', '🧾', '📄', '📑', '📁', '🗃️',
    '🖨️', '🏧', '🧮', '📊', '🏦', '🛡️', '⚖️', '📮', '📫', '🗳️',
  ],
};

/// Liste plate de tous les emojis, sans doublon (un emoji peut appartenir
/// à plusieurs catégories, il n'apparaît qu'une fois ici).
final allEmojis = emojiCategories.values.expand((l) => l).toSet().toList();

/// Mots-clés français (et anglais) par emoji, pour la recherche dans le panel.
/// Couvre les emojis les plus utiles en planning, todo-list et courses ;
/// la recherche porte sur ces mots-clés (normalisés : casse et accents ignorés).
const emojiKeywords = <String, List<String>>{
  // courses / nourriture
  '🛒': ['courses', 'shopping', 'magasin', 'caddie', 'supermarche', 'shop'],
  '🧺': ['panier', 'courses', 'linge', 'basket'],
  '🛍️': ['sacs', 'shopping', 'courses', 'achats'],
  '🧾': ['ticket', 'recu', 'facture', 'courses'],
  '🥛': ['lait', 'milk', 'boisson'],
  '🍞': ['pain', 'bread', 'baguette'],
  '🥚': ['oeuf', 'oeufs', 'egg'],
  '🧀': ['fromage', 'cheese'],
  '🧈': ['beurre', 'butter'],
  '🍎': ['pomme', 'fruit', 'apple'],
  '🍌': ['banane', 'banana', 'fruit'],
  '🍇': ['raisin', 'grappe', 'fruit'],
  '🍉': ['pasteque', 'watermelon', 'fruit'],
  '🍓': ['fraise', 'strawberry', 'fruit'],
  '🍑': ['peche', 'peach', 'fruit'],
  '🍍': ['ananas', 'pineapple', 'fruit'],
  '🥭': ['mangue', 'mango', 'fruit'],
  '🥝': ['kiwi', 'fruit'],
  '🥑': ['avocat', 'avocado'],
  '🍅': ['tomate', 'tomato', 'legume'],
  '🥕': ['carotte', 'carrot', 'legume'],
  '🥦': ['brocoli', 'broccoli', 'legume'],
  '🥔': ['pomme de terre', 'patate', 'potato', 'legume'],
  '🧅': ['oignon', 'onion', 'legume'],
  '🧄': ['ail', 'garlic', 'legume'],
  '🌽': ['mais', 'corn', 'legume'],
  '🥬': ['salade', 'laitue', 'legume', 'salad'],
  '🍄': ['champignon', 'mushroom', 'legume'],
  '🫘': ['haricot', 'bean', 'legume'],
  '🍚': ['riz', 'rice'],
  '🍝': ['pates', 'pasta', 'spaghetti'],
  '🍖': ['viande', 'steak', 'meat', 'boeuf'],
  '🍗': ['poulet', 'chicken', 'viande'],
  '🐟': ['poisson', 'fish'],
  '🦐': ['crevette', 'shrimp'],
  '☕': ['cafe', 'coffee', 'pause'],
  '🍵': ['the', 'tea'],
  '🍺': ['biere', 'beer'],
  '🍷': ['vin', 'wine'],
  '🧃': ['jus', 'juice'],
  '🍕': ['pizza'],
  '🍔': ['burger', 'hamburger'],
  '🌭': ['hotdog', 'saucisse'],
  '🍟': ['frites', 'fries'],
  '🥗': ['salade', 'salad'],
  '🍳': ['oeuf', 'petit dejeuner', 'breakfast'],
  '🥞': ['crepe', 'pancake', 'petit dejeuner'],
  '🍩': ['donut', 'beignet', 'gateau'],
  '🍪': ['biscuit', 'cookie', 'gateau'],
  '🧁': ['cupcake', 'muffin', 'gateau'],
  '🍫': ['chocolat', 'chocolate', 'bonbon'],
  '🍿': ['popcorn', 'film'],
  '🍰': ['gateau', 'cake', 'anniversaire'],
  '🎂': ['gateau', 'anniversaire', 'birthday', 'cake'],
  '🍣': ['sushi', 'japonais'],
  '🍜': ['soupe', 'nouilles', 'ramen', 'asiatique'],
  '🍲': ['soupe', 'marmite', 'plat'],
  '🍛': ['curry', 'plat', 'riz'],
  // maison / tâches
  '🏠': ['maison', 'home', 'ménage'],
  '🧹': ['balai', 'menage', 'nettoyer', 'clean'],
  '🧽': ['eponge', 'nettoyer', 'vaisselle'],
  '🧼': ['savon', 'laver', 'menage'],
  '🪣': ['seau', 'menage', 'nettoyer'],
  '🗑️': ['poubelle', 'jeter', 'trash', 'supprimer'],
  '♻️': ['recycler', 'ecologie', 'tri'],
  '🧻': ['papier toilette', 'courses'],
  '🧴': ['shampoing', 'gel douche', 'savon', 'courses', 'sante'],
  '🪥': ['brosse a dents', 'dents', 'hygiene', 'sante'],
  '🚿': ['douche', 'wash', 'sante'],
  '🛁': ['bain', 'bath'],
  '🧸': ['doudou', 'peluche'],
  '🪴': ['plante', 'jardin', 'fleur'],
  '🔨': ['marteau', 'bricolage', 'travaux', 'reparer'],
  '🪛': ['tournevis', 'bricolage', 'reparer'],
  '🧰': ['boite a outils', 'bricolage', 'outils'],
  '💡': ['idee', 'ampoule', 'lumiere', 'idee'],
  '🔦': ['lampe', 'torche', 'lumiere'],
  '🕯️': ['bougie', 'candle'],
  '📦': ['colis', 'carton', 'demenagement', 'livraison'],
  '🔑': ['cle', 'key', 'fermer'],
  '🔒': ['verrouiller', 'lock', 'prive', 'securite'],
  '🔓': ['deverrouiller', 'unlock', 'ouvert'],
  '🖨️': ['imprimer', 'print', 'imprimante'],
  // travail / études
  '💼': ['travail', 'boulot', 'job', 'office', 'reunion'],
  '💻': ['ordinateur', 'pc', 'travail', 'code', 'computer'],
  '📊': ['graphique', 'stats', 'statistiques', 'rapport', 'chart'],
  '📈': ['courbe', 'hausse', 'stats', 'objectif'],
  '📉': ['baisse', 'stats'],
  '📚': ['livres', 'etudes', 'lecture', 'cours', 'book', 'study'],
  '📖': ['livre', 'lecture', 'read'],
  '📝': ['note', 'ecrire', 'rediger', 'memo', 'write'],
  '📋': ['presse-papier', 'liste', 'checklist', 'taches', 'todo'],
  '✅': ['fait', 'valide', 'ok', 'coche', 'done', 'termine'],
  '❌': ['annule', 'faux', 'non', 'erreur'],
  '📌': ['epingle', 'important', 'pin'],
  '🎯': ['objectif', 'cible', 'goal', 'but'],
  '🧠': ['cerveau', 'reflexion', 'pensee', 'brain'],
  '📞': ['appel', 'telephone', 'call', 'phone'],
  '✉️': ['mail', 'courrier', 'email', 'message'],
  '📧': ['email', 'mail', 'message'],
  '🎓': ['diplome', 'etudes', 'universite', 'graduation'],
  '🏫': ['ecole', 'cours', 'classe'],
  '🧑‍💼': ['professionnel', 'travail', 'business'],
  // agenda / temps
  '⏰': ['reveil', 'alarme', 'rappel', 'alarm', 'heure'],
  '⏱️': ['chronometre', 'minuteur', 'timer', 'stopwatch'],
  '⏳': ['sablier', 'attente', 'temps', 'patiente'],
  '⌛': ['temps', 'attente', 'sable'],
  '📅': ['calendrier', 'date', 'agenda', 'rendez-vous', 'calendar'],
  '🗓️': ['calendrier', 'planning', 'date'],
  '🔔': ['notification', 'rappel', 'alerte', 'cloche', 'bell'],
  '🔕': ['silence', 'muet', 'pas de notif'],
  '🌅': ['matin', 'lever de soleil', 'morning'],
  '🌇': ['soir', 'coucher de soleil', 'evening'],
  '🌙': ['nuit', 'soir', 'night', 'lune'],
  '☀️': ['soleil', 'jour', 'soleil', 'sun', 'beau temps'],
  // sport / santé
  '🏃': ['course', 'running', 'sport', 'footing'],
  '🚶': ['marche', 'promenade', 'walk'],
  '🚴': ['velo', 'cyclisme', 'bike', 'sport'],
  '🏋️': ['musculation', 'gym', 'sport', 'muscles'],
  '🧘': ['yoga', 'meditation', 'detente', 'zen'],
  '⚽': ['football', 'foot', 'sport'],
  '🏀': ['basket', 'basketball', 'sport'],
  '🎾': ['tennis', 'sport'],
  '🏐': ['volley', 'sport'],
  '🏈': ['football americain', 'sport'],
  '⚾': ['baseball', 'sport'],
  '🎳': ['bowling', 'sport'],
  '🥊': ['boxe', 'sport'],
  '🏊': ['natation', 'piscine', 'swim', 'sport'],
  '🚣': ['aviron', 'rame', 'sport'],
  '🏄': ['surf', 'sport'],
  '🛹': ['skate', 'sport'],
  '💊': ['medicament', 'pilule', 'sante', 'pharmacie'],
  '🩹': ['pansement', 'blessure', 'sante', 'bobos'],
  '🩺': ['stethoscope', 'medecin', 'sante', 'docteur'],
  '💉': ['vaccin', 'piqure', 'sante', 'medecin'],
  '🏥': ['hopital', 'sante', 'medecin', 'urgence'],
  '😴': ['dormir', 'sommeil', 'nuit', 'sleep', 'fatigue'],
  '🛌': ['lit', 'dormir', 'sleep'],
  '🩼': ['blessure', 'sante'],
  '🦽': ['handicap', 'fauteuil', 'accessibilite'],
  // loisirs
  '🎮': ['jeu video', 'gaming', 'console', 'jouer'],
  '🎲': ['jeu', 'des', 'societe', 'game'],
  '🎵': ['musique', 'note', 'music'],
  '🎸': ['guitare', 'musique', 'instrument'],
  '🎹': ['piano', 'clavier', 'musique', 'instrument'],
  '🎤': ['chant', 'micro', 'karaoke', 'musique'],
  '🎬': ['cinema', 'film', 'clap', 'movie'],
  '📺': ['tele', 'television', 'tv', 'serie'],
  '🎧': ['casque', 'musique', 'ecouter', 'headphones'],
  '🎨': ['peinture', 'art', 'dessin', 'artistique'],
  '📷': ['photo', 'appareil photo', 'camera', 'souvenir'],
  '🎥': ['video', 'camera', 'filmer'],
  '🎭': ['theatre', 'masques', 'spectacle'],
  '🎪': ['cirque', 'spectacle'],
  // voyage
  '✈️': ['avion', 'voyage', 'avion', 'plane', 'voyage', 'decollage'],
  '🚗': ['voiture', 'auto', 'car', 'conduire', 'trajet'],
  '🚕': ['taxi', 'voiture', 'uber'],
  '🚌': ['bus', 'transport', 'voyage'],
  '🚑': ['ambulance', 'urgence', 'sante'],
  '🚒': ['pompier', 'incendie', 'urgence'],
  '🚜': ['tracteur', 'ferme', 'champ'],
  '🛵': ['scooter', 'transport'],
  '🚲': ['velo', 'bike', 'transport'],
  '🧳': ['valise', 'voyage', 'bagage', 'luggage'],
  '🗺️': ['carte', 'map', 'voyage', 'itineraire'],
  '🧭': ['boussole', 'orientation', 'voyage'],
  '🏖️': ['plage', 'vacances', 'mer', 'ete'],
  '⛰️': ['montagne', 'randonnee', 'voyage'],
  '🏕️': ['camping', 'tente', 'vacances', 'nature'],
  '🏰': ['chateau', 'voyage', 'monument'],
  '🚀': ['fusee', 'espace', 'decollage', 'rapide'],
  '⛵': ['voilier', 'bateau', 'mer', 'voile'],
  '⚓': ['ancre', 'bateau', 'port', 'marin'],
  // fêtes / famille
  '🎁': ['cadeau', 'present', 'gift', 'anniversaire', 'noel'],
  '🎉': ['fete', 'celebration', 'party', 'anniversaire', 'confetti'],
  '🎊': ['fete', 'celebration', 'confettis'],
  '🎈': ['ballon', 'fete', 'anniversaire'],
  '🎄': ['noel', 'sapin', 'christmas', 'fetes'],
  '🎃': ['halloween', 'citrouille'],
  '🕎': ['hanouka', 'fete'],
  '🪔': ['diya', 'fete des lumieres'],
  '🏆': ['trophée', 'victoire', 'gagnant', 'champion', 'sport'],
  '🥇': ['medaille or', 'premier', 'victoire'],
  '🥈': ['medaille argent', 'deuxieme'],
  '🥉': ['medaille bronze', 'troisieme'],
  '👨‍👩‍👧‍👦': ['famille', 'parents', 'enfants', 'family'],
  '👶': ['bebe', 'naissance', 'baby'],
  '🍼': ['biberon', 'bebe', 'lait'],
  '💑': ['couple', 'amour', 'mariage', 'love'],
  '❤️': ['coeur', 'amour', 'love', 'aime'],
  '💔': ['coeur brise', 'triste', 'rupture'],
  '👍': ['pouce haut', 'ok', 'bien', 'like', 'accord'],
  '👎': ['pouce bas', 'pas ok', 'desaccord', 'dislike'],
  '👏': ['bravo', 'applaudir', 'clap', 'felicitations'],
  '🙏': ['merci', 'prier', 'please', 'suplier'],
  '💪': ['muscle', 'force', 'fort', 'courage', 'effort'],
  '🤝': ['poignee de main', 'accord', 'deal', 'partenariat'],
  '👋': ['salut', 'bonjour', 'au revoir', 'bye', 'hello', 'coucou'],
  '✨': ['paillettes', 'magie', 'brillant', 'nouveau', 'star'],
  '🔥': ['feu', 'chaud', 'tendance', 'hot', 'incendie'],
  '⚡': ['eclair', 'rapide', 'energie', 'electricite'],
  '🚨': ['alerte', 'police', 'urgence', 'danger', 'sirene'],
  '❓': ['question', 'aide', 'quoi'],
  '❗': ['exclamation', 'important', 'attention'],
  '💯': ['cent', 'parfait', 'score', 'top'],
  '🚫': ['interdit', 'stop', 'no', 'defendu'],
  // argent / admin
  '💶': ['euro', 'argent', 'euros', 'money', 'banque'],
  '💵': ['dollars', 'argent', 'billets', 'money', 'cash'],
  '💳': ['carte bancaire', 'paiement', 'carte', 'credit', 'cb'],
  '💰': ['argent', 'sac', 'riche', 'money', 'economies'],
  '🪙': ['piece', 'monnaie', 'coin', 'argent'],
  '🏦': ['banque', 'bank', 'argent'],
  '📄': ['document', 'papier', 'page', 'contrat'],
  '📑': ['documents', 'dossier', 'classeurs'],
  '📁': ['dossier', 'fichiers', 'folder', 'archives'],
  '🗃️': ['cartotheque', 'archives', 'boites'],
  '⚖️': ['justice', 'balance', 'loi', 'avocat'],
  '🛡️': ['bouclier', 'protection', 'securite', 'assurance'],
  '📮': ['boite aux lettres', 'courrier', 'poste'],
  '📫': ['courrier recu', 'mail'],
};

/// Normalise une chaîne pour la recherche : minuscules, sans accents.
String _normalize(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[àâä]'), 'a')
    .replaceAll(RegExp(r'[éèêë]'), 'e')
    .replaceAll(RegExp(r'[ìíîï]'), 'i')
    .replaceAll(RegExp(r'[òôö]'), 'o')
    .replaceAll(RegExp(r'[ùûü]'), 'u')
    .replaceAll(RegExp(r'[ç]'), 'c')
    .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');

/// Recherche des emojis par mots-clés (français/anglais) : ex. « lait » → 🥛.
/// Retourne les emojis dont un mot-clé contient la requête normalisée.
/// Une requête vide retourne une liste vide (on retombe sur les catégories).
List<String> searchEmojis(String query) {
  final q = _normalize(query).trim();
  if (q.isEmpty) return const [];
  final out = <String>[];
  for (final e in emojiKeywords.entries) {
    if (e.key == q || e.value.any((k) => _normalize(k).contains(q))) {
      out.add(e.key);
    }
  }
  // les emojis les plus récemment utilisés d'abord s'ils matchent
  return out;
}

/// Ajoute [emoji] en tête des récents (max [max] conservés, sans doublon).
List<String> pushRecentEmoji(List<String> recent, String emoji, {int max = 12}) {
  final out = [emoji, ...recent.where((e) => e != emoji)];
  return out.length > max ? out.sublist(0, max) : out;
}

/// ============================================================================
/// Extraction d'un emoji en TÊTE de chaîne.
///
/// On n'utilise PAS `\p{Emoji}` seul : cette propriété inclut les chiffres
/// ASCII (0-9, #, *) — « 18h » serait sinon pris pour un emoji « 1 ».
/// On cible les vrais pictos (plages Unicode + drapeaux + ZWJ + FE0F + keycap).
/// ============================================================================
final RegExp leadingEmojiRegExp = RegExp(
  r'^((?:[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{1F1E6}-\u{1F1FF}])(?:\uFE0F|\u20E3|\u200D|[\u{1F1E6}-\u{1F1FF}]|\p{Emoji_Modifier}|[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}])*)\s*',
  unicode: true,
);

/// Découpe [text] : retourne (emoji en tête ou null, reste du texte sans cet emoji).
(String?, String) splitLeadingEmoji(String text) {
  final t = text.trimLeft();
  final m = leadingEmojiRegExp.firstMatch(t);
  if (m == null || m.group(1) == null) return (null, text.trim());
  return (m.group(1), t.substring(m.end).trim());
}

/// Retire l'emoji éventuellement présent en tête de [text].
String stripLeadingEmoji(String text) => splitLeadingEmoji(text).$2;
