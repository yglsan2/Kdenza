import 'package:intl/intl.dart';
import 'i18n.dart';
/// Fréquence de récurrence d'un événement.
enum RecurrenceFreq { none, daily, weekly, monthly, yearly }

/// Mode de récurrence mensuelle : le même jour du mois, ou le n-ième jour
/// de la semaine du mois (ex. « 2e mardi »).
enum MonthlyMode { dayOfMonth, nthWeekday }

class Recurrence {
  const Recurrence({
    this.freq = RecurrenceFreq.none,
    this.interval = 1,
    this.weekdays = const [],
    this.monthlyMode = MonthlyMode.dayOfMonth,
    this.nth = 1,
    this.monthDay = 1,
    this.endDate,
    this.count,
  });

  final RecurrenceFreq freq;
  final int interval;
  final List<int> weekdays;
  final MonthlyMode monthlyMode;
  final int nth;
  final int monthDay;
  final DateTime? endDate;
  final int? count;

  bool get isNone => freq == RecurrenceFreq.none;

  Recurrence copyWith({
    RecurrenceFreq? freq,
    int? interval,
    List<int>? weekdays,
    MonthlyMode? monthlyMode,
    int? nth,
    int? monthDay,
    DateTime? endDate,
    int? count,
  }) {
    return Recurrence(
      freq: freq ?? this.freq,
      interval: interval ?? this.interval,
      weekdays: weekdays ?? this.weekdays,
      monthlyMode: monthlyMode ?? this.monthlyMode,
      nth: nth ?? this.nth,
      monthDay: monthDay ?? this.monthDay,
      endDate: endDate ?? this.endDate,
      count: count ?? this.count,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'freq': freq.index,
      'interval': interval,
      'weekdays': weekdays,
      'monthlyMode': monthlyMode.index,
      'nth': nth,
      'monthDay': monthDay,
      'endDate': endDate?.toIso8601String(),
      'count': count,
    };
  }

  factory Recurrence.fromJson(Map<String, dynamic> j) {
    return Recurrence(
      // tolérant aux données corrompues : jamais d'exception, valeurs bornées
      freq: RecurrenceFreq.values[((j['freq'] as int?) ?? 0).clamp(0, RecurrenceFreq.values.length - 1)],
      interval: ((j['interval'] as int?) ?? 1).clamp(1, 999), // jamais 0 (sinon modulo par zéro)
      weekdays: ((j['weekdays'] as List?) ?? const []).map((e) => (e as int).clamp(1, 7)).toList(),
      monthlyMode: MonthlyMode.values[((j['monthlyMode'] as int?) ?? 0).clamp(0, MonthlyMode.values.length - 1)],
      nth: ((j['nth'] as int?) ?? 1).clamp(-1, 5),
      monthDay: ((j['monthDay'] as int?) ?? 1).clamp(1, 31),
      endDate: j['endDate'] == null ? null : DateTime.tryParse(j['endDate'] as String),
      count: (j['count'] as int?)?.clamp(0, 9999),
    );
  }
}

/// Marqueur temporel fixe affiché sur la grille (ex. « Midi », 12 h 00,
/// violet) : ligne horizontale colorée à cette heure, tous les jours.
class TimeMarker {
  const TimeMarker({required this.label, required this.minutes, required this.color});

  final String label;
  final int minutes; // minutes depuis minuit
  final int color; // ARGB

  TimeMarker copyWith({String? label, int? minutes, int? color}) =>
      TimeMarker(label: label ?? this.label, minutes: minutes ?? this.minutes, color: color ?? this.color);

  Map<String, dynamic> toJson() => {'label': label, 'minutes': minutes, 'color': color};

  factory TimeMarker.fromJson(Map<String, dynamic> j) => TimeMarker(
        label: j['label'] as String,
        minutes: (j['minutes'] as num).toInt(),
        color: (j['color'] as num).toInt(),
      );
}

/// Catégorie colorée (perso, pro, famille…), couleur libre.
class Category {
  const Category({required this.id, required this.name, required this.color, this.sound = ''});

  final String id;
  final String name;
  final int color; // ARGB
  final String sound; // '' = sonnerie de l'app par défaut ; sinon nom dans availableSounds

  Category copyWith({String? name, int? color, String? sound}) =>
      Category(id: id, name: name ?? this.name, color: color ?? this.color, sound: sound ?? this.sound);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color, 'sound': sound};

  factory Category.fromJson(Map<String, dynamic> j) {
    return Category(
        id: j['id'] as String,
        name: j['name'] as String,
        color: (j['color'] as num).toInt(),
        sound: (j['sound'] as String?) ?? '',
      );
  }
}

/// Habitude quotidienne (ex. « Boire 2 L d'eau ») avec couleur et emoji.
class Habit {
  const Habit({required this.id, required this.name, this.color = 0xFFFB8C00, this.emoji});

  final String id;
  final String name;
  final int color;
  final String? emoji;

  Habit copyWith({String? name, int? color, String? emoji}) =>
      Habit(id: id, name: name ?? this.name, color: color ?? this.color, emoji: emoji ?? this.emoji);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color, 'emoji': emoji};

  factory Habit.fromJson(Map<String, dynamic> j) => Habit(
        id: j['id'] as String,
        name: j['name'] as String,
        color: (j['color'] as num?)?.toInt() ?? 0xFFFB8C00,
        emoji: j['emoji'] as String?,
      );
}

/// Événement / tâche planifié. `done` = case cochée (tâche accomplie).
class PlannerEvent {
  const PlannerEvent({
    required this.id,
    required this.title,
    required this.date, // jour de l'occurrence de référence
    this.startMinutes,
    this.endMinutes,
    this.categoryId,
    this.recurrence = const Recurrence(),
    this.reminderMinutes, // minutes avant le début ; null = pas de rappel
    this.done = false,
    this.note = '',
    this.customColor, // couleur propre à l'événement (null = couleur de la catégorie)
    this.emoji, // emoji facultatif affiché devant le titre (tâches façon planner)
    this.carried = false, // true = tâche non cochée reportée d'un jour à l'autre
    this.owner = 'moi', // planning propriétaire : 'moi' | 'invite' (deux plannings locaux)
    this.priority = 0, // 0 = aucune, 1 = basse, 2 = haute (étoile de priorité)
    this.shopId, // magasin associé (listes de courses, pastille de couleur façon la liste de courses maison)
    this.subtasks = const [], // checklist du bloc (checklist de sous-tâches)
    this.attachments = const [], // pièces jointes (chemins photo/fichier : 📷 caméra, 🖼️ galerie, 📄 fichier)
    this.videoLink, // lien visio (Meet/Zoom/Teams) : bouton « Rejoindre » sur le bloc
    this.bufferAfter = false, // true = bloquer 10 min de tampon après l'appel visio
    this.externalSource, // id du calendrier externe (sync ICS live)
    this.modifiedAt, // dernière modification locale (résolution de conflits 2-way « latest-wins »)
    this.place, // lieu du bloc (rappel géolocalisé « heure de départ »)
    this.placeKm, // distance estimée depuis chez soi (km), géocodée ou saisie
    this.travelMode, // mode de locomotion : walk/rollers/bike/edpm/car/other
  });

  final String id;
  final String title;
  final DateTime date;
  final int? startMinutes; // minutes depuis minuit
  final int? endMinutes;
  final String? categoryId;
  final Recurrence recurrence;
  final int? reminderMinutes;
  final bool done;
  final String note;
  final int? customColor;
  final String? emoji;
  final bool carried;
  final String owner;
  final int priority;
  final String? shopId; // magasin (courses)
  final List<SubTask> subtasks; // sous-tâches cochables du bloc
  final List<String> attachments; // pièces jointes (chemins locaux : 📷 photo, 🖼️ image, 📄 fichier)
  final String? videoLink; // lien visio (Meet/Zoom/Teams)
  final bool bufferAfter; // tampon de 10 min après un appel visio
  final String? externalSource; // calendrier externe d'origine (sync ICS live)
  final DateTime? modifiedAt; // dernier enregistrement local (sync 2-way)
  final String? place; // lieu (départ calculé) — repli : note « 📍 … »
  final double? placeKm; // distance depuis chez soi (km)
  final String? travelMode; // locomotion pour le trajet

  /// Lieu effectif : [place], sinon extrait de la note « 📍 … ».
  String? get placeEffective {
    if (place != null && place!.isNotEmpty) return place;
    const pin = '📍';
    final t = note.trimLeft();
    if (!t.startsWith(pin)) return null;
    final line = t.substring(pin.length).split('\n').first.trim();
    return line.isEmpty ? null : line;
  }

  bool get isTask => startMinutes == null;

  /// Nombre de sous-tâches cochées / total (checklist du bloc).
  (int, int) get subtaskProgress {
    var done = 0;
    for (final s in subtasks) {
      if (s.done) done++;
    }
    return (done, subtasks.length);
  }

