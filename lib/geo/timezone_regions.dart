/// ============================================================================
/// Géo du fuseau horaire : à partir d'une zone IANA (ex. 'Africa/Abidjan'),
/// on déduit le pays puis les régions / départements / grandes villes proposés
/// dans les réglages (à la place d'une liste de régions françaises en dur).
///
/// Les libellés sont en français (stockés tels quels dans les réglages) et
/// traduits à l'affichage via T() quand la langue est l'anglais.
/// ============================================================================
library geo.timezone_regions;

/// Zone effective : celle choisie dans les réglages, sinon le fuseau local.
String effectiveZone(String timeZoneName, String localZone) =>
    timeZoneName.isEmpty ? localZone : timeZoneName;

/// Pays (libellé FR) associé à une zone IANA. Map curatée des zones usuelles ;
/// repli : '' (inconnu) → l'UI affiche alors la zone elle-même.
const Map<String, String> _zoneCountry = {
  // France & outre-mer
  'Europe/Paris': 'France',
  'America/Guadeloupe': 'Guadeloupe', 'America/Martinique': 'Martinique', 'America/Cayenne': 'Guyane',
  'Indian/Reunion': 'La Réunion', 'Indian/Mayotte': 'Mayotte', 'America/Miquelon': 'Saint-Pierre-et-Miquelon',
  'Pacific/Noumea': 'Nouvelle-Calédonie', 'Pacific/Tahiti': 'Polynésie française', 'Pacific/Wallis': 'Wallis-et-Futuna',
  // Europe proche
  'Europe/London': 'Royaume-Uni', 'Europe/Dublin': 'Irlande', 'Europe/Lisbon': 'Portugal', 'Europe/Madrid': 'Espagne',
  'Europe/Andorra': 'Andorre', 'Europe/Brussels': 'Belgique', 'Europe/Amsterdam': 'Pays-Bas', 'Europe/Berlin': 'Allemagne',
  'Europe/Munich': 'Allemagne', 'Europe/Zurich': 'Suisse', 'Europe/Geneva': 'Suisse', 'Europe/Vienna': 'Autriche',
  'Europe/Rome': 'Italie', 'Europe/Vatican': 'Vatican', 'Europe/Monaco': 'Monaco', 'Europe/Luxembourg': 'Luxembourg',
  'Europe/Stockholm': 'Suède', 'Europe/Oslo': 'Norvège', 'Europe/Copenhagen': 'Danemark', 'Europe/Helsinki': 'Finlande',
  'Europe/Warsaw': 'Pologne', 'Europe/Prague': 'Tchéquie', 'Europe/Budapest': 'Hongrie', 'Europe/Athens': 'Grèce',
  'Europe/Bucharest': 'Roumanie', 'Europe/Sofia': 'Bulgarie', 'Europe/Kyiv': 'Ukraine', 'Europe/Moscow': 'Russie',
  'Europe/Istanbul': 'Turquie', 'Atlantic/Azores': 'Açores (Portugal)', 'Atlantic/Madeira': 'Madère (Portugal)',
  // Amériques
  'America/New_York': 'États-Unis', 'America/Chicago': 'États-Unis', 'America/Denver': 'États-Unis',
  'America/Los_Angeles': 'États-Unis', 'America/Anchorage': 'États-Unis', 'America/Phoenix': 'États-Unis',
  'America/Toronto': 'Canada', 'America/Vancouver': 'Canada', 'America/Montreal': 'Canada', 'America/Halifax': 'Canada',
  'America/Mexico_City': 'Mexique', 'America/Tijuana': 'Mexique', 'America/Sao_Paulo': 'Brésil', 'America/Manaus': 'Brésil',
  'America/Argentina/Buenos_Aires': 'Argentine', 'America/Santiago': 'Chili', 'America/Bogota': 'Colombie', 'America/Lima': 'Pérou',
  'America/Caracas': 'Venezuela', 'America/Havana': 'Cuba', 'America/Panama': 'Panama', 'Pacific/Honolulu': 'Hawaï (États-Unis)',
  // Afrique
  'Africa/Abidjan': 'Côte d’Ivoire', 'Africa/Accra': 'Ghana', 'Africa/Lagos': 'Nigeria', 'Africa/Cairo': 'Égypte',
  'Africa/Casablanca': 'Maroc', 'Africa/Algiers': 'Algérie', 'Africa/Tunis': 'Tunisie', 'Africa/Dakar': 'Sénégal',
  'Africa/Douala': 'Cameroun', 'Africa/Kinshasa': 'RD Congo', 'Africa/Luanda': 'Angola', 'Africa/Johannesburg': 'Afrique du Sud',
  'Africa/Nairobi': 'Kenya', 'Africa/Addis_Ababa': 'Éthiopie', 'Africa/Dar_es_Salaam': 'Tanzanie', 'Indian/Antananarivo': 'Madagascar',
  // Asie / Océanie
  'Asia/Dubai': 'Émirats arabes unis', 'Asia/Riyadh': 'Arabie saoudite', 'Asia/Tehran': 'Iran', 'Asia/Karachi': 'Pakistan',
  'Asia/Kolkata': 'Inde', 'Asia/Colombo': 'Sri Lanka', 'Asia/Dhaka': 'Bangladesh', 'Asia/Bangkok': 'Thaïlande',
  'Asia/Singapore': 'Singapour', 'Asia/Hong_Kong': 'Hong Kong (Chine)', 'Asia/Shanghai': 'Chine', 'Asia/Taipei': 'Taïwan',
  'Asia/Tokyo': 'Japon', 'Asia/Seoul': 'Corée du Sud', 'Asia/Jakarta': 'Indonésie', 'Asia/Manila': 'Philippines',
  'Asia/Ho_Chi_Minh': 'Vietnam', 
  'Australia/Sydney': 'Australie', 'Australia/Melbourne': 'Australie', 'Australia/Perth': 'Australie', 'Australia/Brisbane': 'Australie',
  'Pacific/Auckland': 'Nouvelle-Zélande', 'Pacific/Fiji': 'Fidji',
};

