// ============================================================================
// Catalogue de produits habituels proposé quand on choisit un magasin.
// Taxonomie et listes reprises du projet la liste de courses maison (même auteur, projet libre) :
// 19 rayons de grande surface FR, avec émoji et produits usuels en français.
// ============================================================================

/// Catégorie de produits : émoji + nom + liste de produits usuels.
class ProductCategory {
  const ProductCategory(this.emoji, this.name, this.products);
  final String emoji;
  final String name;
  final List<String> products;
}

const productCatalog = <ProductCategory>[
  ProductCategory('🍎', 'Fruits', [
    'Pomme', 'Poire', 'Banane', 'Orange', 'Citron', 'Citron vert', 'Fraise', 'Raisin',
    'Pêche', 'Nectarine', 'Brugnon', 'Abricot', 'Prune', 'Pruneau', 'Melon', 'Pastèque',
    'Kiwi', 'Ananas', 'Mangue', 'Clémentine', 'Pamplemousse', 'Avocat', 'Cerise',
    'Myrtille', 'Framboise', 'Mûre', 'Figue', 'Grenade', 'Litchi', 'Coing', 'Kaki',
    'Papaye', 'Fruit de la passion', 'Dattes', 'Noix de coco', 'Fruits secs',
    'Abricot sec', 'Raisin sec', 'Cranberries', 'Châtaigne', 'Marron',
    'Pomme Golden', 'Pomme Granny', 'Pomme Gala', 'Pomme Pink Lady', 'Poire Williams',
    'Poire Conference', 'Banane plantain', 'Melon Charentais', 'Ananas Victoria',
    'Kiwi gold', 'Avocat Hass', 'Orange sanguine', 'Fraise gariguette',
  ]),
  ProductCategory('🥕', 'Légumes', [
    'Carotte', 'Tomate', 'Salade', 'Oignon', 'Ail', 'Pommes de terre', 'Courgette',
    'Poivron', 'Laitue', 'Chou', 'Chou-fleur', 'Brocoli', 'Haricots verts', 'Petits pois',
    'Maïs', 'Concombre', 'Radis', 'Navet', 'Céleri', 'Céleri-rave', 'Poireau', 'Épinards',
    'Endive', 'Artichaut', 'Asperge', 'Aubergine', 'Potiron', 'Betterave', 'Fenouil',
    'Courge', 'Patate douce', 'Échalote', 'Roquette', 'Mâche', 'Chou rouge',
    'Chou de Bruxelles', 'Chou chinois', 'Pak choï', 'Blette', 'Topinambour', 'Panais',
    'Rutabaga', 'Oignon rouge', 'Oignon nouveau', 'Gingembre', 'Curcuma frais',
    'Persil', 'Coriandre', 'Basilic', 'Thym', 'Romarin', 'Laurier', 'Ciboulette', 'Menthe',
    'Aneth', 'Estragon', 'Sauge', 'Origan', 'Tomate cerise', 'Tomate cœur de bœuf',
    'Mesclun', 'Iceberg', 'Batavia', 'Pousses de soja', 'Salade composée', 'Crudités',
    'Kale', 'Chou romanesco', 'Butternut', 'Potimarron', 'Poivron rouge', 'Radis noir',
  ]),
  ProductCategory('🍄', 'Champignons', [
    'Champignons de Paris', 'Pleurote', 'Shiitake', 'Girolle', 'Chanterelle', 'Cèpe',
    'Morille', 'Trompette de la mort', 'Pied de mouton', 'Portobello', 'Enoki',
    'Champignons forestiers', 'Champignons séchés', 'Champignons émincés',
    'Bolets', 'Conserve de champignons',
  ]),
  ProductCategory('🥛', 'Crèmerie & œufs', [
    'Lait', 'Lait entier', 'Lait demi-écrémé', 'Lait écrémé', 'Lait bio', 'Beurre',
    'Beurre demi-sel', 'Beurre doux', 'Fromage', 'Yaourt', 'Yaourt nature',
    'Yaourt aux fruits', 'Crème fraîche', 'Crème liquide', 'Crème épaisse',
    'Fromage blanc', 'Faisselle', 'Petit suisse', 'Roquefort', 'Camembert', 'Brie',
    'Comté', 'Emmental', 'Morbier', 'Reblochon', 'Chèvre', 'Feta', 'Mozzarella',
    'Parmesan', 'Râpé', 'Boursin', 'Kiri', 'Babybel', 'Lait concentré', 'Lait en poudre',
    'Lait végétal', "Lait d'amande", 'Lait de soja', "Lait d'avoine", 'Lait de riz',
    'Lait de coco', 'Œufs', 'Skyr', 'Yaourt grec', 'Mascarpone', 'Ricotta',
    'Vache qui rit', 'Caprice des dieux', 'Saint-nectaire', 'Raclette', 'Cantal',
    'Beaufort', 'Gruyère', 'Burrata', 'Margarine', 'Kéfir', 'Yaourt à boire', 'Actimel',
  ]),
  ProductCategory('🍖', 'Viandes', [
    'Poulet', 'Viande hachée', 'Steak', 'Bœuf', 'Porc', 'Agneau', 'Dinde', 'Canard',
    'Veau', 'Escalope', 'Côte de bœuf', 'Entrecôte', 'Rôti', 'Cuisses de poulet',
    'Filet de poulet', 'Steak haché', 'Gigot', 'Travers', 'Saucisse de Toulouse',
    'Blanc de poulet', 'Aile de poulet', 'Pilons', 'Magret', 'Magret de canard',
    'Confit de canard', 'Bavette', 'Rumsteck', 'Filet mignon', 'Côtelette', 'Jarret',
    'Épaule', 'Viande', 'Lapin', 'Pintade', 'Caille', 'Gibier', 'Chevreuil',
    'Bœuf bourguignon', 'Blanquette', 'Rôti de porc', 'Côte de porc', 'Brochettes',
    'Kebab', 'Merguez',
  ]),
  ProductCategory('🥓', 'Charcuterie', [
    'Jambon', 'Bacon', 'Lardons', 'Saucisson', 'Saucisses', 'Merguez', 'Chipolatas',
    'Andouille', 'Boudin noir', 'Foie gras', 'Charcuterie', 'Pâté', 'Rillettes',
    'Terrine', 'Jambon blanc', 'Jambon cru', 'Chorizo', 'Mortadelle', 'Coppa',
    'Pancetta', 'Prosciutto', 'Jambon de Parme', 'Jambon ibérique', 'Speck', 'Salami',
    'Rosette', 'Saucisson sec', 'Saucisse sèche', 'Boudin blanc', 'Galantine',
    'Jambon supérieur', 'Blanc de dinde', 'Blanc de poulet tranché', 'Cervelas',
  ]),
  ProductCategory('🐟', 'Poissonnerie', [
    'Saumon', 'Filet de poisson', 'Sardines', 'Thon', 'Maquereau', 'Cabillaud', 'Truite',
    'Crevettes', 'Moules', 'Saumon fumé', 'Poisson', 'Fruits de mer', 'Calamar',
    'Anchois', 'Colin', 'Lieu', 'Bar', 'Dorade', 'Sole', 'Haddock', 'Surimi', 'Homard',
    'Crabe', 'Huîtres', 'Coquilles Saint-Jacques', 'Bulots', 'Palourdes', 'Oursin',
    'Langoustines', 'Pavé de saumon', 'Thon albacore', 'Hareng', 'Merlan', 'Lotte',
    'Rouget', 'Poisson pané', 'Bâtonnets de poisson',
  ]),
  ProductCategory('🥖', 'Boulangerie', [
    'Pain', 'Baguette', 'Baguette tradition', 'Ficelle', 'Flûte', 'Croissants',
    'Pain au chocolat', 'Chocolatine', 'Brioche', 'Brioche tressée', 'Pain de mie',
    'Pain de campagne', 'Pain complet', 'Pain aux céréales', 'Pain de seigle',
    'Pain aux noix', 'Pain aux olives', 'Biscottes', 'Viennoiserie', 'Ciabatta',
    'Focaccia', 'Bagel', 'Muffin', 'Pain hamburger', 'Wraps', 'Tortillas',
    'Pain aux raisins', 'Chausson aux pommes', 'Pain au lait', 'Pita', 'Naan',
    'Galette', 'Crêpe', 'Gaufre', 'Kouign-amann', 'Palmier', 'Pain sans gluten', 'Toast',
    'Pretzel', 'Burger bun', 'Hot-dog pain',
  ]),
  ProductCategory('🧃', 'Boissons', [
    'Eau', 'Eau minérale', 'Eau de source', 'Eau pétillante', 'Eau gazeuse',
    "Jus d'orange", 'Jus de pomme', 'Jus de fruits', 'Jus de raisin', 'Jus de tomate',
    'Nectar', 'Soda', 'Cola', 'Limonade', 'Sirop', 'Smoothie', 'Thé glacé',
    'Boisson énergisante', 'Champagne', 'Prosecco', 'Crémant', 'Cidre', 'Vin rouge',
    'Vin blanc', 'Vin rosé', 'Bière', 'Bière sans alcool', 'Pastis', 'Whisky', 'Rhum',
    'Vodka', 'Gin', 'Café', 'Café soluble', 'Café moulu', 'Thé', 'Thé vert', 'Thé noir',
    'Infusion', 'Tisane', 'Kombucha',
  ]),
  ProductCategory('🫙', 'Épicerie', [
    'Pâtes', 'Spaghetti', 'Penne', 'Tagliatelles', 'Lasagnes', 'Gnocchi', 'Ravioli',
    'Riz', 'Riz basmati', 'Riz complet', 'Riz sushi', 'Semoule', 'Couscous', 'Quinoa',
    'Boulgour', 'Nouilles', 'Tapioca', 'Lentilles', 'Pois chiches', 'Haricots rouges',
    'Haricots blancs', 'Pois cassés', 'Huile', "Huile d'olive", 'Huile de tournesol',
    'Huile de sésame', 'Vinaigre', 'Vinaigre balsamique', 'Sel', 'Poivre', 'Sucre',
    'Sucre glace', 'Cassonade', 'Farine', 'Levure', 'Maïzena', 'Chapelure', 'Miel',
    'Confiture', 'Moutarde', 'Ketchup', 'Mayonnaise', 'Sauce tomate', 'Coulis',
    'Concentré de tomates', 'Conserves', 'Thon en boîte', 'Maïs en boîte',
    'Bouillon cube', 'Épices', 'Paprika', 'Cumin', 'Curry', 'Curcuma', 'Cannelle',
    'Vanille', 'Sauce soja', 'Pesto', 'Compote en pot',
  ]),
  ProductCategory('🍿', 'Snacks & apéro', [
    'Chips', 'Chips nature', 'Chips barbecue', 'Chips paprika', 'Cacahuètes',
    'Cacahuètes grillées', 'Pistaches', 'Noix de cajou', 'Noix', 'Noisettes', 'Olives',
    'Olives vertes', 'Olives noires', 'Cornichons', 'Pickles', 'Popcorn', 'Bretzels',
    'Crackers', 'Houmous', 'Guacamole', 'Tapenade', 'Tzatziki', "Caviar d'aubergine",
    'Biscuits apéritifs', 'Nachos', 'Salsa', 'Pringles', 'Doritos', 'Mélange apéritif',
  ]),
  ProductCategory('🍰', 'Desserts', [
    'Tiramisu', 'Mousse au chocolat', 'Crème brûlée', 'Crème caramel', 'Flan',
    'Île flottante', 'Profiteroles', 'Éclair au chocolat', 'Millefeuille',
    'Tarte aux pommes', 'Tarte Tatin', 'Tarte au citron', 'Cheesecake',
    'Fondant au chocolat', 'Brownie', 'Clafoutis', 'Riz au lait', 'Panna cotta',
    'Gâteau', 'Gâteau au chocolat', 'Fraisier', 'Forêt noire', 'Opéra', 'Saint-Honoré',
    'Paris-Brest', 'Religieuse', 'Charlotte', 'Bûche', 'Galette des rois',
    'Yaourt dessert', 'Mousse citron', 'Entremets',
  ]),
  ProductCategory('🍬', 'Sucré / confiserie', [
    'Chocolat', 'Chocolat noir', 'Chocolat au lait', 'Chocolat blanc', 'Biscuits',
    'Nutella', 'Pâte à tartiner', 'Confiture', 'Miel', 'Céréales', 'Muesli',
    "Flocons d'avoine", 'Bonbons', 'Compote', 'Barre chocolatée', 'Madeleines', 'Cookies',
    'Speculoos', 'Petit beurre', 'Sablés', 'Nougat', 'Caramel', 'Praline', 'Chewing-gum',
    'Sucettes', 'Marshmallows', 'Corn flakes', 'Granola', 'Barres céréalières',
  ]),
  ProductCategory('🧊', 'Surgelés', [
    'Glaces', 'Glace vanille', 'Glace chocolat', 'Glace fraise', 'Sorbet',
    'Bâtonnet glacé', 'Magnum', 'Ben & Jerry’s', 'Légumes surgelés', 'Frites surgelées',
    'Petits pois surgelés', 'Épinards surgelés', 'Brocolis surgelés', 'Plats préparés',
    'Pizza surgelée', 'Lasagnes surgelées', 'Quiche surgelée', 'Nuggets', 'Cordon bleu',
    'Poisson pané surgelé', 'Steak haché surgelé', 'Nems', 'Samoussas', 'Feuilles de brick',
    'Pâte feuilletée', 'Fruits surgelés', 'Framboises surgelées', 'Pain surgelé',
    'Viennoiseries surgelées', 'Parmentier surgelé', 'Pommes noisettes',
  ]),
  ProductCategory('🧼', 'Hygiène & soins', [
    'Savon', 'Shampoing', 'Après-shampoing', 'Gel douche', 'Dentifrice',
    'Brosse à dents', 'Fil dentaire', 'Bain de bouche', 'Déodorant', 'Déodorant spray',
    'Rasoir', 'Mousse à raser', 'Après-rasage', 'Crème hydratante', 'Crème solaire',
    'Après-soleil', 'Cotons', 'Coton-tiges', 'Lingettes', 'Mouchoirs', 'Papier toilette',
    'Serviettes hygiéniques', 'Tampons', 'Protege-slips', 'Gel hydroalcoolique',
    'Masque visage', 'Sérum', 'Vernis', 'Démaquillant',
  ]),
  ProductCategory('🧹', 'Entretien de la maison', [
    'Lessive', 'Lessive liquide', 'Lessive capsules', 'Lessive poudre', 'Adoucissant',
    'Détachant', 'Liquide vaisselle', 'Tablettes lave-vaisselle', 'Sel régénérant',
    'Éponge', 'Éponges', 'Essuie-tout', 'Sacs poubelle', 'Produit multi-usages',
    'Nettoyant sol', 'Nettoyant vitres', 'Nettoyant salle de bain', 'Détartrant',
    'Javel', 'Désinfectant', 'Déboucheur WC', 'Gel WC', 'Désodorisant', 'Bougie parfumée',
    'Encens', 'Film alimentaire', 'Papier aluminium', 'Papier cuisson', 'Sacs congélation',
    'Gants ménagers', 'Balai', 'Serpillière', 'Seau', 'Microfibre', 'Chiffon',
    'Bicarbonate', 'Vinaigre blanc', 'Cristaux de soude', 'Savon noir', 'Allumettes',
    'Piles', 'Ampoules',
  ]),
  ProductCategory('🐾', 'Animaux', [
    'Croquettes chien', 'Croquettes chat', 'Croquettes senior', 'Pâtée chien', 'Pâtée chat',
    'Pâtée chaton', 'Lait chaton', 'Litière', 'Litière agglomérante', 'Litière végétale',
    'Sable litière', 'Friandises chien', 'Friandises chat', 'Jouet chien', 'Jouet chat',
    'Arbre à chat', 'Laisses', 'Collier', 'Gamelle', 'Fontaine à eau', 'Os à mâcher',
    'Antipuces', 'Vermifuge', 'Shampoing chien', 'Brosse chien',
  ]),
  ProductCategory('🍼', 'Bébé', [
    'Lait infantile', 'Lait 1er âge', 'Lait 2e âge', 'Lait 3e âge', 'Lait de croissance',
    'Couches', 'Couches-culottes', 'Couches taille 3', 'Couches taille 4', 'Couches taille 5',
    'Couches naissance', 'Lingettes bébé', 'Lingettes bébé sensitive', 'Crème pour le change',
    'Eau nettoyante bébé', 'Biberon', 'Tétine', 'Sucette', 'Petits pots', 'Petit pot légumes',
    'Petit pot fruits', 'Compotes bébé', 'Gourdes bébé', 'Céréales bébé', 'Biscuits bébé',
    'Shampoing bébé', 'Bain bébé', 'Huile bébé', 'Coton bébé',
  ]),
  ProductCategory('➕', 'Autre', [
    'Journal', 'Magazine', 'Timbre', 'Briquet', 'Pile', 'Stylo', 'Carnet',
  ]),
];