  PlannerEvent copyWith({
    String? id,
    String? title,
    DateTime? date,
    int? startMinutes,
    int? endMinutes,
    String? categoryId,
    Recurrence? recurrence,
    int? reminderMinutes,
    bool? done,
    String? note,
    int? customColor,
    String? emoji,
    bool? carried,
    String? owner,
    int? priority,
    String? shopId,
    List<SubTask>? subtasks,
    List<String>? attachments,
    String? videoLink,
    bool? bufferAfter,
    String? externalSource,
    DateTime? modifiedAt,
    String? place,
    double? placeKm,
    String? travelMode,
  }) =>
      PlannerEvent(
        id: id ?? this.id,
        title: title ?? this.title,
        date: date ?? this.date,
        startMinutes: startMinutes ?? this.startMinutes,
        endMinutes: endMinutes ?? this.endMinutes,
        categoryId: categoryId ?? this.categoryId,
        recurrence: recurrence ?? this.recurrence,
        reminderMinutes: reminderMinutes ?? this.reminderMinutes,
        done: done ?? this.done,
        note: note ?? this.note,
        customColor: customColor ?? this.customColor,
        emoji: emoji ?? this.emoji,
        carried: carried ?? this.carried,
        owner: owner ?? this.owner,
        priority: priority ?? this.priority,
        shopId: shopId ?? this.shopId,
        subtasks: subtasks ?? this.subtasks,
        attachments: attachments ?? this.attachments,
        videoLink: videoLink ?? this.videoLink,
        bufferAfter: bufferAfter ?? this.bufferAfter,
        externalSource: externalSource ?? this.externalSource,
        modifiedAt: modifiedAt ?? this.modifiedAt,
        place: place ?? this.place,
        placeKm: placeKm ?? this.placeKm,
        travelMode: travelMode ?? this.travelMode,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': DateTime(date.year, date.month, date.day).toIso8601String(),
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
        'categoryId': categoryId,
        'recurrence': recurrence.toJson(),
        'reminderMinutes': reminderMinutes,
        'done': done,
        'note': note,
        'customColor': customColor,
        'emoji': emoji,
        'carried': carried,
        'owner': owner,
        'priority': priority,
        'shopId': shopId,
        'subtasks': subtasks.map((s) => s.toJson()).toList(),
        'attachments': attachments,
        'videoLink': videoLink,
        'bufferAfter': bufferAfter,
        'externalSource': externalSource,
        'modifiedAt': modifiedAt?.toIso8601String(),
        'place': place,
        'placeKm': placeKm,
        'travelMode': travelMode,
      };

  factory PlannerEvent.fromJson(Map<String, dynamic> j) {
    return PlannerEvent(
        id: j['id'] as String,
        title: j['title'] as String,
        date: DateTime.parse(j['date'] as String),
        startMinutes: j['startMinutes'] as int?,
        endMinutes: j['endMinutes'] as int?,
        categoryId: j['categoryId'] as String?,
        recurrence: Recurrence.fromJson(j['recurrence'] as Map<String, dynamic>),
        reminderMinutes: j['reminderMinutes'] as int?,
        done: j['done'] as bool? ?? false,
        note: j['note'] as String? ?? '',
        customColor: (j['customColor'] as num?)?.toInt(),
        emoji: j['emoji'] as String?,
        carried: j['carried'] as bool? ?? false,
        owner: (j['owner'] as String?) ?? 'moi',
        priority: (j['priority'] as num?)?.toInt() ?? 0,
        shopId: j['shopId'] as String?,
        // tolérant : les événements enregistrés avant l'ajout des sous-tâches
        // n'ont pas la clé 'subtasks' → liste vide, aucune migration nécessaire.
        subtasks: ((j['subtasks'] as List?) ?? const [])
            .map((s) => SubTask.fromJson(s as Map<String, dynamic>))
            .toList(),
        // tolérant : événements enregistrés avant les pièces jointes
        attachments: ((j['attachments'] as List?) ?? const []).map((e) => e as String).toList(),
        // tolérant : lien visio / tampon ajoutés après coup → null/false
        videoLink: j['videoLink'] as String?,
        bufferAfter: j['bufferAfter'] as bool? ?? false,
        externalSource: j['externalSource'] as String?,
        modifiedAt: j['modifiedAt'] == null ? null : DateTime.tryParse(j['modifiedAt'] as String),
        place: j['place'] as String?,
        placeKm: (j['placeKm'] as num?)?.toDouble(),
        travelMode: j['travelMode'] as String?,
      );
  }
}

/// Sous-tâche d'un bloc (checklist intégrée).
class SubTask {
  const SubTask({required this.id, required this.text, this.done = false});

  final String id;
  final String text;
  final bool done;

  SubTask copyWith({String? text, bool? done}) => SubTask(id: id, text: text ?? this.text, done: done ?? this.done);

  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'done': done};

  factory SubTask.fromJson(Map<String, dynamic> j) => SubTask(
        id: j['id'] as String,
        text: j['text'] as String,
        done: j['done'] as bool? ?? false,
      );
}

/// Libellé affiché pour le planning « moi » : l'ancien « Toi » ne s'affiche
/// JAMAIS (migration en « Moi », ici aussi par sécurité à l'affichage).
String profileMoiLabel(PlannerSettings s) => s.profileNameMoi.trim() == 'Toi' ? 'Moi' : (s.profileNameMoi.trim().isEmpty ? 'Moi' : s.profileNameMoi.trim());

/// Formate un délai de rappel (en minutes) en texte humain :
/// null/0 → « Aucun », 90 → « 1 h 30 », 3075 → « 2 j 3 h 15 min ».
String formatReminder(int? minutes) {
  if (minutes == null || minutes <= 0) return T('Aucun');
  final j = minutes ~/ 1440;
  final h = (minutes % 1440) ~/ 60;
  final m = minutes % 60;
  final parts = <String>[];
  if (j > 0) parts.add('$j ${T('j')}'); // unité traduite : « j » FR → « d » EN
  if (h > 0) parts.add('$h ${T('h')}');
  if (m > 0) parts.add('$m ${T('min')}');
  return parts.join(' ');
}

/// Note libre « à ne pas oublier », sans date.
class NoteItem {
  const NoteItem({required this.id, required this.text, this.done = false, this.createdAt});

  final String id;
  final String text;
  final bool done;
  final DateTime? createdAt;

  NoteItem copyWith({String? text, bool? done}) =>
      NoteItem(id: id, text: text ?? this.text, done: done ?? this.done, createdAt: createdAt);

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'done': done,
        'createdAt': createdAt?.toIso8601String(),
      };

  factory NoteItem.fromJson(Map<String, dynamic> j) {
    return NoteItem(
        id: j['id'] as String,
        text: j['text'] as String,
        done: j['done'] as bool? ?? false,
        createdAt: j['createdAt'] == null ? null : DateTime.tryParse(j['createdAt'] as String),
      );
  }
}

/// Magasin / enseigne pour les listes de courses (façon la liste de courses maison) :
/// nom + pastille de couleur (prédéfinie ou perso).
/// Produit personnalisé de l'utilisateur (nom + émoji + pastille couleur + rubrique),
/// mémorisé globalement (produits perso) ou rattaché à un magasin.
class CustomProduct {
  const CustomProduct({required this.id, required this.name, this.emoji, this.color, this.category});

  final String id;
  final String name;
  final String? emoji;
  final int? color; // ARGB de la pastille (null = couleur du magasin à l'affichage)
  final String? category; // nom de la rubrique du catalogue (ex. 'Fruits'), null = non classé

  CustomProduct copyWith({String? name, String? emoji, int? color, String? category}) => CustomProduct(
        id: id,
        name: name ?? this.name,
        emoji: emoji ?? this.emoji,
        color: color ?? this.color,
        category: category ?? this.category,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'emoji': emoji, 'color': color, 'category': category};

  factory CustomProduct.fromJson(Map<String, dynamic> j) => CustomProduct(
        id: j['id'] as String,
        name: j['name'] as String,
        emoji: j['emoji'] as String?,
        color: (j['color'] as num?)?.toInt(),
        category: j['category'] as String?,
      );
}

/// Liste de courses nommée et mémorisée (snapshot de la boîte de réception), façon la liste de courses maison.
class ListTemplate {
  const ListTemplate({required this.id, required this.name, required this.items, this.createdAt});