/// Pays d'une zone IANA ('' si inconnu).
String countryForZone(String zone) {
  if (zone.isEmpty) return '';
  final c = _zoneCountry[zone];
  if (c != null && c.isNotEmpty) return c;
  // repli heuristique : Europe/Paris -> Europe ; on tente la ville
  return '';
}

/// Subdivisions proposées pour une zone : régions/départements (France),
/// États/provinces/régions pour les principaux pays, sinon liste vide
/// (l'UI proposera alors seulement le pays).
const Map<String, List<String>> _countrySubdivisions = {
  'France': [
    'France métropolitaine', 'Guadeloupe', 'Martinique', 'Guyane', 'La Réunion', 'Mayotte',
    'Saint-Pierre-et-Miquelon', 'Nouvelle-Calédonie', 'Polynésie française', 'Wallis-et-Futuna',
  ],
  'Côte d’Ivoire': [
    'Abidjan', 'Yamoussoukro', 'Bouaké', 'San-Pédro', 'Korhogo', 'Daloa', 'Man', 'Gagnoa', 'Divo', 'Abengourou', 'Agboville', 'Anyama',
  ],
  'Maroc': ['Casablanca-Settat', 'Rabat-Salé-Kénitra', 'Fès-Meknès', 'Marrakech-Safi', 'Tanger-Tétouan-Al Hoceïma', 'Souss-Massa', 'Drâa-Tafilalet', 'Oriental', 'Guelmim-Oued Noun', 'Laâyoune-Sakia El Hamra', 'Dakhla-Oued Ed-Dahab', 'Béni Mellal-Khénifra'],
  'Algérie': ['Alger', 'Oran', 'Constantine', 'Annaba', 'Blida', 'Sétif', 'Tizi Ouzou', 'Béjaïa', 'Tlemcen', 'Batna', 'Biskra', 'Ouargla'],
  'Tunisie': ['Tunis', 'Sfax', 'Sousse', 'Kairouan', 'Bizerte', 'Gabès', 'Ariana', 'Gafsa', 'Monastir', 'Médenine'],
  'Sénégal': ['Dakar', 'Thiès', 'Kaolack', 'Saint-Louis', 'Ziguinchor', 'Diourbel', 'Louga', 'Tambacounda', 'Mbour', 'Kolda'],
  'Cameroun': ['Centre (Yaoundé)', 'Littoral (Douala)', 'Ouest (Bafoussam)', 'Nord-Ouest (Bamenda)', 'Sud-Ouest (Buéa)', 'Nord (Garoua)', 'Adamaoua (Ngaoundéré)', 'Est (Bertoua)', 'Sud (Ebolowa)', 'Extrême-Nord (Maroua)'],
  'États-Unis': [
    'Alabama', 'Alaska', 'Arizona', 'Arkansas', 'Californie', 'Caroline du Nord', 'Caroline du Sud', 'Colorado', 'Connecticut', 'Dakota du Nord',
    'Dakota du Sud', 'Delaware', 'Floride', 'Géorgie', 'Hawaï', 'Idaho', 'Illinois', 'Indiana', 'Iowa', 'Kansas', 'Kentucky', 'Louisiane',
    'Maine', 'Maryland', 'Massachusetts', 'Michigan', 'Minnesota', 'Mississippi', 'Missouri', 'Montana', 'Nebraska', 'Nevada', 'New Hampshire',
    'New Jersey', 'New York', 'Nouveau-Mexique', 'Ohio', 'Oklahoma', 'Oregon', 'Pennsylvanie', 'Rhode Island', 'Tennessee', 'Texas', 'Utah',
    'Vermont', 'Virginie', 'Washington', 'Virginie-Occidentale', 'Wisconsin', 'Wyoming',
  ],
  'Canada': ['Alberta', 'Colombie-Britannique', 'Île-du-Prince-Édouard', 'Manitoba', 'Nouveau-Brunswick', 'Nouvelle-Écosse', 'Nunavut', 'Ontario', 'Québec', 'Saskatchewan', 'Terre-Neuve-et-Labrador', 'Territoires du Nord-Ouest', 'Yukon'],
  'Royaume-Uni': ['Angleterre', 'Écosse', 'Pays de Galles', 'Irlande du Nord'],
  'Allemagne': ['Bade-Wurtemberg', 'Bavière', 'Berlin', 'Brandebourg', 'Brême', 'Hambourg', 'Hesse', 'Mecklembourg-Poméranie-Occidentale', 'Basse-Saxe', 'Rhénanie-du-Nord-Westphalie', 'Rhénanie-Palatinat', 'Sarre', 'Saxe', 'Saxe-Anhalt', 'Schleswig-Holstein', 'Thuringe'],
  'Espagne': ['Andalousie', 'Aragon', 'Asturies', 'Baléares', 'Canaries', 'Cantabrie', 'Castille-et-León', 'Castille-La Manche', 'Catalogne', 'Estrémadure', 'Galice', 'La Rioja', 'Madrid', 'Murcie', 'Navarre', 'Pays basque', 'Valence'],
  'Italie': ['Abruzzes', 'Basilicate', 'Calabre', 'Campanie', 'Émilie-Romagne', 'Frioul-Vénétie Julienne', 'Latium', 'Ligurie', 'Lombardie', 'Marches', 'Molise', 'Ombrie', 'Piémont', 'Pouilles', 'Sardaigne', 'Sicile', 'Toscane', 'Trentin-Haut-Adige', 'Vallée d’Aoste', 'Vénétie'],
  'Belgique': ['Flandre', 'Wallonie', 'Bruxelles-Capitale'],
  'Suisse': ['Zurich', 'Berne', 'Vaud', 'Genève', 'Bâle', 'Valais', 'Tessin'],
  'Australie': ['Nouvelle-Galles du Sud', 'Victoria', 'Queensland', 'Australie-Méridionale', 'Australie-Occidentale', 'Tasmanie', 'Territoire du Nord', 'Territoire de la capitale australienne'],
  'Brésil': ['Acre', 'Alagoas', 'Amapá', 'Amazonas', 'Bahia', 'Ceará', 'Distrito Federal', 'Espírito Santo', 'Goiás', 'Maranhão', 'Mato Grosso', 'Mato Grosso do Sul', 'Minas Gerais', 'Pará', 'Paraíba', 'Paraná', 'Pernambuco', 'Piauí', 'Rio de Janeiro', 'Rio Grande do Norte', 'Rio Grande do Sul', 'Rondônia', 'Roraima', 'Santa Catarina', 'São Paulo', 'Sergipe', 'Tocantins'],
};

/// Subdivisions (libellés FR) proposées pour une zone IANA.
/// Si le pays est inconnu ou sans liste : [country] seul, ou [] si inconnu.
List<String> subdivisionsForZone(String zone) {
  final country = countryForZone(zone);
  if (country.isEmpty) return const [];
  return _countrySubdivisions[country] ?? [country];
}

/// Valeur de région par défaut quand on choisit une zone :
/// le pays si pas de subdivisions, sinon la 1ʳᵉ subdivision (métropole pour la France).
String defaultRegionForZone(String zone) {
  final subs = subdivisionsForZone(zone);
  if (subs.isEmpty) return countryForZone(zone);
  return subs.first;
}