/// Tous les produits du catalogue (aplati), pour la recherche éventuelle.
final allCatalogProducts = [for (final c in productCatalog) ...c.products];

/// Devine la rubrique d'un produit saisi librement en cherchant le produit du
/// catalogue le plus proche (nom normalisé), ex. «Pommes» -> 'Fruits'.
String? guessProductCategory(String name) {
  final n = _normName(name);
  if (n.isEmpty) return null;
  // 1) correspondance exacte d'abord (tolérante au pluriel : « Pommes » == « Pomme »)
  String sing(String s) => s.endsWith('s') && s.length > 3 ? s.substring(0, s.length - 1) : s;
  for (final c in productCatalog) {
    for (final p in c.products) {
      final pn = _normName(p);
      if (pn == n || sing(pn) == sing(n)) return c.name;
    }
  }
  // 2) sinon, le produit du catalogue le PLUS COURT dont le nom apparaît comme MOT
  //    entier dans la saisie (évite « Chausson aux pommes » / « Vin » pour « Pommes »)
  String? best;
  var bestLen = 1 << 30;
  final nWord = RegExp('\\b${RegExp.escape(n)}\\b');
  for (final c in productCatalog) {
    for (final p in c.products) {
      final pn = _normName(p);
      final pWord = RegExp('\\b${RegExp.escape(pn)}\\b');
      if ((nWord.hasMatch(pn) || pWord.hasMatch(n)) && pn.length < bestLen) {
        bestLen = pn.length;
        best = c.name;
      }
    }
  }
  return best;
}

String _normName(String s) {
  const from = 'àâäéèêëîôöüûùçœæÿ';
  const to = 'aaaeeeeiioouuucaeey';
  var t = s.trim().toLowerCase();
  for (var i = 0; i < from.length; i++) {
    t = t.replaceAll(from[i], to[i]);
  }
  return t;
}