  final String id;
  final String name;
  final List<InboxItem> items;
  final DateTime? createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt?.toIso8601String(),
        'items': items.map((i) => i.toJson()).toList(),
      };

  factory ListTemplate.fromJson(Map<String, dynamic> j) => ListTemplate(
        id: j['id'] as String,
        name: j['name'] as String,
        createdAt: j['createdAt'] == null ? null : DateTime.tryParse(j['createdAt'] as String),
        items: ((j['items'] as List?) ?? const []).map((e) => InboxItem.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

class ShopStore {
  const ShopStore({required this.id, required this.name, this.color = 0xFF607D8B, this.customProducts = const []});

  final String id;
  final String name;
  final int color;
  final List<CustomProduct> customProducts; // produits ajoutés perso pour ce magasin

  ShopStore copyWith({String? name, int? color, List<CustomProduct>? customProducts}) => ShopStore(
        id: id,
        name: name ?? this.name,
        color: color ?? this.color,
        customProducts: customProducts ?? this.customProducts,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color': color,
        'customProducts': customProducts.map((p) => p.toJson()).toList(),
      };

  factory ShopStore.fromJson(Map<String, dynamic> j) => ShopStore(
        id: j['id'] as String,
        name: j['name'] as String,
        color: (j['color'] as num?)?.toInt() ?? 0xFF607D8B,
        // tolérant : les magasins enregistrés avant les produits perso n'ont pas la clé
        customProducts: ((j['customProducts'] as List?) ?? const []).map((p) => CustomProduct.fromJson(p as Map<String, dynamic>)).toList(),
      );
}

/// Élément de la boîte de réception (« inbox » façon les planners modernes) :
/// on y ajoute ses idées/courses, puis on glisse les éléments importants sur l'agenda.
/// Peut être rattaché à un magasin ([shopId]) et/ou récurrent (hebdo).
class InboxItem {
  const InboxItem({required this.id, required this.text, this.createdAt, this.shopId, this.recurring = false, this.emoji, this.color});

  final String id;
  final String text;
  final DateTime? createdAt;
  final String? shopId; // magasin associé (null = aucun)
  final bool recurring; // true = réapparaît chaque semaine quand on le traite
  final String? emoji; // émoji du produit perso (affiché et repris sur l'événement)
  final int? color; // pastille couleur du produit perso (reprise sur l'événement)

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'createdAt': createdAt?.toIso8601String(),
        'shopId': shopId,
        'recurring': recurring,
        'emoji': emoji,
        'color': color,
      };

  factory InboxItem.fromJson(Map<String, dynamic> j) {
    return InboxItem(
      id: j['id'] as String,
      text: j['text'] as String,
      createdAt: j['createdAt'] == null ? null : DateTime.tryParse(j['createdAt'] as String),
      shopId: j['shopId'] as String?,
      recurring: j['recurring'] as bool? ?? false,
      // tolérant : éléments enregistrés avant les produits personnalisés
      emoji: j['emoji'] as String?,
      color: (j['color'] as num?)?.toInt(),
    );
  }
}

/// Données d'un glisser-déposer sur l'agenda : l'événement déplacé,
/// plus éventuellement l'id de l'élément d'inbox à retirer au dépôt.
class DragPayload {
  const DragPayload(this.event, {this.inboxId});

  final PlannerEvent event;
  final String? inboxId;
}

/// Réglages de l'app — tout est gratuit, rien n'est verrouillé.
/// Migration pack info : anciennes valeurs (1=Dev,2=DevOps,3=AdminSys,4=Tous,5=Musiciens)
/// -> nouvelles (1=Informatique, 2=Musique & artistes, 3=Tous).
int clampInfoPackMigrated(int v) => switch (v) { 1 || 2 || 3 => 1, 4 => 3, 5 => 2, _ => v.clamp(0, 3) };

/// Calendrier externe synchronisé en live via son URL .ics (Google / Outlook / Apple…).
class ExternalCalendar {
  const ExternalCalendar({required this.id, required this.name, required this.url, this.color = 0xFF64B5F6, this.enabled = true, this.provider = 'ics'});
  final String id;
  final String name;
  final String url; // URL .ics (adresse privée du calendrier)
  final int color;
  final bool enabled;
  final String provider; // 'ics' (lecture live) | 'caldav' (sync 2-way Nextcloud/ownCloud…)
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'url': url, 'color': color, 'enabled': enabled, 'provider': provider};
  factory ExternalCalendar.fromJson(Map<String, dynamic> j) => ExternalCalendar(
        id: j['id'] as String,
        name: j['name'] as String,
        url: j['url'] as String,
        color: (j['color'] as num?)?.toInt() ?? 0xFF64B5F6,
        enabled: j['enabled'] as bool? ?? true,
        provider: (j['provider'] as String?) == 'caldav' ? 'caldav' : 'ics',
      );
  ExternalCalendar copyWith({String? name, String? url, int? color, bool? enabled, String? provider}) => ExternalCalendar(
        id: id, name: name ?? this.name, url: url ?? this.url, color: color ?? this.color, enabled: enabled ?? this.enabled, provider: provider ?? this.provider);
}

class PlannerSettings {
  const PlannerSettings({
    this.startOfWeek = 1, // 1 = lundi, 7 = dimanche
    this.pageColor = 0xFFFFFDF7, // papier crème
    this.accentColor = 0xFFA855F7, // violet thème néon sombre : contours, boutons, cases cochées
    this.fontScale = 1.0,
    this.showWeekNumber = true,
    this.use24h = true, // legacy (migration) — voir hourFormat
    this.hourFormat = 'auto', // 'auto' = 24 h en FR, 12 h (AM/PM) sinon
    this.defaultReminderMinutes = 15,
    this.daySpan = 7, // vue semaine : 7, 4, 2 ou 1 jour(s) affiché(s)
    this.weekdayColors = const [], // 7 couleurs, index = weekday-1 (vide = défauts)
    this.fontFamily = '', // '' = police système
    this.appLockPin, // PIN 4 chiffres si verrouillage activé (null = pas de verrou)
    this.useBiometric = false, // empreinte / Windows Hello en plus du PIN
    this.snapMinutes = 30, // granularité horaire / aimantation des blocs : 15, 30 ou 60 min
    this.autoBufferMinutes = 0, // tampon AUTO après chaque réunion (0 = off, 5/10/15/30)
    this.travelBufferMinutes = 0, // temps de trajet AUTO si le bloc a un lieu (0 = off)
    this.autoReplan = true, // replanification auto des blocs suivants quand un bloc déborde
    this.prepBufferMinutes = 0, // tampon AVANT chaque réunion (prépa, 0 = off, 5/10/15)
    this.dispoWeekdays = 0x7F, // jours proposés en dispo (bitmask : bit0 = lundi … bit6 = dimanche)
    this.dispoSlotMinutes = 60, // durée des créneaux proposés en dispo
    this.dispoDaysAhead = 14, // horizon des dispos partagées (jours)
    this.devExcludeLabels = '', // étiquettes dev exclues de l'import (séparées par des virgules)
    this.autoSchedule = true, // auto-scheduling continu des tâches non planifiées
    this.autoScheduleHorizon = 7, // horizon d'auto-planification (jours)
    this.autoScheduleMaxPerDay = 4, // placements auto max par jour
    this.protectFocusBlocks = true, // ne jamais placer une tâche sur un bloc focus 🎯
    this.homeAddress = '', // adresse de départ pour les trajets (rappels géolocalisés)
    this.homeLat,
    this.homeLng,
    this.defaultTravelMode = 'car', // locomotion par défaut : walk/rollers/bike/edpm/car/other
    this.weekBlockMode = true, // vue semaine par défaut = grille time-blocking (par défaut)
    this.gridStartHour = 8, // grille time-blocking : de 8 h…
    this.gridEndHour = 24, // …à 0 h (24)
    this.externalCalendars = const [], // calendriers externes synchronisés en live (ICS)
    this.extSyncAuto = true, // sync auto périodique des calendriers externes
    this.endOfWeek = 7, // dernier jour de la semaine (7 = dimanche ; auto = veille du 1er jour)
    this.darkMode = true, // thème sombre noir/violet par défaut par défaut
    this.region = 'France métropolitaine',
    this.adaptiveText = true, // texte vertical si le bloc est trop étroit
    this.carryOverTasks = false, // reporter les tâches non cochées au lendemain (« reporté »)
    this.soundEnabled = true,
    this.soundName = 'marimba',
    this.uiSoundsEnabled = true, // sons d'interface (clics, swipes…) — assets/sfx, voir NOTICE.txt
    this.uiSoundTheme = 'doux', // thème par défaut : « doux » = classique synthétisé, haute qualité, 100 % libre
    this.recentEmojis = const [], // emojis récemment utilisés (palette de l'éditeur)
    this.uiSoundVolume = 0.35, // volume des sons d'interface (0..1)
    this.dayZoom = 1.0, // zoom du texte en vue Jour (0.8..2.5, réglable A-/A+)
    this.profileNameMoi = 'Moi', // nom du 1er planning local
    this.profileNameInvite = 'Invité', // nom du 2e planning local (ex. 'Sarah')
    this.inviteAddress = '', // fiche contact de l'invité : adresse
    this.invitePhone = '', // téléphone
    this.inviteBirthdate, // date de naissance 'aaaa-mm-jj' (null = non renseignée) → anniversaire 🎂 auto
    this.inviteNotes = '', // notes libres sur l'invité
    this.moiAddress = '', // fiche « Moi » : adresse
    this.moiPhone = '', // téléphone
    this.moiBirthdate, // 'aaaa-mm-jj' → « Mon anniversaire » 🎂 chaque année
    this.moiEmergency = '', // personne à appeler en cas de problème
    this.moiNotes = '', // notes libres sur soi
    this.notificationsEnabled = true,
    this.vibrate = true,
    this.weeklyPrepReminder = false, // rappel « préparer la semaine » le dernier jour à 19 h
    this.weeklyPrepDay = 7,
    this.weeklyPrepHour = 19,
    this.morningReminder = false, // notification auto chaque matin avec les tâches du jour
    this.morningHour = 8,
    this.ongoingNotification = true, // notification persistante « en cours » toute la journée
    this.notifStyle = 'ligne', // 'ligne' | 'neon' | 'cadran'
    this.markers = const <TimeMarker>[], // marqueurs temporels colorés sur la grille
    this.locale = 'fr', // langue de l'app (drapeau) — d'autres langues s'ajoutent dans lib/i18n.dart
    this.calendarMode = false, // true = style calendrier classique sur TOUTES les vues (semaine/jour/mois/année)
    this.profile = 'moi', // planning affiché : 'moi' | 'invite' (deux plannings locaux)
    this.appTheme = 'purple_neon', // thème nommé (voir Palette.appThemes) ; 'perso' = couleurs manuelles
    this.swipeGestures = true, // swipes gauche/droite = semaine/jour précédent/suivant
    this.editorMode = 1, // 0 = minimal, 1 = standard (défaut), 2 = complet (+ magasin)
    this.clockOffsetMinutes = 0, // décalage manuel de l'horloge de l'app
    this.timeZoneName = '', // '' = fuseau local du téléphone
    this.autoTimezone = true, // détection auto du fuseau par le téléphone (sinon choix manuel)
    this.widgetEnabled = true, // widget d'écran d'accueil Android (agenda du jour)
    this.infoPack = 0, // pack jargon : 0 = off, 1 = Informatique, 2 = Musique & artistes, 3 = Tous
    this.culinaryPrefs = const <String>[], // préférences culinaires (tags affichés dans l'inbox « courses »)
    this.aiEnabled = false, // assistant IA optionnel — désactivé par défaut, 100 % local sinon
    this.aiProvider = 'gemini', // fournisseur IA : 'gemini' (Google, tier gratuit) ou 'mistral' (Paris, UE)
    this.aiModel = '', // modèle ; vide = défaut du fournisseur (gemini-3.1-flash-lite / mistral-small-latest)
    this.aiCallsToday = 0, // appels IA faits aujourd'hui (quota gratuit)
    this.aiCallsDate = '', // date du compteur (yyyy-mm-dd)
    this.aiRetryAfterUntil = '', // ISO : indisponible jusqu'à cette heure (429 / quota)
    this.aiApiKey = '', // clé API Mistral, saisie localement, jamais envoyée ailleurs qu'à api.mistral.ai
    this.funHoroscope = false, // mode fun : horoscope du jour (signe, décan, thème astral) — OFF par défaut
    this.funFortuneCookie = false, // mode fun : gâteau de chance 🥠 — OFF par défaut
    this.funFortuneDay = '', // quota gâteaux de chance : jour (aaaa-mm-jj) du dernier tirage
    this.funFortuneCount = 0, // quota gâteaux de chance : nb de gâteaux ouverts ce jour (max 2)
    this.alarmSoundMode = 'system', // sonnerie d'alarme des rappels : 'system' (alarme du téléphone) | 'app' (son de l'app) | 'file' (fichier perso)
    this.alarmSoundName = '', // nom du son de l'app (voir availableSounds dans lib/sounds.dart) quand mode = 'app'
    this.alarmFilePath = '', // chemin du fichier audio perso quand mode = 'file'
  });

  final int startOfWeek;
  final bool darkMode;
  final int pageColor;
  final int accentColor;
  final double fontScale;
  final bool showWeekNumber;
  final bool use24h; // legacy, conservé pour la migration
  final String hourFormat; // 'auto' | '24h' | '12h'

  /// Format d'heure effectif : '24h'/'12h' explicites, sinon auto = 24 h en français, AM/PM en anglais.
  bool get use24hEffective => hourFormat == '24h' ? true : hourFormat == '12h' ? false : gLocale == 'fr';
  final int defaultReminderMinutes;
  final int daySpan;
  final List<int> weekdayColors; // index = weekday-1 (lundi = 0)
  final String fontFamily;
  final String? appLockPin;
  final bool useBiometric;
  final int snapMinutes;
  final int autoBufferMinutes; // tampon auto après réunion (minutes)
  final int travelBufferMinutes; // tampon trajet si lieu (minutes)
  final bool autoReplan; // décale les blocs suivants quand un bloc déborde
  final int prepBufferMinutes; // tampon avant réunion (prépa, minutes)
  final int dispoWeekdays; // bitmask des jours proposés en dispo
  final int dispoSlotMinutes; // durée des créneaux de dispo
  final int dispoDaysAhead; // horizon des dispos (jours)
  final String devExcludeLabels; // étiquettes exclues de l'import dev
  final bool autoSchedule;
  final int autoScheduleHorizon;
  final int autoScheduleMaxPerDay;
  final bool protectFocusBlocks;
  final String homeAddress;
  final double? homeLat;
  final double? homeLng;
  final String defaultTravelMode;
  final bool weekBlockMode;
  final int gridStartHour; // heure de début de la grille time-blocking (8 = 8 h → 0 h)
  final int gridEndHour; // heure de fin de la grille (24 = minuit)
  final List<ExternalCalendar> externalCalendars;
  final bool extSyncAuto;
  final int endOfWeek; // dernier jour de la semaine (auto = veille du premier jour)
  final String region; // région française (métropole + outre-mer)
  final bool adaptiveText; // texte vertical si le bloc est trop étroit
  final bool carryOverTasks; // reporter les tâches non cochées au lendemain
  final bool soundEnabled;
  final String soundName;
  final bool uiSoundsEnabled; // sons d'interface tactiles (clic, swipe, drop…) — assets/sfx/*.mp3
  final String uiSoundTheme; // dossier du thème sonore d'interface sous assets/sfx/
  final List<String> recentEmojis; // emojis récents, affichés en premier dans la palette
  final double uiSoundVolume; // 0..1, slider dans les réglages
  final double dayZoom; // zoom texte vue Jour
  final String profileNameMoi; // nom du planning « moi »
  final String profileNameInvite; // nom du planning invité
  final String inviteAddress; // fiche contact invité : adresse
  final String invitePhone; // téléphone
  final String? inviteBirthdate; // 'aaaa-mm-jj' → anniversaire 🎂 auto
  final String inviteNotes; // notes libres
  final String moiAddress; // fiche « Moi » : adresse
  final String moiPhone; // téléphone
  final String? moiBirthdate; // 'aaaa-mm-jj' → « Mon anniversaire » 🎂 chaque année
  final String moiEmergency; // contact d'urgence
  final String moiNotes; // notes libres sur soi
  final bool notificationsEnabled;
  final bool vibrate;
  final bool weeklyPrepReminder;
  final int weeklyPrepDay;
  final int weeklyPrepHour;
  final bool morningReminder;
  final int morningHour;
  final bool ongoingNotification; // notification persistante « tâche en cours »
  final String notifStyle; // 'ligne' | 'neon' | 'cadran'
  final List<TimeMarker> markers;
  final String locale;
  final bool calendarMode; // style calendrier classique sur toutes les vues
  final String profile;
  final String appTheme;
  final bool swipeGestures;
  /// Mode de la fenêtre d'édition : 0 = minimal, 1 = standard (défaut), 2 = complet (+ magasin).
  final int editorMode;
  /// Décalage manuel de l'horloge de l'app en minutes (si l'heure du téléphone est fausse).
  final int clockOffsetMinutes;
  /// Fuseau horaire IANA choisi ('' = fuseau local du téléphone).
  final String timeZoneName;
  /// true = détection auto du fuseau via le téléphone ; false = fuseau choisi manuellement.
  final bool autoTimezone;
  final bool aiEnabled;
  final String aiProvider; // 'gemini' | 'mistral'
  final String aiModel; // vide = défaut du fournisseur
  final int aiCallsToday;
  final String aiCallsDate;
  final bool funHoroscope; // horoscope du jour activé dans les options ✨
  final bool funFortuneCookie; // gâteau de chance 🥠 activé dans les options ✨
  final String funFortuneDay; // jour du quota de gâteaux (aaaa-mm-jj), '' = jamais tiré
  final int funFortuneCount; // gâteaux ouverts ce jour-là (plafond 2/jour)
  final String aiRetryAfterUntil; // ISO 8601 : l'IA est indisponible jusqu'à cette heure (429)
  final String aiApiKey; // clé Mistral (option IA) — vide = tout reste en local
  final String alarmSoundMode; // 'system' | 'app' | 'file'
  final String alarmSoundName; // son de l'app (availableSounds) si mode 'app'
  final String alarmFilePath; // fichier audio perso si mode 'file'
  final bool widgetEnabled;
  /// Pack jargon/emojis activé : 0 = off, 1 = Dev, 2 = DevOps, 3 = AdminSys, 4 = tous, 5 = Musiciens & Artistes.
  final int infoPack;
  final List<String> culinaryPrefs; // ex. ["végan", "sans lactose"] — rappel affiché dans l'inbox

  /// Couleur du jour [weekday] (1=lundi…7=dimanche), défauts vifs par défaut.
  int weekdayColor(int weekday) {
    // index toujours sûr, même avec un jour hors plage (0, 8, négatif…)
    final i = ((weekday - 1) % 7 + 7) % 7;
    if (weekdayColors.length == 7) return weekdayColors[i];
    const def = <int>[
      0xFF7C3AED, // lundi - violet profond
      0xFF1E40AF, // mardi - bleu nuit profond
      0xFF0D9488, // mercredi - teal
      0xFF16A34A, // jeudi - vert vif
      0xFFCA8A04, // vendredi - ambre doré
      0xFFEA580C, // samedi - orange vif
      0xFF9F1239, // dimanche - cramoisi profond (alerte classe)
    ];
    return def[i];
  }

  PlannerSettings copyWith({
    int? startOfWeek,
    bool? darkMode,
    int? pageColor,
    int? accentColor,
    double? fontScale,
    bool? showWeekNumber,
    bool? use24h,
    String? hourFormat,
    int? defaultReminderMinutes,
    int? daySpan,
    List<int>? weekdayColors,
    String? fontFamily,
    String? appLockPin,
    bool? useBiometric,
    int? snapMinutes,
    int? autoBufferMinutes,
    int? travelBufferMinutes,
    bool? autoReplan,
    int? prepBufferMinutes,
    int? dispoWeekdays,
    int? dispoSlotMinutes,
    int? dispoDaysAhead,
    String? devExcludeLabels,
    bool? autoSchedule,
    int? autoScheduleHorizon,
    int? autoScheduleMaxPerDay,
    bool? protectFocusBlocks,
    String? homeAddress,
    double? homeLat,
    double? homeLng,
    String? defaultTravelMode,
    bool? weekBlockMode,
    int? gridStartHour,
    int? gridEndHour,
    List<ExternalCalendar>? externalCalendars,
    bool? extSyncAuto,
    int? endOfWeek,
    String? region,
    bool? adaptiveText,
    bool? carryOverTasks,
    bool? soundEnabled,
    String? soundName,
    bool? uiSoundsEnabled,
    String? uiSoundTheme,
    List<String>? recentEmojis,
    double? uiSoundVolume,
    double? dayZoom,
    String? profileNameMoi,
    String? profileNameInvite,
    String? inviteAddress,
    String? invitePhone,
    String? inviteBirthdate,
    String? inviteNotes,
    String? moiAddress,
    String? moiPhone,
    String? moiBirthdate,
    String? moiEmergency,
    String? moiNotes,
    bool? notificationsEnabled,
    bool? vibrate,
    bool? weeklyPrepReminder,
    int? weeklyPrepDay,
    int? weeklyPrepHour,
    bool? morningReminder,
    int? morningHour,
    bool? ongoingNotification,
    String? notifStyle,
    List<TimeMarker>? markers,
    String? locale,
    bool? calendarMode,
    String? profile,
    bool? aiEnabled,
    String? aiProvider,
    String? aiModel,
    int? aiCallsToday,
    String? aiCallsDate,
    bool? funHoroscope,
    bool? funFortuneCookie,
    String? funFortuneDay,
    int? funFortuneCount,
    String? aiRetryAfterUntil,
    String? alarmSoundMode,
    String? alarmSoundName,
    String? alarmFilePath,
    String? aiApiKey,
    String? appTheme,
    bool? swipeGestures,
    bool? widgetEnabled,
    int? infoPack,
    List<String>? culinaryPrefs,
    int? editorMode,
    int? clockOffsetMinutes,
    String? timeZoneName,
    bool? autoTimezone,
  }) =>
      PlannerSettings(
        startOfWeek: startOfWeek ?? this.startOfWeek,
        darkMode: darkMode ?? this.darkMode,
        pageColor: pageColor ?? this.pageColor,
        accentColor: accentColor ?? this.accentColor,
        fontScale: fontScale ?? this.fontScale,
        showWeekNumber: showWeekNumber ?? this.showWeekNumber,
        use24h: use24h ?? this.use24h,
        hourFormat: hourFormat ?? this.hourFormat,
        defaultReminderMinutes: defaultReminderMinutes ?? this.defaultReminderMinutes,
        daySpan: daySpan ?? this.daySpan,
        weekdayColors: weekdayColors ?? this.weekdayColors,
        fontFamily: fontFamily ?? this.fontFamily,
        appLockPin: appLockPin ?? this.appLockPin,
        useBiometric: useBiometric ?? this.useBiometric,
        snapMinutes: snapMinutes ?? this.snapMinutes,
        autoBufferMinutes: autoBufferMinutes ?? this.autoBufferMinutes,
        travelBufferMinutes: travelBufferMinutes ?? this.travelBufferMinutes,
        autoReplan: autoReplan ?? this.autoReplan,
        prepBufferMinutes: prepBufferMinutes ?? this.prepBufferMinutes,
        dispoWeekdays: dispoWeekdays ?? this.dispoWeekdays,
        dispoSlotMinutes: dispoSlotMinutes ?? this.dispoSlotMinutes,
        dispoDaysAhead: dispoDaysAhead ?? this.dispoDaysAhead,
        devExcludeLabels: devExcludeLabels ?? this.devExcludeLabels,
        autoSchedule: autoSchedule ?? this.autoSchedule,
        autoScheduleHorizon: autoScheduleHorizon ?? this.autoScheduleHorizon,
        autoScheduleMaxPerDay: autoScheduleMaxPerDay ?? this.autoScheduleMaxPerDay,
        protectFocusBlocks: protectFocusBlocks ?? this.protectFocusBlocks,
        homeAddress: homeAddress ?? this.homeAddress,
        homeLat: homeLat ?? this.homeLat,
        homeLng: homeLng ?? this.homeLng,
        defaultTravelMode: defaultTravelMode ?? this.defaultTravelMode,
        weekBlockMode: weekBlockMode ?? this.weekBlockMode,
        gridStartHour: gridStartHour ?? this.gridStartHour,
        gridEndHour: gridEndHour ?? this.gridEndHour,
        externalCalendars: externalCalendars ?? this.externalCalendars,
        extSyncAuto: extSyncAuto ?? this.extSyncAuto,
        endOfWeek: endOfWeek ?? this.endOfWeek,
        region: region ?? this.region,
        adaptiveText: adaptiveText ?? this.adaptiveText,
        carryOverTasks: carryOverTasks ?? this.carryOverTasks,
        soundEnabled: soundEnabled ?? this.soundEnabled,
        soundName: soundName ?? this.soundName,
        uiSoundsEnabled: uiSoundsEnabled ?? this.uiSoundsEnabled,
        uiSoundTheme: uiSoundTheme ?? this.uiSoundTheme,
        recentEmojis: recentEmojis ?? this.recentEmojis,
        uiSoundVolume: (uiSoundVolume ?? this.uiSoundVolume).clamp(0.0, 1.0),
        dayZoom: (dayZoom ?? this.dayZoom).clamp(0.8, 2.5),
        profileNameMoi: () {
          final v = (profileNameMoi ?? this.profileNameMoi).trim();
          return (v.isEmpty || v == 'Toi') ? 'Moi' : v; // « Toi » n'est jamais conservé
        }(),
        profileNameInvite: () {
          final v = (profileNameInvite ?? this.profileNameInvite).trim();
          return v.isEmpty ? 'Invité' : v;
        }(),
        inviteAddress: (inviteAddress ?? this.inviteAddress).trim(),
        invitePhone: (invitePhone ?? this.invitePhone).trim(),
        inviteBirthdate: inviteBirthdate ?? this.inviteBirthdate,
        inviteNotes: (inviteNotes ?? this.inviteNotes).trim(),
        moiAddress: (moiAddress ?? this.moiAddress).trim(),
        moiPhone: (moiPhone ?? this.moiPhone).trim(),
        moiBirthdate: moiBirthdate ?? this.moiBirthdate,
        moiEmergency: (moiEmergency ?? this.moiEmergency).trim(),
        moiNotes: (moiNotes ?? this.moiNotes).trim(),
        notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
        vibrate: vibrate ?? this.vibrate,
        weeklyPrepReminder: weeklyPrepReminder ?? this.weeklyPrepReminder,
        weeklyPrepDay: weeklyPrepDay ?? this.weeklyPrepDay,
        weeklyPrepHour: weeklyPrepHour ?? this.weeklyPrepHour,
        morningReminder: morningReminder ?? this.morningReminder,
        morningHour: morningHour ?? this.morningHour,
        ongoingNotification: ongoingNotification ?? this.ongoingNotification,
        notifStyle: notifStyle ?? this.notifStyle,
        markers: markers ?? this.markers,
        aiEnabled: aiEnabled ?? this.aiEnabled,
        aiProvider: aiProvider ?? this.aiProvider,
        aiModel: aiModel ?? this.aiModel,
        aiCallsToday: aiCallsToday ?? this.aiCallsToday,
        aiCallsDate: aiCallsDate ?? this.aiCallsDate,
        funHoroscope: funHoroscope ?? this.funHoroscope,
        funFortuneCookie: funFortuneCookie ?? this.funFortuneCookie,
        funFortuneDay: funFortuneDay ?? this.funFortuneDay,
        funFortuneCount: funFortuneCount ?? this.funFortuneCount,
        aiRetryAfterUntil: aiRetryAfterUntil ?? this.aiRetryAfterUntil,
        aiApiKey: aiApiKey ?? this.aiApiKey,
        alarmSoundMode: alarmSoundMode ?? this.alarmSoundMode,
        alarmSoundName: alarmSoundName ?? this.alarmSoundName,
        alarmFilePath: alarmFilePath ?? this.alarmFilePath,
        locale: locale ?? this.locale,
        calendarMode: calendarMode ?? this.calendarMode,
        profile: profile ?? this.profile,
        appTheme: appTheme ?? this.appTheme,
        swipeGestures: swipeGestures ?? this.swipeGestures,
        editorMode: editorMode?.clamp(0, 2) ?? this.editorMode,
        clockOffsetMinutes: clockOffsetMinutes?.clamp(-720, 720) ?? this.clockOffsetMinutes,
        timeZoneName: timeZoneName ?? this.timeZoneName,
        autoTimezone: autoTimezone ?? this.autoTimezone,
        widgetEnabled: widgetEnabled ?? this.widgetEnabled,
        infoPack: (infoPack ?? this.infoPack).clamp(0, 3),
        culinaryPrefs: culinaryPrefs ?? this.culinaryPrefs,
      );

  Map<String, dynamic> toJson() => {
        'startOfWeek': startOfWeek,
        'darkMode': darkMode,
        'pageColor': pageColor,
        'accentColor': accentColor,
        'fontScale': fontScale,
        'showWeekNumber': showWeekNumber,
        'use24h': use24h,
        'hourFormat': hourFormat,
        'defaultReminderMinutes': defaultReminderMinutes,
        'daySpan': daySpan,
        'weekdayColors': weekdayColors,
        'fontFamily': fontFamily,
        'appLockPin': appLockPin,
        'useBiometric': useBiometric,
        'snapMinutes': snapMinutes,
        'autoBufferMinutes': autoBufferMinutes,
        'travelBufferMinutes': travelBufferMinutes,
        'autoReplan': autoReplan,
        'prepBufferMinutes': prepBufferMinutes,
        'dispoWeekdays': dispoWeekdays,
        'dispoSlotMinutes': dispoSlotMinutes,
        'dispoDaysAhead': dispoDaysAhead,
        'devExcludeLabels': devExcludeLabels,
        'autoSchedule': autoSchedule,
        'autoScheduleHorizon': autoScheduleHorizon,
        'autoScheduleMaxPerDay': autoScheduleMaxPerDay,
        'protectFocusBlocks': protectFocusBlocks,
        'homeAddress': homeAddress,
        'homeLat': homeLat,
        'homeLng': homeLng,
        'defaultTravelMode': defaultTravelMode,
        'weekBlockMode': weekBlockMode,
        'gridStartHour': gridStartHour,
        'gridEndHour': gridEndHour,
        'externalCalendars': externalCalendars.map((e) => e.toJson()).toList(),
        'extSyncAuto': extSyncAuto,
        'endOfWeek': endOfWeek,
        'region': region,
        'adaptiveText': adaptiveText,
        'carryOverTasks': carryOverTasks,
        'soundEnabled': soundEnabled,
        'soundName': soundName,
        'uiSoundsEnabled': uiSoundsEnabled,
        'uiSoundTheme': uiSoundTheme,
        'recentEmojis': recentEmojis,
        'uiSoundVolume': uiSoundVolume,
        'dayZoom': dayZoom,
        'profileNameMoi': profileNameMoi,
        'profileNameInvite': profileNameInvite,
        'inviteAddress': inviteAddress,
        'invitePhone': invitePhone,
        'inviteBirthdate': inviteBirthdate,
        'inviteNotes': inviteNotes,
        'moiAddress': moiAddress,
        'moiPhone': moiPhone,
        'moiBirthdate': moiBirthdate,
        'moiEmergency': moiEmergency,
        'moiNotes': moiNotes,
        'notificationsEnabled': notificationsEnabled,
        'vibrate': vibrate,
        'weeklyPrepReminder': weeklyPrepReminder,
        'weeklyPrepDay': weeklyPrepDay,
        'weeklyPrepHour': weeklyPrepHour,
        'morningReminder': morningReminder,
        'morningHour': morningHour,
        'ongoingNotification': ongoingNotification,
        'aiEnabled': aiEnabled,
        'aiProvider': aiProvider,
        'aiModel': aiModel,
        'aiCallsToday': aiCallsToday,
        'aiCallsDate': aiCallsDate,
        'funHoroscope': funHoroscope,
        'funFortuneCookie': funFortuneCookie,
        'funFortuneDay': funFortuneDay,
        'funFortuneCount': funFortuneCount,
        'aiRetryAfterUntil': aiRetryAfterUntil,
        'aiApiKey': aiApiKey,
        'alarmSoundMode': alarmSoundMode,
        'alarmSoundName': alarmSoundName,
        'alarmFilePath': alarmFilePath,
        'notifStyle': notifStyle,
        'markers': markers.map((m) => m.toJson()).toList(),
        'locale': locale,
        'calendarMode': calendarMode,
        'profile': profile,
        'appTheme': appTheme,
        'swipeGestures': swipeGestures,
        'widgetEnabled': widgetEnabled,
        'infoPack': infoPack,
        'culinaryPrefs': culinaryPrefs,
        'editorMode': editorMode,
        'clockOffsetMinutes': clockOffsetMinutes,
        'timeZoneName': timeZoneName,
        'autoTimezone': autoTimezone,
        'settingsVersion': 22,
      };

  factory PlannerSettings.fromJson(Map<String, dynamic> j) {
    return PlannerSettings(
        startOfWeek: (j['startOfWeek'] as int?) ?? 1,
        darkMode: j['darkMode'] as bool? ?? false,
        pageColor: (j['pageColor'] as num?)?.toInt() ?? 0xFFFFFDF7,
        accentColor: (j['accentColor'] as num?)?.toInt() ?? 0xFF5B8DEF,
        fontScale: (j['fontScale'] as num?)?.toDouble() ?? 1.0,
        showWeekNumber: j['showWeekNumber'] as bool? ?? true,
        use24h: j['use24h'] as bool? ?? true,
        // migration : hourFormat absent -> '12h' si l'ancien réglage disait AM/PM, sinon 'auto'
        hourFormat: (j['hourFormat'] as String?) ?? ((j['use24h'] as bool? ?? true) ? 'auto' : '12h'),
        defaultReminderMinutes: (j['defaultReminderMinutes'] as int?) ?? 15,
        daySpan: (j['settingsVersion'] as int? ?? 1) >= 7 ? ((j['daySpan'] as int?) ?? 7) : 7, // migration v7 : 7 jours par défaut
        weekdayColors: ((j['weekdayColors'] as List?)?.map((e) => (e as num).toInt()).toList() ?? const []),
        fontFamily: (j['fontFamily'] as String?) ?? '',
        appLockPin: j['appLockPin'] as String?,
        useBiometric: j['useBiometric'] as bool? ?? false,
        snapMinutes: (j['snapMinutes'] as int?) ?? 30,
        autoBufferMinutes: (j['autoBufferMinutes'] as int?) ?? 0,
        travelBufferMinutes: (j['travelBufferMinutes'] as int?) ?? 0,
        autoReplan: j['autoReplan'] as bool? ?? true,
        prepBufferMinutes: (j['prepBufferMinutes'] as int?) ?? 0,
        dispoWeekdays: (j['dispoWeekdays'] as int?) ?? 0x7F,
        dispoSlotMinutes: (j['dispoSlotMinutes'] as int?) ?? 60,
        dispoDaysAhead: (j['dispoDaysAhead'] as int?) ?? 14,
        devExcludeLabels: j['devExcludeLabels'] as String? ?? '',
        autoSchedule: j['autoSchedule'] as bool? ?? true,
        autoScheduleHorizon: (j['autoScheduleHorizon'] as int?) ?? 7,
        autoScheduleMaxPerDay: (j['autoScheduleMaxPerDay'] as int?) ?? 4,
        protectFocusBlocks: j['protectFocusBlocks'] as bool? ?? true,
        homeAddress: j['homeAddress'] as String? ?? '',
        homeLat: (j['homeLat'] as num?)?.toDouble(),
        homeLng: (j['homeLng'] as num?)?.toDouble(),
        defaultTravelMode: j['defaultTravelMode'] as String? ?? 'car',
        weekBlockMode: (j['settingsVersion'] as int? ?? 1) >= 7
            ? (j['weekBlockMode'] as bool? ?? true)
            : true, // migrations v2/v4/v5/v7 : la grille time-blocking (par défaut) est la vue par défaut
        gridStartHour: (j['gridStartHour'] as int?) ?? 8, // grille 8 h → 0 h par défaut
        gridEndHour: (j['gridEndHour'] as int?) ?? 24,
        externalCalendars: ((j['externalCalendars'] as List?) ?? const []).map((e) => ExternalCalendar.fromJson(e as Map<String, dynamic>)).toList(),
        extSyncAuto: j['extSyncAuto'] as bool? ?? true,
        endOfWeek: (j['endOfWeek'] as int?) ?? 7,
        region: (j['region'] as String?) ?? 'France métropolitaine',
        adaptiveText: j['adaptiveText'] as bool? ?? true,
        carryOverTasks: j['carryOverTasks'] as bool? ?? false,
        soundEnabled: j['soundEnabled'] as bool? ?? true,
        soundName: (j['soundName'] as String?) ?? 'marimba',
        uiSoundsEnabled: j['uiSoundsEnabled'] as bool? ?? true, // migration v12 : sons d'interface activés par défaut
        // migrations v13/v16 : défaut « doux » (classique synthétisé HQ, 100 % libre) ;
        // avant v16, un « classique » non personnalisé rebascule sur « doux »
        uiSoundTheme: ((j['settingsVersion'] as int? ?? 1) < 16 && (j['uiSoundTheme'] as String?) == 'classique')
            ? 'doux'
            : (j['uiSoundTheme'] as String?) ?? 'doux',
        recentEmojis: ((j['recentEmojis'] as List?)?.map((e) => e as String).toList() ?? const []), // migration v14
        uiSoundVolume: ((j['uiSoundVolume'] as num?)?.toDouble().clamp(0.0, 1.0) ?? 0.35), // migration v15
        dayZoom: ((j['dayZoom'] as num?)?.toDouble().clamp(0.8, 2.5) ?? 1.0), // migration v17
        // migration : l'ancien libellé « Toi » (avant renommage en « Moi ») est remplacé
        profileNameMoi: ((j['profileNameMoi'] as String?) ?? 'Moi') == 'Toi' ? 'Moi' : (j['profileNameMoi'] as String?) ?? 'Moi',
        profileNameInvite: (j['profileNameInvite'] as String?) ?? 'Invité', // migration v18
        inviteAddress: (j['inviteAddress'] as String?) ?? '',
        invitePhone: (j['invitePhone'] as String?) ?? '',
        inviteBirthdate: j['inviteBirthdate'] as String?,
        inviteNotes: (j['inviteNotes'] as String?) ?? '',
        // tolérant : champs « Moi » absents des anciennes sauvegardes
        moiAddress: (j['moiAddress'] as String?) ?? '',
        moiPhone: (j['moiPhone'] as String?) ?? '',
        moiBirthdate: j['moiBirthdate'] as String?,
        moiEmergency: (j['moiEmergency'] as String?) ?? '',
        moiNotes: (j['moiNotes'] as String?) ?? '',
        notificationsEnabled: j['notificationsEnabled'] as bool? ?? true,
        vibrate: j['vibrate'] as bool? ?? true,
        weeklyPrepReminder: j['weeklyPrepReminder'] as bool? ?? false,
        weeklyPrepDay: (j['weeklyPrepDay'] as int?) ?? 7,
        weeklyPrepHour: (j['weeklyPrepHour'] as int?) ?? 19,
        morningReminder: j['morningReminder'] as bool? ?? false,
        morningHour: (j['morningHour'] as int?) ?? 8,
        ongoingNotification: j['ongoingNotification'] as bool? ?? true,
        notifStyle: (j['notifStyle'] as String?) ?? 'ligne',
        markers: ((j['markers'] as List?) ?? const []).map((e) => TimeMarker.fromJson(e as Map<String, dynamic>)).toList(),
        locale: (j['locale'] as String?) ?? 'fr',
        calendarMode: j['calendarMode'] as bool? ?? false,
        aiEnabled: j['aiEnabled'] as bool? ?? false,
        aiProvider: (j['aiProvider'] as String?) ?? 'gemini',
        aiModel: (j['aiModel'] as String?) ?? '',
        aiCallsToday: (j['aiCallsToday'] as num?)?.toInt() ?? 0,
        aiCallsDate: (j['aiCallsDate'] as String?) ?? '',
        funHoroscope: j['funHoroscope'] as bool? ?? false,
        funFortuneCookie: j['funFortuneCookie'] as bool? ?? false,
        funFortuneDay: j['funFortuneDay'] as String? ?? '',
        funFortuneCount: j['funFortuneCount'] as int? ?? 0,
        aiRetryAfterUntil: (j['aiRetryAfterUntil'] as String?) ?? '',
        aiApiKey: (j['aiApiKey'] as String?) ?? '',
        alarmSoundMode: (j['alarmSoundMode'] as String?) ?? 'system',
        alarmSoundName: (j['alarmSoundName'] as String?) ?? '',
        alarmFilePath: (j['alarmFilePath'] as String?) ?? '',
        profile: (j['profile'] as String?) ?? 'moi',
        // migration v10 : ancien identifiant de thème -> thème néon violet par défaut
        appTheme: (() {
          final v = j['appTheme'] as String?;
          if (v == 'purple_neon_legacy') return 'purple_neon';
          return v ?? ((j['darkMode'] as bool? ?? true) ? 'purple_neon' : 'jour');
        })(),
        swipeGestures: j['swipeGestures'] as bool? ?? true,
        // migration v21 : anciens packs (1=Dev,2=DevOps,3=AdminSys,4=Tous,5=Musiciens) -> 1=Informatique,2=Musique,3=Tous
        infoPack: ((j['settingsVersion'] as int? ?? 1) < 21)
            ? clampInfoPackMigrated(j['infoPack'] is num ? (j['infoPack'] as num).toInt() : 0)
            : (j['infoPack'] is num ? (j['infoPack'] as num).toInt() : 0).clamp(0, 3),
        widgetEnabled: j['widgetEnabled'] as bool? ?? true,
        culinaryPrefs: ((j['culinaryPrefs'] as List?) ?? const []).map((e) => e as String).toList(),
        editorMode: (j['editorMode'] is num) ? (j['editorMode'] as num).toInt().clamp(0, 2) : 1,
        clockOffsetMinutes: (j['clockOffsetMinutes'] is num) ? (j['clockOffsetMinutes'] as num).toInt().clamp(-720, 720) : 0,
        timeZoneName: (j['timeZoneName'] is String) ? j['timeZoneName'] as String : '',
        autoTimezone: (j['autoTimezone'] is bool) ? j['autoTimezone'] as bool : true,
      );
  }
}

/// Ajoute [n] jours **calendaires** à [d], sans risque au changement d'heure.
///
/// Ne PAS utiliser `d.add(Duration(days: n))` pour des dates au jour près :
/// le 25 octobre (fin du DST, jour de 25 h en Europe/Paris), ajouter 24 h
/// retombe sur la même date locale → boucle infinie dans les itérations.
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n, d.hour, d.minute, d.second);

/// Calcule les jours de la semaine contenant [date], selon le premier jour
/// de semaine choisi (lundi=1 … dimanche=7).
/// Niveaux de zoom discrets de la vue Jour — sauts LARGES :
/// pas de petits incréments de 10 %, on passe d'un niveau à l'autre d'un coup.
const List<double> dayZoomLevels = [0.8, 1.0, 1.3, 1.7, 2.2, 2.5];

/// Niveau de zoom juste au-dessus de [z] (ou le max).
double dayZoomIn(double z) {
  for (final l in dayZoomLevels) {
    if (l > z + 1e-9) return l;
  }
  return dayZoomLevels.last;
}

/// Niveau de zoom juste en dessous de [z] (ou le min).
double dayZoomOut(double z) {
  for (final l in dayZoomLevels.reversed) {
    if (l < z - 1e-9) return l;
  }
  return dayZoomLevels.first;
}

/// Aimante [minutes] sur la grille [snap] (15/30/60), borné à 0..1439.
int snapMinutesOf(int minutes, int snap) {
  final s = snap <= 0 ? 15 : snap;
  return (minutes / s).round() * s < 0 ? 0 : ((minutes / s).round() * s > 1439 ? 1439 : (minutes / s).round() * s);
}

/// Dernier jour de la semaine quand le premier jour est [startOfWeek]
/// (ex. semaine du jeudi → dernier jour = mercredi).
int autoEndOfWeek(int startOfWeek) => ((startOfWeek + 5) % 7) + 1;

DateTime startOfWeekFor(DateTime date, int startOfWeek) {
  final weekday = date.weekday; // 1=lundi … 7=dimanche
  final diff = (weekday - startOfWeek) % 7;
  return addDays(DateTime(date.year, date.month, date.day), -diff);
}

/// Jours affichés en vue semaine selon [span] :
/// 7 = semaine complète, 5 = lun–ven, 3 = ven–sam–dim (VSD), 2 = sam–dim (week-end),
/// 1 = un seul jour. Les vues 5/3/2 sont ancrées sur le lundi de la semaine.
/// Jours visibles pour une vue « span » (7/5/3/2/1), relativement au premier
/// jour de semaine CONFIGURÉ (et non en dur lundi) : 5 j = les 5 premiers jours
/// de la semaine configurée, 3 j = les 3 derniers, 2 j = les 2 derniers, 1 j = le 1er.
List<DateTime> visibleDaysFor(DateTime weekStart, int span, int startOfWeek) {
  final base = startOfWeekFor(weekStart, startOfWeek);
  switch (span) {
    case 5:
      return List.generate(5, (i) => addDays(base, i));
    case 3:
      return List.generate(3, (i) => addDays(base, 4 + i));
    case 2:
      return List.generate(2, (i) => addDays(base, 5 + i));
    case 1:
      return [base];
    default:
      return List.generate(7, (i) => addDays(base, i));
  }
}

/// Libellé d'une plage de jours façon « lun–ven » (noms courts, depuis le 1er jour configuré).
String spanLabel(int span, int startOfWeek) {
  String d(int weekday) => DateFormat('E', gLocale).format(DateTime(2024, 1, weekday)).replaceAll('.', '').toLowerCase();
  // 2024-01-01 = lundi (weekday 1) : DateTime(2024,1,wd) avec wd = 1..7 → lundi..dimanche
  int wd(int k) => ((startOfWeek - 1 + k) % 7) + 1; // jour de semaine du k-ième jour de la semaine configurée
  switch (span) {
    case 5:
      return '5 j — ${d(wd(0))}–${d(wd(4))}';
    case 3:
      return '3 j — ${d(wd(4))}–${d(wd(6))}';
    case 2:
      return '2 j — ${d(wd(5))}–${d(wd(6))}';
    case 1:
      return '1 j — ${d(wd(0))}';
    default:
      return T('7 j — semaine complète');
  }
}

/// Numéro de semaine ISO 8601.
int isoWeekNumber(DateTime date) {
  final monday = startOfWeekFor(date, 1);
  final thursday = addDays(monday, 3);
  final firstThursday = DateTime(thursday.year, 1, 4);
  final firstMonday = startOfWeekFor(firstThursday, 1);
  return 1 + thursday.difference(firstMonday).inDays ~/ 7;
}

/// Libellé de jour localisé à partir d'un pattern FR (ex. 'EEE d MMM yyyy') :
/// en EN, le numéro du jour prend l'ordinal anglais (« Tue 8th Dec 2026 »).
String dayLabel(DateTime d, String frPattern) {
  if (gLocale != 'en') return DateFormat(frPattern, gLocale).format(d);
  final parts = <String>[];
  if (frPattern.contains('E')) {
    parts.add(frPattern.contains('EEEE') ? DateFormat('EEEE', 'en').format(d) : DateFormat('EEE', 'en').format(d));
  }
  if (frPattern.contains('d')) parts.add('${d.day}${ordinalSuffixEn(d.day)}');
  if (frPattern.contains('MMMM')) parts.add(DateFormat('MMMM', 'en').format(d));
  else if (frPattern.contains('MMM')) parts.add(DateFormat('MMM', 'en').format(d));
  if (frPattern.contains('yyyy')) parts.add('${d.year}');
  return parts.join(' ');
}

/// Libellé de jour pour les puces/bandeaux de jour : « mar. 8 déc. » (FR) /
/// « TUE 8TH DECEMBER » (EN, avec ordinal anglais sur le numéro du jour).
String dayChipLabel(DateTime d) => dayLabel(d, gLocale == 'en' ? 'E d MMMM' : 'E d MMM');

/// Élément divers daté : facture (amount, échéance) ou anniversaire (date annuelle).
/// Titre localisé d'un élément divers (facture / anniversaire).
/// Les anniversaires auto ont un gabarit FR canonique « 🎂 Anniversaire de <nom> »
/// ou « 🎂 Mon anniversaire (<nom>) » : on traduit le gabarit, le nom reste tel quel.
String miscTitleLoc(MiscItem m) {
  final t = m.title;
  if (m.kind == 'anniversaire') {
    const p1 = '🎂 Anniversaire de ';
    if (t.startsWith(p1)) return '🎂 ${T('Anniversaire de')} ${t.substring(p1.length)}';
    const p2 = '🎂 Mon anniversaire';
    if (t.startsWith(p2)) return '🎂 ${T('Mon anniversaire')}${t.substring(p2.length)}';
  }
  return T(t);
}

class MiscItem {
  const MiscItem({required this.id, required this.title, required this.kind, this.amount, this.date, this.done = false});

  final String id;
  final String title;
  final String kind; // 'facture' | 'anniversaire'
  final double? amount;
  final DateTime? date;
  final bool done;

  MiscItem copyWith({String? title, double? amount, DateTime? date, bool? done}) => MiscItem(
        id: id, title: title ?? this.title, kind: kind, amount: amount ?? this.amount, date: date ?? this.date, done: done ?? this.done);

  Map<String, dynamic> toJson() => {
        'id': id, 'title': title, 'kind': kind,
        'amount': amount, 'date': date?.toIso8601String(), 'done': done,
      };

  factory MiscItem.fromJson(Map<String, dynamic> j) => MiscItem(
        id: j['id'] as String,
        title: j['title'] as String,
        kind: (j['kind'] as String?) ?? 'facture',
        amount: (j['amount'] as num?)?.toDouble(),
        date: j['date'] == null ? null : DateTime.tryParse(j['date'] as String),
        done: j['done'] as bool? ?? false,
      );
}

/// Grille de mois TOUJOURS complète pour les (mini-)calendriers :
/// 6 semaines × 7 jours = 42 cellules, en commençant au 1er jour de semaine
/// choisi dans les réglages (semaine contenant le 1er du mois).
/// Les trous de début sont remplis avec les derniers jours du mois précédent
/// (affichés grisés, ex. « L30 ») et ceux de fin avec les premiers jours du
/// mois suivant — plus aucune case vide (ex. décembre 2026 : L30 … D10 janvier).
List<DateTime> fullMonthGrid(DateTime month, int startOfWeek) {
  final first = DateTime(month.year, month.month, 1);
  final start = startOfWeekFor(first, startOfWeek);
  return List.generate(42, (i) => addDays(start, i));
}

/// Statut de la dernière synchro d'un calendrier externe (affiché dans les réglages).
class SyncStatus {
  const SyncStatus({required this.ok, required this.at, this.detail = '', this.events = 0});
  final bool ok;
  final DateTime at;
  final String detail;
  final int events;
  Map<String, dynamic> toJson() => {'ok': ok, 'at': at.toIso8601String(), 'detail': detail, 'events': events};
  factory SyncStatus.fromJson(Map<String, dynamic> j) => SyncStatus(
        ok: j['ok'] as bool? ?? false,
        at: DateTime.tryParse(j['at']?.toString() ?? '') ?? DateTime(2000),
        detail: j['detail']?.toString() ?? '',
        events: (j['events'] as num?)?.toInt() ?? 0,
      );
}
