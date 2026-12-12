import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

import 'engine.dart';
import 'log.dart';
import 'models.dart';
import 'recurrence.dart';
import 'i18n.dart';
import 'ics/ics.dart';
import 'sync/caldav.dart';
import 'autosched.dart';
import 'geo/travel.dart';
import 'sync/merge.dart';
import 'sync/share_service.dart';

const String kStorageKey = 'agenda_libre_v1';

/// Store global de l'app (initialisé dans main.dart).
late PlannerStore store; // réassignable dans les tests

/// ============================================================================
/// Horloge de l'app : [appNow] = heure du téléphone + décalage manuel
/// (clockOffsetMinutes) + fuseau horaire choisi (timeZoneName) dans les
/// réglages (« Horloge & fuseau horaire »). Toute l'app utilise appNowFor(settings)
/// à la place de appNowFor(settings) pour rester cohérente avec l'horloge réglée.
/// En cas de fuseau inconnu → repli robuste sur l'heure locale du téléphone.
/// ============================================================================
DateTime appNowFor(PlannerSettings s) {
  // auto ON -> fuseau du téléphone (timeZoneName forcé à '') ; OFF -> fuseau manuel
  final zoneName = s.autoTimezone ? '' : s.timeZoneName;
  try {
    tz_data.initializeTimeZones(); // idempotent : sûr même si déjà fait
    if (zoneName.isEmpty) {
      // « Fuseau local » = fuseau SYSTÈME (DateTime.now), jamais tz.local :
      // tz.local peut être UTC dans certains environnements (VM, tests), ce qui
      // décalait d'un jour l'app entre 00 h et 01 h (bug de minuit).
      var n = DateTime.now();
      if (s.clockOffsetMinutes != 0) n = n.add(Duration(minutes: s.clockOffsetMinutes));
      return n;
    }
    final loc = tz.getLocation(zoneName);
    var n = tz.TZDateTime.now(loc);
    if (s.clockOffsetMinutes != 0) n = n.add(Duration(minutes: s.clockOffsetMinutes));
    return DateTime(n.year, n.month, n.day, n.hour, n.minute, n.second, n.millisecond);
  } catch (e) {
    log.warn('appNow : fuseau « $zoneName » illisible, repli heure locale', e);
    return DateTime.now().add(Duration(minutes: s.clockOffsetMinutes)); // repli brut (évite la récursion)
  }
}

/// Horloge de l'app (voir doc au-dessus) : version globale qui lit les réglages
/// du store global, avec repli robuste si le global n'est pas encore initialisé
/// (tests unitaires avec un store local, démarrage très précoce).
DateTime appNow() {
  try {
    return appNowFor(store.settings);
  } catch (_) {
    return appNowFor(const PlannerSettings());
  }
}

/// Nom du fuseau **local** du téléphone, sans jamais planter si la base de
/// données tz n'est pas encore initialisée (tests, démarrage très précoce).
/// Nom de la zone "locale" du système, déduit du décalage UTC courant
/// (tz.local vaut souvent UTC hors Android → mauvais fuseau/pays détecté).
/// sert à l'affichage ET à la détection de région (effectiveZone).
String localTzName() {
  final off = DateTime.now().timeZoneOffset.inMinutes;
  const map = {
    -720: 'America/Anchorage', -660: 'America/Halifax', -600: 'America/Chicago', -480: 'America/New_York',
    -300: 'America/Sao_Paulo', -240: 'America/Halifax', -180: 'America/Sao_Paulo', -120: 'America/Denver',
    -60: 'Atlantic/Azores', 0: 'Europe/London', 60: 'Europe/Paris', 120: 'Europe/Athens', 180: 'Asia/Dubai',
    240: 'Asia/Dubai', 300: 'Asia/Karachi', 330: 'Asia/Kolkata', 360: 'Asia/Dhaka', 390: 'Asia/Bangkok',
    480: 'Asia/Shanghai', 540: 'Asia/Tokyo', 570: 'Australia/Sydney', 600: 'Australia/Sydney', 660: 'Pacific/Auckland',
  };
  return map[off] ?? 'UTC';
}

/// Catégories par défaut, façon code couleur papier.
/// Noms en FR CANONIQUE (jamais T() ici : la liste serait figée dans la langue du 1er appel) ;
/// traduction à l'affichage via T(cat.name), re-canonicalisation à la sauvegarde via canonicalFr.
List<Category> defaultCategories() => [
      Category(id: 'perso', name: 'Perso', color: 0xFF1E40AF),
      Category(id: 'pro', name: 'Pro', color: 0xFFEA580C),
      Category(id: 'famille', name: 'Famille', color: 0xFF16A34A),
      Category(id: 'sante', name: 'Santé', color: 0xFF9F1239),
      Category(id: 'loisirs', name: 'Loisirs', color: 0xFF7C3AED),
      Category(id: 'divers', name: 'Divers', color: 0xFF90A4AE),
    ];

/// Store central : événements, notes, catégories, réglages + persistance
/// locale (100 % hors-ligne, aucun compte, aucune donnée envoyée ailleurs).
class PlannerStore extends ChangeNotifier {
  PlannerStore({FlutterLocalNotificationsPlugin? notifications})
      : _notifications = notifications {
    // Le chargement démarre tout de suite, mais les méthodes publiques qui
    // modifient l'état (importBackup…) attendent [ready] d'abord : sinon le
    // load asynchrone risquerait d'écraser l'état fraîchement importé.
    _ready = load();
  }

  /// Future du chargement initial (démarré par le constructeur) : à attendre
  /// avant toute mutation pour éviter la course load/import.
  late final Future<void> _ready;
  Future<void> get ready => _ready;

  final FlutterLocalNotificationsPlugin? _notifications;

  final List<PlannerEvent> events = [];
  final List<NoteItem> notes = [];
  final List<Category> categories = [];
  final List<Habit> habits = []; // habitudes quotidiennes
  final Map<String, List<String>> habitDone = {}; // habitId -> dates (yyyy-M-d) faites
  final Map<String, Map<String, int>> weekCatGoals = {}; // semaine -> {categoryId: cible en minutes}
  final Map<String, String> weekGoals = {}; // clé = lundi de la semaine (ISO)
  final List<int> recentColors = []; // dernières couleurs choisies dans le panneau
  final List<String> recentTitles = []; // 8 derniers titres saisis (modèles rapides, façon maison)
  final List<InboxItem> inbox = []; // boîte de réception (vide-tête → glisser sur l'agenda)
  final List<ShopStore> shops = []; // magasins pour les listes de courses (façon la liste de courses maison)
  /// Menus de la semaine : clé 'yyyy-mm-dd' → {'matin':…, 'midi':…, 'soir':…} (vide = RAS)
  final Map<String, Map<String, String>> weekMenus = {};
  /// Recettes/produits favoris : « emoji|nom|course » (course = entree|plat|dessert, auto)
  final List<String> favFoods = [];
  final List<MiscItem> misc = []; // factures + anniversaires
  /// Produits personnalisés GLOBAUX (mémorisés, hors magasin) : nom + émoji + couleur + rubrique
  final List<CustomProduct> userProducts = [];
  /// Listes de courses nommées et mémorisées (snapshots de l'inbox), façon la liste de courses maison
  final List<ListTemplate> listTemplates = [];
  /// Semaines types : nom → événements sérialisés de la semaine modèle
  final Map<String, List<Map<String, dynamic>>> weekTemplates = {};
  final Map<String, String> monthGoals = {}; // 'yyyy-mm' → objectif du mois

  /// Événements synchronisés en live depuis les calendriers externes (.ics) :
  /// gardés à part des [events] (jamais écrits dans la backup), remplacés à
  /// chaque [syncExternalCalendars], tagués externalSource = id du calendrier.
  final List<PlannerEvent> externalEvents = [];

  /// Time tracking : temps réel chronométré par événement (eventId -> minutes
  /// cumulées), persisté. Le chrono EN COURS vit en mémoire vive seulement
  /// ([runningChrono]) : à la fermeture de l'app il est simplement abandonné.
  final Map<String, int> timeLogs = {};
  final Map<String, DateTime> runningChrono = {};

  /// Événements du planning actif (profil « moi » ou « invité ») + événements
  /// des calendriers externes synchronisés (dédoublonnés contre les locaux de
  /// même id, ex. importés à la main avant la synchro live).
  List<PlannerEvent> get visibleEvents {
    final own = events.where((e) => e.owner == settings.profile).toList();
    final ownIds = own.map((e) => e.id).toSet();
    return [
      ...own,
      ...externalEvents.where((e) => e.owner == settings.profile && !ownIds.contains(e.id)),
    ];
  }

  /// Plannings partagés reçus en lecture seule : ownerId → événements du proprio.
  /// Rafraîchis par ShareService.pullShared (jamais persistés dans la backup :
  /// ils appartiennent à l'autre appareil).
  final Map<String, List<PlannerEvent>> sharedByOwner = {};

  /// Occurrences partagées d'un jour donné (triées comme [eventsOn]).
  List<PlannerEvent> sharedOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    final out = <PlannerEvent>[];
    for (final list in sharedByOwner.values) {
      for (final e in list) {
        if (occurrencesInRange(e, d, d).isNotEmpty) out.add(e);
      }
    }
    out.sort((a, b) => (a.startMinutes ?? 25 * 60).compareTo(b.startMinutes ?? 25 * 60));
    return out;
  }

  /// Remplace les événements partagés d'un propriétaire et notifie l'UI.
  void setSharedEvents(String ownerId, List<PlannerEvent> evs) {
    sharedByOwner[ownerId] = evs;
    notifyListeners();
  }

  /// Fusionne des événements reçus d'un planning partagé (latest-wins par modifiedAt).
  void applySharedEvents(String ownerId, List<PlannerEvent> remote) {
    final cur = sharedByOwner[ownerId] ?? const <PlannerEvent>[];
    sharedByOwner[ownerId] = mergeEventLists(cur, remote);
    notifyListeners();
  }

  /// Met à jour un événement partagé (rôle « edit ») : localement + poussé au proprio.
  Future<bool> updateSharedEvent(PlannerEvent e) async {
    try {
      final ownerId = sharedOwnerOf(e.id);
      if (ownerId == null) return false;
      final list = sharedByOwner[ownerId]!;
      final i = list.indexWhere((x) => x.id == e.id);
      if (i < 0) return false;
      list[i] = e.copyWith(modifiedAt: appNow());
      notifyListeners();
      return await ShareService.instance.pushEventToOwner(ownerId, list[i]);
    } catch (err, st) {
      log.error('updateSharedEvent', err, st);
      return false;
    } finally {}
  }

  /// Retire un planning partagé rejoint (« quitter ») et notifie l'UI.
  void removeSharedOwner(String ownerId) {
    sharedByOwner.remove(ownerId);
    notifyListeners();
  }

  /// Propriétaire (ownerId) d'un événement partagé, null si inconnu.
  String? sharedOwnerOf(String eventId) {
    for (final en in sharedByOwner.entries) {
      if (en.value.any((x) => x.id == eventId)) return en.key;
    }
    return null;
  }

  /// Importe des événements venant d'un fichier .ics (Google/Outlook/…).
  /// Dédoublonne par id (UID) pour ne pas réimporter 2 fois le même rendez-vous.
  /// Renvoie le nombre d'événements réellement ajoutés.
  Future<int> importIcsEvents(List<PlannerEvent> parsed) async {
    var added = 0;
    for (final e in parsed) {
      if (events.any((x) => x.id == e.id)) continue; // déjà connu
      await addEvent(e);
      added++;
    }
    return added;
  }

  /// Synchronise en live les calendriers externes (.ics) réglés dans les options :
  /// récupère chaque URL, parse le .ics, et remplace [externalEvents] (dédoublonné
  /// par UID, tagué externalSource = id du calendrier, couleur = celle du calendrier).
  /// Un calendrier en échec (réseau coupé, URL invalide…) garde sa dernière synchro.
  /// [fetcher] est injectable pour les tests ; par défaut = vrai GET HTTP (20 s max).
  /// Retourne le nombre d'événements reçus ce tour. Ne lève jamais d'exception.
  /// Statut de la dernière synchro d'un calendrier externe (ICS ou CalDAV).
  final Map<String, SyncStatus> syncStatuses = {};

  /// Enregistre le statut de synchro d'un calendrier (persisté en prefs, jamais bloquant).
  void recordSyncStatus(String calId, bool ok, String detail, {int events = 0}) {
    try {
      final st = SyncStatus(ok: ok, at: appNow(), detail: detail, events: events);
      syncStatuses[calId] = st;
      SharedPreferences.getInstance()
          .then((p) => p.setString('kdanza_syncstatus_$calId', jsonEncode(st.toJson())))
          .catchError((_) => false);
    } catch (e) {
      log.warn('recordSyncStatus', e);
    }
  }

  /// Dernier lot de tâches placées automatiquement (pour annulation).
  List<String> _lastAutoSchedule = const [];
  bool get hasUndoableAutoSchedule => _lastAutoSchedule.isNotEmpty;

  /// AUTO-SCHEDULING CONTINU : place automatiquement les tâches non planifiées
  /// dans les trous libres (préférences apprises par catégorie, blocs focus protégés,
  /// limite de placements par jour). Retourne le nombre de tâches placées ce tour.
  /// Ne lève jamais d'exception.
  Future<int> autoScheduleTick() async {
    try {
      if (!settings.autoSchedule) return 0;
      final tasks = events.where((e) => e.isTask && !e.done).toList();
      if (tasks.isEmpty) return 0;
      final prefs = learnPreferredHours(events.where((e) => !e.isTask && e.startMinutes != null));
      final placements = planUnscheduledTasks(
        tasks: tasks,
        events: visibleEvents,
        categories: categories,
        from: appNow(),
        horizonDays: settings.autoScheduleHorizon,
        slotMinutes: settings.snapMinutes,
        maxPerDay: settings.autoScheduleMaxPerDay,
        protectFocus: settings.protectFocusBlocks,
        prefs: prefs,
        startHour: settings.gridStartHour,
        endHour: settings.gridEndHour > 0 ? settings.gridEndHour : 24,
        snapMinutes: settings.snapMinutes,
      );
      var n = 0;
      final placed = <String>[];
      for (final p in placements) {
        await updateEvent(p.task.copyWith(date: p.day, startMinutes: p.startMinutes, endMinutes: p.endMinutes));
        placed.add(p.task.id);
        n++;
      }
      if (n > 0) {
        _lastAutoSchedule = placed;
        log.info('auto-scheduling: $n tâche(s) placée(s) automatiquement');
      }
      return n;
    } catch (e, st) {
      log.error('autoScheduleTick', e, st);
      return 0;
    } finally {
      // jamais bloquant
    }
  }

  /// Annule le dernier lot de placements auto : les tâches redeviennent non planifiées.
  Future<int> undoLastAutoSchedule() async {
    if (_lastAutoSchedule.isEmpty) return 0;
    try {
      var n = 0;
      for (final id in _lastAutoSchedule) {
        final e = events.where((x) => x.id == id).firstOrNull;
        if (e == null) continue;
        // copyWith ne remet pas null → on passe par le JSON pour vider les horaires
        final j = e.toJson();
        j['startMinutes'] = null;
        j['endMinutes'] = null;
        await updateEvent(PlannerEvent.fromJson(j));
        n++;
      }
      _lastAutoSchedule = const [];
      log.info('auto-scheduling annulé : $n tâche(s) non planifiée(s)');
      return n;
    } catch (e, st) {
      log.error('undoLastAutoSchedule', e, st);
      return 0;
    } finally {}
  }

  Future<int> syncExternalCalendars({Future<String> Function(String url)? fetcher}) async {
    try {
      final fetch = fetcher ??
          (String url) async {
            final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
            if (resp.statusCode != 200) {
              throw StateError('HTTP ${resp.statusCode}');
            }
            return resp.body;
          };
      final out = <PlannerEvent>[];
      final failed = <String>{};
      var total = 0;
      for (final cal in settings.externalCalendars) {
        if (!cal.enabled) continue; // désactivé : on ne le récupère plus (ses events sont retirés)
        try {
          final raw = await fetch(cal.url);
          final parsed = parseIcs(raw, owner: settings.profile);
          var added = 0;
          for (final e in parsed) {
            if (out.any((x) => x.id == e.id)) continue; // même UID déjà vu (2 calendriers)
            out.add(e.copyWith(externalSource: cal.id, customColor: cal.color));
            added++;
          }
          total += added;
          recordSyncStatus(cal.id, true, 'OK', events: added);
          log.info('${T('sync ICS : ')}${cal.name} → $added${T(' événement(s)')}');
        } on FormatException catch (e, st) {
          failed.add(cal.id);
          recordSyncStatus(cal.id, false, 'contenu illisible');
          log.error('sync ICS ${cal.name}: contenu illisible, ancienne synchro conservée', e, st);
        } catch (e, st) {
          // réseau coupé, timeout, URL invalide… : on garde l'ancienne synchro de ce calendrier
          failed.add(cal.id);
          recordSyncStatus(cal.id, false, 'échec réseau');
          log.error('sync ICS ${cal.name}: échec, ancienne synchro conservée', e, st);
        } finally {
          // rien à nettoyer par calendrier ; bloc présent pour la symétrie du pattern
        }
      }
      // on conserve les événements des calendriers qui ont échoué ce tour
      final kept = externalEvents.where((e) => e.externalSource != null && failed.contains(e.externalSource!)).toList();
      externalEvents
        ..clear()
        ..addAll(kept)
        ..addAll(out.where((e) => !kept.any((x) => x.id == e.id)));
      notifyListeners();
      await _save();
      log.info('${T('sync ICS : ')}$total${T(' événement(s) externes au total')}');
      return total;
    } catch (e, st) {
      log.error('syncExternalCalendars', e, st);
      return 0;
    } finally {
      // la synchro ne doit jamais planter l'app, même en cas d'erreur globale
    }
  }

  // ---------------------------------------------------------------- tampons & conflits

  String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[àâä]'), 'a').replaceAll(RegExp(r'[éèêë]'), 'e').replaceAll(RegExp(r'[îï]'), 'i').replaceAll(RegExp(r'[ôö]'), 'o').replaceAll(RegExp(r'[ùûü]'), 'u').replaceAll(RegExp(r'[ç]'), 'c');

  /// Tampon (minutes) à ajouter APRÈS un bloc pour les calculs d'occupation :
  /// tampon visio manuel (10 min), tampon auto « réunion », temps de trajet si le bloc a un lieu.
  /// Le tampon n'est JAMAIS écrit dans endMinutes (la durée affichée ne change pas).
  int bufferAfterFor(PlannerEvent e) {
    var b = 0;
    if (e.bufferAfter) b = 10;
    if (settings.autoBufferMinutes > 0 && _isMeetingLike(e)) {
      if (settings.autoBufferMinutes > b) b = settings.autoBufferMinutes;
    }
    if (settings.travelBufferMinutes > 0 && e.note.startsWith('📍')) {
      if (settings.travelBufferMinutes > b) b = settings.travelBufferMinutes;
    }
    return b;
  }

  /// Tampon (minutes) à retirer AVANT un bloc pour les calculs d'occupation :
  /// tampon de préparation avant les réunions (réglage « prepBufferMinutes »).
  /// Jamais écrit dans startMinutes (l'heure affichée ne change pas).
  int bufferBeforeFor(PlannerEvent e) {
    if (settings.prepBufferMinutes > 0 && _isMeetingLike(e)) return settings.prepBufferMinutes;
    return 0;
  }

  /// Début effectif d'un bloc (début − tampon de prépa) pour les calculs d'occupation.
  int effectiveStartOf(PlannerEvent e) {
    final base = e.startMinutes ?? 0;
    return (base - bufferBeforeFor(e)).clamp(0, 24 * 60);
  }

  /// Vrai si le bloc chevauche un autre bloc du même jour (tampons inclus).
  bool hasConflict(PlannerEvent e) => conflictsFor(e).isNotEmpty;

  /// Un bloc est « réunion » s'il a un lien visio, un invité (« avec X »), ou une catégorie réunion.
  bool isMeetingLike(PlannerEvent e) => _isMeetingLike(e);

  bool _isMeetingLike(PlannerEvent e) {
    if (e.videoLink != null) return true;
    if (e.note.contains('avec ')) return true;
    final c = categoryOf(e);
    if (c != null) {
      final n = _norm(c.name);
      if (n.contains('reunion') || n.contains('meeting')) return true;
    }
    return false;
  }

  /// Fin effective d'un bloc (fin + tampon) pour les calculs d'occupation.
  int effectiveEndOf(PlannerEvent e) {
    final base = e.endMinutes ?? (e.startMinutes ?? 0) + 30;
    return base + bufferAfterFor(e);
  }

  /// Événements qui chevauchent [e] le même jour (tampons inclus), hors [e] elle-même.
  /// Sert à l'alerte de conflit dans l'éditeur (jamais bloquante, juste un avertissement).
  List<PlannerEvent> conflictsFor(PlannerEvent e) {
    if (e.startMinutes == null) return const [];
    final s = effectiveStartOf(e);
    final en = effectiveEndOf(e);
    return eventsOn(e.date)
        .where((x) => x.id != e.id && x.startMinutes != null)
        .where((x) => effectiveStartOf(x) < en && effectiveEndOf(x) > s)
        .toList();
  }

  /// Replanification dynamique : quand [overran] a dépassé sa durée prévue de
  /// [extra] minutes, décale les blocs suivants du jour pour éviter le chevauchement.
  /// Retourne le nombre de blocs déplacés.
  Future<int> replanAfterOverrun(DateTime day, PlannerEvent overran, int extra) async {
    if (!settings.autoReplan || extra <= 0 || overran.startMinutes == null) return 0;
    try {
      final d = DateTime(day.year, day.month, day.day);
      final plannedEnd = overran.endMinutes ?? overran.startMinutes! + 30;
      var cursor = plannedEnd + extra;
      final following = eventsOn(d)
          .where((e) => e.id != overran.id && !e.isTask && e.startMinutes != null && e.startMinutes! >= plannedEnd)
          .toList()
        ..sort((a, b) => a.startMinutes!.compareTo(b.startMinutes!));
      var moved = 0;
      final undo = <Map<String, dynamic>>[];
      final endLimit = (settings.gridEndHour > 0 ? settings.gridEndHour : 24) * 60;
      for (final e in following) {
        final dur = (e.endMinutes ?? e.startMinutes! + 30) - e.startMinutes!;
        if (e.startMinutes! >= cursor) {
          cursor = effectiveEndOf(e);
          continue; // déjà assez loin
        }
        var newStart = cursor;
        var newEnd = newStart + dur;
        var newDay = d;
        if (newEnd > endLimit) {
          // plus de place aujourd'hui → débordement sur le premier trou libre des jours suivants
          final spill = findFreeSlots(
            events: visibleEvents,
            from: addDays(d, 1),
            durationMinutes: dur,
            daysAhead: 7,
            maxResults: 1,
            snapMinutes: settings.snapMinutes,
            bufferAfter: bufferAfterFor,
            bufferBefore: bufferBeforeFor,
          );
          if (spill.isEmpty) break; // nulle part où aller
          newDay = spill.first.day;
          newStart = spill.first.startMinutes;
          newEnd = spill.first.endMinutes;
        }
        undo.add({'id': e.id, 'date': e.date.toIso8601String(), 'startMinutes': e.startMinutes, 'endMinutes': e.endMinutes});
        await updateEvent(e.copyWith(date: newDay, startMinutes: newStart, endMinutes: newEnd));
        moved++;
        cursor = newEnd + bufferAfterFor(e);
      }
      if (moved > 0) {
        _lastReplan = undo; // mémorisé pour undoLastReplan()
        log.info('replan: $moved bloc(s) décalé(s) après dépassement de « ${overran.title} » (+$extra min)');
      }
      return moved;
    } catch (e, st) {
      log.error('replanAfterOverrun', e, st);
      return 0;
    }
  }

  /// Dernier replan effectué (pour annulation) : {id, date, startMinutes, endMinutes}.
  List<Map<String, dynamic>> _lastReplan = const [];
  bool get hasUndoableReplan => _lastReplan.isNotEmpty;

  /// Annule le dernier replan de blocs (restaure dates/horaires d'origine).
  /// Retourne le nombre de blocs restaurés.
  Future<int> undoLastReplan() async {
    if (_lastReplan.isEmpty) return 0;
    try {
      var n = 0;
      for (final u in _lastReplan) {
        final e = events.where((x) => x.id == u['id']).firstOrNull;
        if (e == null) continue;
        await updateEvent(e.copyWith(
          date: DateTime.tryParse(u['date']?.toString() ?? '') ?? e.date,
          startMinutes: u['startMinutes'] as int?,
          endMinutes: u['endMinutes'] as int?,
        ));
        n++;
      }
      _lastReplan = const [];
      log.info('replan annulé : $n bloc(s) restauré(s)');
      return n;
    } catch (e, st) {
      log.error('undoLastReplan', e, st);
      return 0;
    } finally {
      // jamais bloquant
    }
  }

  // ---------------------------------------------------------------- time tracking

  /// Démarre le chrono d'un événement (mémoire vive ; un seul chrono par eventId).
  void startChrono(String eventId) {
    runningChrono[eventId] = appNowFor(settings);
    notifyListeners();
    log.info('chrono démarré pour $eventId');
  }

  /// Arrête le chrono d'un événement et cumule les minutes écoulées dans
  /// [timeLogs] (persisté). Retourne les minutes ajoutées (0 si pas de chrono).
  int stopChrono(String eventId) {
    final start = runningChrono.remove(eventId);
    if (start == null) return 0;
    final mins = appNowFor(settings).difference(start).inMinutes;
    if (mins > 0) {
      timeLogs[eventId] = (timeLogs[eventId] ?? 0) + mins;
      _save();
      // replanification dynamique : le bloc a dépassé sa durée prévue -> on décale la suite
      final ev = [...events, ...externalEvents].where((x) => x.id == eventId).firstOrNull;
      if (ev != null && ev.startMinutes != null && ev.endMinutes != null && settings.autoReplan) {
        final planned = ev.endMinutes! - ev.startMinutes!;
        final extra = mins - planned;
        if (extra > settings.snapMinutes) {
          replanAfterOverrun(ev.date, ev, extra); // fire-and-forget volontaire (log interne)
        }
      }
    }
    notifyListeners();
    log.info('chrono arrêté pour $eventId : +$mins min (cumul ${timeLogs[eventId] ?? 0} min)');
    return mins;
  }

  /// Le chrono tourne-t-il pour cet événement ?
  bool chronoRunning(String eventId) => runningChrono.containsKey(eventId);

  /// Minutes réellement chronométrées au total pour cet événement.
  int actualMinutesOf(PlannerEvent e) => timeLogs[e.id] ?? 0;

  /// Sync 2-way CalDAV : PULL (REPORT) + PUSH (PUT) des événements locaux vers
  /// les calendriers externes de provider 'caldav' (Nextcloud/ownCloud/Radicale).
  /// Les événements reçus qui viennent de Kdenza (UID …@kdenza) sont ignorés au pull
  /// (ils reflètent nos propres blocs) ; les autres alimentent [externalEvents].
  /// [clientFor] injectable pour les tests. Ne lève jamais d'exception.
  /// Résout un conflit de push CalDAV (412 Precondition Failed) en « latest-wins » :
  /// récupère la version distante du bloc, compare les horodatages (modifiedAt local
  /// vs LAST-MODIFIED/DTSTAMP distant), applique la plus récente.
  /// Retourne 'remote' (version distante adoptée localement), 'local' (locale renvoyée
  /// en force) ou '' (rien à faire). Ne lève jamais d'exception.
  Future<String> _resolveCaldavConflict(CalDAVClient client, PlannerEvent e) async {
    try {
      final r = await client.getHref('${e.id}.ics');
      if (r == null || r.statusCode != 200) return '';
      final remoteStamp = parseIcsStamp(r.body);
      final winner = chooseSyncWinner(localStamp: e.modifiedAt, remoteStamp: remoteStamp);
      if (winner == 'remote') {
        final remote = parseIcs(r.body, owner: e.owner).where((x) => x.id.contains(e.id)).toList();
        if (remote.isEmpty) return '';
        final re = remote.first;
        await updateEvent(e.copyWith(
          title: re.title, date: re.date, startMinutes: re.startMinutes, endMinutes: re.endMinutes, done: re.done,
        ));
        log.info('sync CalDAV: conflit sur « ${e.title} » → version distante adoptée (plus récente)');
        return 'remote';
      }
      // locale plus récente (ou stamp distant inconnu) : on renvoie la locale en force
      log.info('sync CalDAV: conflit sur « ${e.title} » → version locale renvoyée (plus récente)');
      return 'local';
    } catch (err, st) {
      log.error('syncCalDAV.resolveConflict', err, st);
      return '';
    } finally {
      // jamais bloquant
    }
  }

  Future<int> syncCalDAVCalendars({CalDAVClient? Function(ExternalCalendar cal, String user, String pass)? clientFor}) async {
    try {
      var total = 0;
      for (final cal in settings.externalCalendars) {
        if (!cal.enabled || cal.provider != 'caldav') continue;
        try {
          final prefs = await SharedPreferences.getInstance();
          final user = prefs.getString('kdanza_caldav_user_${cal.id}') ?? '';
          final pass = prefs.getString('kdanza_caldav_pass_${cal.id}') ?? '';
          final client = clientFor != null ? clientFor(cal, user, pass) : CalDAVClient(cal.url, user: user, password: pass);
          if (client == null) continue;
          // PUSH : tous les blocs horaires locaux visibles
          var pushed = 0;
          var conflictsResolved = 0;
          for (final e in visibleEvents.where((x) => !x.isTask && x.startMinutes != null)) {
            if (await client.pushEvent(e)) {
              pushed++;
            } else {
              // push refusé (412…) : résolution « latest-wins » avec la version distante
              final r = await _resolveCaldavConflict(client, e);
              if (r == 'remote') {
                conflictsResolved++;
              } else if (r == 'local') {
                if (await client.pushEvent(e, force: true)) pushed++;
                conflictsResolved++;
              }
            }
          }
          // PULL : événements distants
          final remote = await client.fetchAll(owner: settings.profile);
          var added = 0;
          for (final e in remote) {
            final uid = e.id; // 'ics-<UID>' — les UID Kdenza finissent par 'kdenza' après nettoyage
            final isOurs = e.note.contains('@kdenza') || uid.contains('kdenza');
            if (isOurs) {
              // notre propre reflet : si la version distante est PLUS RÉCENTE, on l'adopte (convergence 2-way)
              final localId = uid.startsWith('ics-') ? uid.substring(4).replaceAll(RegExp(r'kdenza$'), '') : uid.replaceAll(RegExp(r'kdenza$'), '');
              final local = events.where((x) => x.id == localId).firstOrNull;
              if (local != null && chooseSyncWinner(localStamp: local.modifiedAt, remoteStamp: e.modifiedAt) == 'remote') {
                await updateEvent(local.copyWith(
                  title: e.title, date: e.date, startMinutes: e.startMinutes, endMinutes: e.endMinutes, done: e.done,
                ));
                conflictsResolved++;
                log.info('sync CalDAV: « ${local.title} » mis à jour depuis la version distante (plus récente)');
              }
              continue;
            }
            if (externalEvents.any((x) => x.id == e.id) || events.any((x) => x.id == e.id)) continue;
            externalEvents.add(e.copyWith(externalSource: cal.id, customColor: cal.color));
            added++;
          }
          total += added;
          recordSyncStatus(cal.id, true, '$pushed${T(' envoyé(s), ')}$added${T(' reçu(s)')}${conflictsResolved > 0 ? '${T(', ')}$conflictsResolved${T(' conflit(s) résolu(s)')}' : ''}', events: added);
          log.info('${T('sync CalDAV : ')}${cal.name} → $pushed envoyé(s), $added reçu(s)');
        } on FormatException catch (e, st) {
          recordSyncStatus(cal.id, false, 'contenu illisible');
          log.error('sync CalDAV ${cal.name}: contenu illisible ignoré', e, st);
        } catch (e, st) {
          recordSyncStatus(cal.id, false, 'échec réseau');
          log.error('sync CalDAV ${cal.name}: échec (ignoré ce tour)', e, st);
        } finally {
          // symétrie 4 blocs
        }
      }
      if (total > 0) {
        notifyListeners();
        await _save();
      }
      return total;
    } catch (e, st) {
      log.error('syncCalDAVCalendars', e, st);
      return 0;
    } finally {
      // la synchro ne doit jamais planter l'app
    }
  }

  static String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';
  PlannerSettings settings = const PlannerSettings();
  bool loaded = false;
  bool lockRequested = false; // « Verrouiller maintenant » depuis le menu

  /// Demande le reverrouillage immédiat de l'app (si un PIN est réglé).
  void requestLock() {
    if (settings.appLockPin == null) return;
    lockRequested = true;
    notifyListeners();
  }

  void clearLockRequest() {
    lockRequested = false;
  }

  // ---------------------------------------------------------------- load/save

  /// Charge toutes les données persistées (SharedPreferences).
  ///
  /// Pattern « 4 blocs » : [try] lecture+parse → [on FormatException] JSON corrompu
  /// → [catch] toute autre erreur → [finally] état par défaut + notification UI.
  /// **Jamais** d'exception qui remonte : l'app démarre toujours, même avec des
  /// données illisibles (elles sont alors simplement ignorées et loguées).
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // statuts de synchro des calendriers externes (persistés à part)
      for (final k in prefs.getKeys()) {
        if (k.startsWith('kdanza_syncstatus_')) {
          try {
            final st = SyncStatus.fromJson(jsonDecode(prefs.getString(k)!) as Map<String, dynamic>);
            syncStatuses[k.substring('kdanza_syncstatus_'.length)] = st;
          } catch (_) {
            // statut illisible : ignoré
          }
        }
      }
      final raw = prefs.getString(kStorageKey);
      if (raw != null && raw.isNotEmpty) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        settings = PlannerSettings.fromJson(j['settings'] as Map<String, dynamic>);
        categories
          ..clear()
          ..addAll((j['categories'] as List).map((e) => Category.fromJson(e as Map<String, dynamic>)));
        events
          ..clear()
          ..addAll((j['events'] as List).map((e) => PlannerEvent.fromJson(e as Map<String, dynamic>)));
        notes
          ..clear()
          ..addAll((j['notes'] as List).map((e) => NoteItem.fromJson(e as Map<String, dynamic>)));
        weekGoals
          ..clear()
          ..addAll((j['weekGoals'] as Map<String, dynamic>? ?? const {}).map((k, v) => MapEntry(k, v as String)));
        habits
          ..clear()
          ..addAll(((j['habits'] as List?) ?? const []).map((e) => Habit.fromJson(e as Map<String, dynamic>)));
        habitDone
          ..clear()
          ..addAll((j['habitDone'] as Map<String, dynamic>? ?? const {}).map(
                (k, v) => MapEntry(k, (v as List).map((e) => e as String).toList()),
              ));
        weekCatGoals
          ..clear()
          ..addAll((j['weekCatGoals'] as Map<String, dynamic>? ?? const {}).map(
                (k, v) => MapEntry(k, (v as Map<String, dynamic>).map((a, b) => MapEntry(a, (b as num).toInt()))),
              ));
        recentColors
          ..clear()
          ..addAll(((j['recentColors'] as List?) ?? const []).map((e) => (e as num).toInt()));
        recentTitles
          ..clear()
          ..addAll(((j['recentTitles'] as List?) ?? const []).map((e) => e as String));
        inbox
          ..clear()
          ..addAll(((j['inbox'] as List?) ?? const []).map((e) => InboxItem.fromJson(e as Map<String, dynamic>)));
        shops
          ..clear()
          ..addAll(((j['shops'] as List?) ?? const []).map((e) => ShopStore.fromJson(e as Map<String, dynamic>)));
        weekMenus
          ..clear()
          ..addAll((j['weekMenus'] as Map<String, dynamic>? ?? const {}).map(
                (k, v) => MapEntry(k, (v as Map<String, dynamic>).map((a, b) => MapEntry(a, b as String))),
              ));
        favFoods
          ..clear()
          ..addAll(((j['favFoods'] as List?) ?? const []).map((e) => e as String));
        misc
          ..clear()
          ..addAll(((j['misc'] as List?) ?? const []).map((e) => MiscItem.fromJson(e as Map<String, dynamic>)));
        weekTemplates
          ..clear()
          ..addAll((j['weekTemplates'] as Map<String, dynamic>? ?? const {}).map(
                (k, v) => MapEntry(k, (v as List).map((e) => e as Map<String, dynamic>).toList()),
              ));
        monthGoals
          ..clear()
          ..addAll((j['monthGoals'] as Map<String, dynamic>? ?? const {}).map((k, v) => MapEntry(k, v as String)));
        userProducts
          ..clear()
          ..addAll(((j['userProducts'] as List?) ?? const []).map((e) => CustomProduct.fromJson(e as Map<String, dynamic>)));
        listTemplates
          ..clear()
          ..addAll(((j['listTemplates'] as List?) ?? const []).map((e) => ListTemplate.fromJson(e as Map<String, dynamic>)));
        externalEvents
          ..clear()
          ..addAll(((j['externalEvents'] as List?) ?? const []).map((e) => PlannerEvent.fromJson(e as Map<String, dynamic>)));
        timeLogs
          ..clear()
          ..addAll((j['timeLogs'] as Map<String, dynamic>? ?? const {}).map((k, v) => MapEntry(k, (v as num).toInt())));
      }
    } on FormatException catch (e, st) {
      // JSON corrompu : log + on repart sur des données vierges
      log.error('load: stockage illisible (JSON invalide), données ignorées', e, st);
    } catch (e, st) {
      // toute autre erreur (plugin indisponible, etc.) : log + on continue
      log.error('load: échec inattendu du chargement', e, st);
    } finally {
      // quoi qu'il arrive : valeurs par défaut + flag + notification de l'UI
      if (categories.isEmpty) categories.addAll(defaultCategories());
      if (favFoods.isEmpty) favFoods.addAll(defaultFavFoods());
      loaded = true;
      notifyListeners();
      log.info('load: ${events.length}${T(' événement(s), ')}${inbox.length} inbox, ${weekMenus.length} jour(s) de menus, ${misc.length} factures/anniv.');
    }
    // post-chargement (hors try : ne doit jamais empêcher le démarrage)
    try {
      // tâches non cochées des jours passés → aujourd'hui (« reporté »)
      if (settings.carryOverTasks) await carryOverTo(appNowFor(settings));
      await scheduleStandingNotifications();
    } catch (e, st) {
      log.error('load: post-traitement (report tâches / rappels)', e, st);
    }
  }

  /// Debounce d'écriture : les modifications rapprochées (drag de bloc, sliders,
  /// cases cochées en rafale…) sont coalescées en UNE écriture différée de 400 ms
  /// au lieu d'un JSON complet à chaque geste. La première écrit immédiatement.
  Timer? _saveTimer;
  DateTime? _lastWrite;

  /// Écriture immédiate et garantie (appelée à la fermeture de l'app via
  /// le cycle de vie, et utilisable par les tests) : annule le debounce en cours.
  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    await _saveNow();
  }

  Future<void> _save() async {
    final sinceLast = _lastWrite == null ? null : appNowFor(settings).difference(_lastWrite!);
    if (sinceLast != null && sinceLast.inMilliseconds < 400) {
      // une écriture récente existe : on laisse le timer faire le travail
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(milliseconds: 400), () {
        _saveTimer = null;
        _saveNow();
      });
      return;
    }
    await _saveNow();
  }

  Future<void> _saveNow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        kStorageKey,
        jsonEncode({
          'settings': settings.toJson(),
          'categories': categories.map((c) => c.toJson()).toList(),
          'events': events.map((e) => e.toJson()).toList(),
          'notes': notes.map((n) => n.toJson()).toList(),
          'weekGoals': weekGoals,
          'habits': habits.map((h) => h.toJson()).toList(),
          'habitDone': habitDone,
          'weekCatGoals': weekCatGoals,
          'recentColors': recentColors,
          'recentTitles': recentTitles,
          'inbox': inbox.map((i) => i.toJson()).toList(),
          'shops': shops.map((s) => s.toJson()).toList(),
          'weekMenus': weekMenus,
          'favFoods': favFoods,
          'misc': misc.map((m) => m.toJson()).toList(),
          'weekTemplates': weekTemplates,
          'monthGoals': monthGoals,
          'userProducts': userProducts.map((p) => p.toJson()).toList(),
          'listTemplates': listTemplates.map((t) => t.toJson()).toList(),
          'externalEvents': externalEvents.map((e) => e.toJson()).toList(),
          'timeLogs': timeLogs,
        }),
      );
      log.debug('save: ${events.length}${T(' événements écrits')}');
      _lastWrite = appNowFor(settings);
    } on Exception catch (e, st) {
      // plugin SharedPreferences indisponible, disque plein… : log + on garde l'état en mémoire
      log.error('_save: échec d’écriture (state conservé en mémoire)', e, st);
    } catch (e, st) {
      // attrape TOUT (même les Error) : une sauvegarde ne doit jamais planter l'app
      log.error('_save: erreur inattendue', e, st);
    } finally {
      // rien à libérer ici (SharedPreferences est stateless), bloc présent pour la méthode
    }
  }

  // ---------------------------------------------------------------- helpers

  /// Catégorie d'un événement (null si aucune / « Divers » implicite à l'affichage).
  Category? categoryOf(PlannerEvent e) {
    for (final c in categories) {
      if (c.id == e.categoryId) return c;
    }
    return null;
  }

  /// Événements (occurrences) d'un jour donné, triés : horaires d'abord
  /// par heure, puis tâches non cochées, puis cochées.
  List<PlannerEvent> eventsOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    final out = <PlannerEvent>[];
    for (final e in visibleEvents) {
      if (occurrencesInRange(e, d, d).isNotEmpty) out.add(e);
    }
    out.sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      // priorité haute d'abord, puis horaire, puis titre
      if (b.priority != a.priority) return b.priority.compareTo(a.priority);
      final sa = a.startMinutes ?? 25 * 60;
      final sb = b.startMinutes ?? 25 * 60;
      if (sa != sb) return sa.compareTo(sb);
      return a.title.compareTo(b.title);
    });
    return out;
  }

  /// Le créneau [start, end) du jour [day] est-il libre (aucun bloc horaire) ?
  bool slotFree(DateTime day, int start, int end) => !eventsOn(day).any((x) =>
      x.startMinutes != null && x.startMinutes! < end && (x.endMinutes ?? x.startMinutes! + 30) > start);

  List<PlannerEvent> eventsBetween(DateTime a, DateTime b) {
    final out = <PlannerEvent>[];
    for (final e in visibleEvents) {
      for (final occ in occurrencesInRange(e, a, b)) {
        out.add(e.copyWith(date: occ));
      }
    }
    out.sort((x, y) {
      final c = x.date.compareTo(y.date);
      if (c != 0) return c;
      return (x.startMinutes ?? 25 * 60).compareTo(y.startMinutes ?? 25 * 60);
    });
    return out;
  }

  List<PlannerEvent> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    return visibleEvents
        .where((e) => e.title.toLowerCase().contains(q) || e.note.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  // ---------------------------------------------------------------- events

  /// Mémorise un titre dans les « titres récents » (max 8, dédoublonné, façon maison).
  void _rememberTitle(String title) {
    final t = title.trim();
    if (t.isEmpty) return;
    recentTitles.remove(t);
    recentTitles.insert(0, t);
    if (recentTitles.length > 8) recentTitles.removeRange(8, recentTitles.length);
  }

  /// Ajoute un événement : l'enregistre, programme son rappel local,
  /// persiste, puis notifie l'UI. Toute erreur est loguée et n'empêche pas
  /// l'ajout en mémoire (l'UI reste cohérente).
  Future<void> addEvent(PlannerEvent e) async {
    try {
      events.add(e.modifiedAt == null ? e.copyWith(modifiedAt: appNow()) : e);
      _rememberTitle(e.title);
      await _scheduleReminder(e);
      await _save();
      log.debug('addEvent: « ${e.title} » le ${e.date}');
    } catch (err, st) {
      log.error('addEvent: « ${e.title} »', err, st);
    } finally {
      // dans tous les cas, l'UI reflète l'état réel du store
      notifyListeners();
    }
  }

  /// Met à jour un événement existant (même id) : reprogramme le rappel,
  /// persiste, notifie. Pattern try/catch/finally identique à [addEvent].
  Future<void> updateEvent(PlannerEvent e) async {
    try {
      final i = events.indexWhere((x) => x.id == e.id);
      if (i >= 0) events[i] = e.copyWith(modifiedAt: appNow()); // horodatage local pour le latest-wins
      _rememberTitle(e.title);
      await _cancelReminder(e.id);
      await _scheduleReminder(e);
      await _save();
      log.debug('updateEvent: « ${e.title} »');
    } catch (err, st) {
      log.error('updateEvent: « ${e.title} »', err, st);
    } finally {
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------- boîte de réception (inbox)

  /// Ajoute un élément dans la boîte de réception (texte + magasin + récurrent hebdo).
  Future<void> addInboxItem(String text, {String? shopId, bool recurring = false, String? emoji, int? color}) async {
    final t = text.trim();
    if (t.isEmpty) return;
    inbox.insert(0, InboxItem(
      id: 'in_${appNowFor(settings).microsecondsSinceEpoch}',
      text: t,
      createdAt: appNowFor(settings),
      shopId: shopId,
      recurring: recurring,
      emoji: emoji,
      color: color,
    ));
    notifyListeners();
    await _save();
  }

  /// Ajoute un produit personnalisé à un magasin (nom + émoji + pastille couleur).
  Future<void> addCustomProduct(String shopId, String name, {String? emoji, int? color}) async {
    final n = name.trim();
    if (n.isEmpty) return;
    final i = shops.indexWhere((s) => s.id == shopId);
    if (i < 0) return;
    final shop = shops[i];
    final p = CustomProduct(id: 'cp_${appNowFor(settings).microsecondsSinceEpoch}', name: n, emoji: emoji, color: color);
    shops[i] = shop.copyWith(customProducts: [...shop.customProducts, p]);
    notifyListeners();
    await _save();
  }

  /// Met à jour un produit personnalisé existant (renommer, changer émoji/couleur).
  Future<void> updateCustomProduct(String shopId, CustomProduct product) async {
    final i = shops.indexWhere((s) => s.id == shopId);
    if (i < 0) return;
    final shop = shops[i];
    shops[i] = shop.copyWith(customProducts: [
      for (final p in shop.customProducts) p.id == product.id ? product : p,
    ]);
    notifyListeners();
    await _save();
  }

  /// Supprime un produit personnalisé d'un magasin.
  Future<void> removeCustomProduct(String shopId, String productId) async {
    final i = shops.indexWhere((s) => s.id == shopId);
    if (i < 0) return;
    final shop = shops[i];
    shops[i] = shop.copyWith(customProducts: [
      for (final p in shop.customProducts)
        if (p.id != productId) p,
    ]);
    notifyListeners();
    await _save();
  }

  // -------------------------------------------------- produits perso globaux (mémorisés)

  /// Mémorise un produit perso GLOBAL (non rattaché à un magasin). Dédupliqué par nom.
  Future<void> addUserProduct(String name, {String? emoji, int? color, String? category}) async {
    final n = name.trim();
    if (n.isEmpty) return;
    if (userProducts.any((p) => p.name.toLowerCase() == n.toLowerCase())) return; // déjà mémorisé
    userProducts.add(CustomProduct(
      id: 'up_${appNowFor(settings).microsecondsSinceEpoch}',
      name: n,
      emoji: emoji,
      color: color,
      category: category,
    ));
    notifyListeners();
    await _save();
  }

  Future<void> updateUserProduct(CustomProduct product) async {
    final i = userProducts.indexWhere((p) => p.id == product.id);
    if (i >= 0) userProducts[i] = product;
    notifyListeners();
    await _save();
  }

  Future<void> removeUserProduct(String productId) async {
    userProducts.removeWhere((p) => p.id == productId);
    notifyListeners();
    await _save();
  }

  // -------------------------------------------------- listes de courses mémorisées (façon la liste de courses maison)

  /// Enregistre l'inbox actuel comme liste de courses nommée (snapshot).
  Future<void> saveInboxAsTemplate(String name) async {
    final n = name.trim();
    if (n.isEmpty || inbox.isEmpty) return;
    listTemplates.insert(0, ListTemplate(
      id: 'lt_${appNowFor(settings).microsecondsSinceEpoch}',
      name: n,
      createdAt: appNowFor(settings),
      items: [for (final i in inbox) InboxItem(id: i.id, text: i.text, createdAt: i.createdAt, shopId: i.shopId, recurring: i.recurring, emoji: i.emoji, color: i.color)],
    ));
    notifyListeners();
    await _save();
  }

  /// Recharge une liste mémorisée dans l'inbox (les éléments déjà présents ne sont pas dupliqués).
  Future<int> loadTemplate(String templateId) async {
    final t = listTemplates.where((x) => x.id == templateId).firstOrNull;
    if (t == null) return 0;
    var added = 0;
    for (final item in t.items) {
      final exists = inbox.any((x) => x.text.toLowerCase() == item.text.toLowerCase() && x.shopId == item.shopId);
      if (!exists) {
        inbox.insert(0, InboxItem(
          id: 'in_${appNowFor(settings).microsecondsSinceEpoch}_$added',
          text: item.text,
          createdAt: appNowFor(settings),
          shopId: item.shopId,
          recurring: item.recurring,
          emoji: item.emoji,
          color: item.color,
        ));
        added++;
      }
    }
    notifyListeners();
    await _save();
    return added;
  }

  Future<void> deleteTemplate(String templateId) async {
    listTemplates.removeWhere((t) => t.id == templateId);
    notifyListeners();
    await _save();
  }

  /// Supprime un élément ; s'il est récurrent (hebdo), il réapparaît la semaine prochaine.
  Future<void> removeInboxItem(String id) async {
    final i = inbox.indexWhere((x) => x.id == id);
    if (i < 0) return;
    final item = inbox[i];
    inbox.removeAt(i);
    if (item.recurring) {
      inbox.add(InboxItem(
        id: 'in_${appNowFor(settings).microsecondsSinceEpoch}_r',
        text: item.text,
        createdAt: (item.createdAt ?? appNowFor(settings)).add(const Duration(days: 7)),
        shopId: item.shopId,
        recurring: true,
        emoji: item.emoji,
        color: item.color,
      ));
    }
    notifyListeners();
    await _save();
  }

  /// « Vider » ne supprime que les éléments non récurrents (les récurrents restent).
  Future<void> clearInbox() async {
    inbox.removeWhere((i) => !i.recurring);
    notifyListeners();
    await _save();
  }

  /// Bascule le caractère récurrent (hebdo) d'un élément de l'inbox.
  Future<void> toggleInboxRecurring(String id) async {
    final i = inbox.indexWhere((x) => x.id == id);
    if (i < 0) return;
    final it = inbox[i];
    inbox[i] = InboxItem(
      id: it.id, text: it.text, createdAt: it.createdAt,
      shopId: it.shopId, recurring: !it.recurring,
    );
    notifyListeners();
    await _save();
  }

  // ---------------------------------------------------------------- magasins (façon la liste de courses maison)

  ShopStore? shopOf(String? shopId) => shopId == null ? null : shops.where((s) => s.id == shopId).firstOrNull;

  Future<void> addShop(String name, int color) async {
    final n = name.trim();
    if (n.isEmpty) return;
    shops.add(ShopStore(id: 'shop_${appNowFor(settings).microsecondsSinceEpoch}', name: n, color: color));
    notifyListeners();
    await _save();
  }

  Future<void> updateShop(ShopStore shop) async {
    final i = shops.indexWhere((s) => s.id == shop.id);
    if (i >= 0) shops[i] = shop;
    notifyListeners();
    await _save();
  }

  Future<void> removeShop(String id) async {
    shops.removeWhere((s) => s.id == id);
    for (var i = 0; i < inbox.length; i++) {
      if (inbox[i].shopId == id) {
        inbox[i] = InboxItem(id: inbox[i].id, text: inbox[i].text, createdAt: inbox[i].createdAt, shopId: null, recurring: inbox[i].recurring);
      }
    }
    notifyListeners();
    await _save();
  }

  /// Réordonne la boîte de réception (poignée de drag, façon la liste de courses maison).
  Future<void> reorderInbox(int from, int to) async {
    try {
      if (from < 0 || from >= inbox.length || to < 0 || to > inbox.length) return;
      if (from < to) to -= 1;
      final item = inbox.removeAt(from);
      inbox.insert(to, item);
      notifyListeners();
      await _save();
    } catch (_) {
      // ne jamais planter sur un réordonnancement
    }
  }

  /// Glisse un élément de l'inbox sur l'agenda : crée l'événement/tâche au jour
  /// (et au créneau si [startMinutes] est donné) puis retire l'élément de l'inbox.
  Future<void> moveInboxToAgenda(String inboxId, DateTime day, {int? startMinutes, int? endMinutes}) async {
    try {
      final i = inbox.indexWhere((x) => x.id == inboxId);
      if (i < 0) return;
      final item = inbox[i];
      // l'emoji du produit perso, sinon un emoji en début de texte, devient l'emoji de l'événement
      String? emoji = item.emoji;
      var title = item.text;
      if (emoji == null) {
        final em = RegExp(r'^\s*(\p{Emoji}(?:\p{Emoji_Modifier}|\uFE0F|\u200D\p{Emoji})*)', unicode: true).firstMatch(title);
        if (em != null) {
          emoji = em.group(1);
          title = title.substring(em.end).trim();
        }
      }
      final ev = PlannerEvent(
        id: 'e_${appNowFor(settings).microsecondsSinceEpoch}',
        title: title,
        emoji: emoji,
        customColor: item.color, // pastille couleur du produit perso reprise sur le bloc
        date: DateTime(day.year, day.month, day.day),
        startMinutes: startMinutes,
        endMinutes: endMinutes,
        owner: settings.profile,
      );
      inbox.removeAt(i);
      await addEvent(ev);
      // élément récurrent hebdo : il revient dans l'inbox la semaine prochaine (émoji/couleur conservés)
      if (item.recurring) {
        inbox.add(InboxItem(
          id: 'in_${appNowFor(settings).microsecondsSinceEpoch}_r',
          text: item.text,
          createdAt: (item.createdAt ?? appNowFor(settings)).add(const Duration(days: 7)),
          shopId: item.shopId,
          recurring: true,
          emoji: item.emoji,
          color: item.color,
        ));
        await _save();
      }
    } catch (_) {
      // ne jamais planter sur un dépôt
    }
  }

  // ---------------------------------------------------------------- assistant intelligent (100 % local)

  /// Découpe une grosse tâche en [count] sous-blocs de [blockMinutes],
  /// répartis sur les jours suivants (à partir de [from], 9 h par défaut,
  /// en évitant les créneaux déjà occupés). Retourne les événements créés.
  Future<List<PlannerEvent>> splitTaskIntoBlocks(String title, int count, int blockMinutes, {DateTime? from}) async {
    final created = <PlannerEvent>[];
    try {
      final now = appNowFor(settings);
      final first = DateTime((from ?? now).year, (from ?? now).month, (from ?? now).day);
      for (var i = 0; i < count; i++) {
        var day = addDays(first, i);
        var start = 9 * 60;
        // éviter les chevauchements : avancer tant qu'un bloc existe déjà à ce créneau
        bool overlaps(DateTime d, int s, int e) => eventsOn(d).any((x) =>
            !x.isTask && x.startMinutes != null && x.endMinutes != null && s < x.endMinutes! && e > x.startMinutes!);
        while (overlaps(day, start, start + blockMinutes) && start + blockMinutes <= 20 * 60) {
          start += 30;
        }
        final ev = PlannerEvent(
          id: 'e_${appNowFor(settings).microsecondsSinceEpoch}_$i',
          title: '$title (${i + 1}/$count)',
          date: day,
          startMinutes: start,
          endMinutes: start + blockMinutes,
          owner: settings.profile,
        );
        await addEvent(ev);
        created.add(ev);
      }
    } catch (_) {
      // ne jamais planter sur un découpage
    }
    return created;
  }

  /// Réorganise le reste de la journée : tous les blocs horaires de [day]
  /// encore à venir sont compactés dans l'ordre, en partant de maintenant
  /// (arrondi au quart d'heure suivant), durées conservées. Retourne le nombre de blocs déplacés.
  Future<int> reorganizeRestOfDay(DateTime day) async {
    try {
      final now = appNowFor(settings);
      final d = DateTime(day.year, day.month, day.day);
      final nowMin = d == DateTime(now.year, now.month, now.day) ? now.hour * 60 + now.minute : 0;
      final upcoming = eventsOn(d)
          .where((e) => !e.isTask && e.startMinutes != null && e.startMinutes! >= nowMin)
          .toList()
        ..sort((a, b) => a.startMinutes!.compareTo(b.startMinutes!));
      if (upcoming.isEmpty) return 0;
      var cursor = ((nowMin + 15) / 15).ceil() * 15; // quart d'heure suivant
      var moved = 0;
      for (final e in upcoming) {
        final dur = (e.endMinutes != null && e.endMinutes! > e.startMinutes!) ? e.endMinutes! - e.startMinutes! : 60;
        if (cursor != e.startMinutes) moved++;
        events[events.indexWhere((x) => x.id == e.id)] = e.copyWith(startMinutes: cursor, endMinutes: cursor + dur);
        cursor += dur + 15; // petite pause entre les blocs
      }
      if (moved > 0) {
        notifyListeners();
        await _save();
      }
      return moved;
    } catch (_) {
      return 0;
    }
  }

  /// Planification auto de la journée : place les tâches sans heure
  /// de [day] dans les trous libres de la journée, à partir de 9 h (ou de maintenant).
  /// Retourne le nombre de tâches planifiées.
  Future<int> autoPlanDay(DateTime day) async {
    try {
      final now = appNowFor(settings);
      final d = DateTime(day.year, day.month, day.day);
      final isToday = d == DateTime(now.year, now.month, now.day);
      final tasks = eventsOn(d).where((e) => e.isTask && !e.done).toList();
      if (tasks.isEmpty) return 0;
      // durée estimée par défaut : 45 min par tâche
      const block = 45;
      final slots = findFreeSlots(
        events: visibleEvents,
        bufferAfter: bufferAfterFor,
        from: isToday ? now : d.add(const Duration(hours: 9)),
        durationMinutes: block,
        daysAhead: 1,
        startHour: isToday ? now.hour : 9,
        endHour: settings.gridEndHour > 0 ? settings.gridEndHour : 20,
        maxResults: tasks.length,
      );
      var placed = 0;
      for (var i = 0; i < tasks.length && i < slots.length; i++) {
        final t = tasks[i];
        final s = slots[i];
        events[events.indexWhere((x) => x.id == t.id)] = t.copyWith(
          date: s.day,
          startMinutes: s.startMinutes,
          endMinutes: s.endMinutes,
        );
        placed++;
      }
      if (placed > 0) {
        notifyListeners();
        await _save();
      }
      return placed;
    } catch (_) {
      return 0;
    }
  }

  /// Reporte manuellement une tâche au lendemain (menu appui long, façon maison).
  Future<void> deferToTomorrow(String id) async {
    try {
      final i = events.indexWhere((x) => x.id == id);
      if (i < 0) return;
      final e = events[i];
      if (!e.isTask) return;
      final now = appNowFor(settings);
      final tomorrow = addDays(DateTime(now.year, now.month, now.day), 1);
      events[i] = e.copyWith(date: tomorrow, carried: true);
      notifyListeners();
      await _save();
    } catch (_) {
      // ne jamais planter sur un report
    }
  }

  PlannerEvent? _lastRemoved; // pour « Annuler » après suppression

  /// Supprime un événement et annule son rappel. L'événement supprimé est
  /// gardé dans [_lastRemoved] pour permettre « Annuler » ([undoRemove]).
  /// Pattern try/catch/finally : la suppression est toujours notifiée à l'UI.
  Future<void> removeEvent(String id) async {
    try {
      final i = events.indexWhere((x) => x.id == id);
      if (i >= 0) _lastRemoved = events[i];
      events.removeWhere((x) => x.id == id);
      await _cancelReminder(id);
      await _save();
      log.debug('removeEvent: id=$id');
    } catch (err, st) {
      log.error('removeEvent: id=$id', err, st);
    } finally {
      notifyListeners();
    }
  }

  /// Annule la dernière suppression (bouton « Annuler » de la snackbar).
  Future<bool> undoRemove() async {
    final e = _lastRemoved;
    if (e == null) return false;
    _lastRemoved = null;
    await addEvent(e);
    return true;
  }

  /// Coche/décoche une tâche : joue la sonnerie de sa catégorie (ou celle de
  /// l'app), persiste, notifie l'UI et met à jour la notification permanente.
  /// Pattern try/catch/finally : la coche est toujours reflétée même si la
  /// sauvegarde échoue (loguée).
  Future<void> toggleDone(String id) async {
    try {
      final i = events.indexWhere((x) => x.id == id);
      if (i < 0) return;
      events[i] = events[i].copyWith(done: !events[i].done);
      // plus de « son joué » au cochage : seuls les bruits de gestes (playUi) restent
      await _save();
      await updateOngoingNotification();
      log.debug('toggleDone: id=$id → ${events[i].done}');
    } catch (err, st) {
      log.error('toggleDone: id=$id', err, st);
    } finally {
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------- report de tâches

  /// Reporte au jour [target] toutes les tâches non cochées dont la date est
  /// strictement antérieure (hors répétitions) et les marque « reporté ».
  /// Renvoie le nombre de tâches déplacées.
  Future<int> carryOverTo(DateTime target) async {
    final t = DateTime(target.year, target.month, target.day);
    var n = 0;
    for (final e in List<PlannerEvent>.of(events)) {
      if (!e.isTask || e.done || !e.recurrence.isNone) continue;
      final d = DateTime(e.date.year, e.date.month, e.date.day);
      if (d.isBefore(t)) {
        final i = events.indexOf(e);
        events[i] = e.copyWith(date: t, carried: true);
        n++;
      }
    }
    if (n > 0) {
      notifyListeners();
      await _save();
    }
    return n;
  }

  // ---------------------------------------------------------------- réinitialisation

  /// Supprime les événements (sans récurrence) de la semaine [weekStart..+7[.
  Future<int> resetWeek(DateTime weekStart) async {
    final a = DateTime(weekStart.year, weekStart.month, weekStart.day);
    final b = addDays(a, 7);
    final doomed = events
        .where((e) => e.recurrence.isNone && !DateTime(e.date.year, e.date.month, e.date.day).isBefore(a) && DateTime(e.date.year, e.date.month, e.date.day).isBefore(b))
        .map((e) => e.id)
        .toList();
    for (final id in doomed) {
      await removeEvent(id);
    }
    weekGoals.removeWhere((k, _) => DateTime.tryParse(k)?.isAtSameMomentAs(a) ?? false);
    notifyListeners();
    await _save();
    return doomed.length;
  }

  /// Tout réinitialise : événements, notes, objectifs, réglages par défaut.
  Future<void> resetAll() async {
    for (final e in List<PlannerEvent>.of(events)) {
      await _cancelReminder(e.id);
    }
    events.clear();
    notes.clear();
    weekGoals.clear();
    recentColors.clear();
    settings = const PlannerSettings();
    notifyListeners();
    await _save();
    await scheduleStandingNotifications();
  }

  /// Duplique un événement vers un autre jour (copier/déplacer façon planner).
  Future<void> moveEventTo(String id, DateTime newDay) async {
    final i = events.indexWhere((x) => x.id == id);
    if (i < 0) return;
    final e = events[i];
    events[i] = e.copyWith(date: DateTime(newDay.year, newDay.month, newDay.day));
    await _cancelReminder(id);
    await _scheduleReminder(events[i]);
    notifyListeners();
    await _save();
  }

  // ---------------------------------------------------------------- notes

  Future<void> addNote(String text) async {
    notes.insert(
      0,
      NoteItem(id: appNowFor(settings).millisecondsSinceEpoch.toString(), text: text, createdAt: appNowFor(settings)),
    );
    notifyListeners();
    await _save();
  }

  Future<void> toggleNote(String id) async {
    final i = notes.indexWhere((n) => n.id == id);
    if (i < 0) return;
    notes[i] = notes[i].copyWith(done: !notes[i].done);
    notifyListeners();
    await _save();
  }

  Future<void> removeNote(String id) async {
    notes.removeWhere((n) => n.id == id);
    notifyListeners();
    await _save();
  }

  // ---------------------------------------------------------------- categories

  Future<void> addCategory(Category c) async {
    categories.add(c);
    notifyListeners();
    await _save();
  }

  Future<void> updateCategory(Category c) async {
    final i = categories.indexWhere((x) => x.id == c.id);
    if (i >= 0) categories[i] = c;
    notifyListeners();
    await _save();
  }

  Future<void> removeCategory(String id) async {
    categories.removeWhere((c) => c.id == id);
    for (final e in events) {
      if (e.categoryId == id) {
        final i = events.indexOf(e);
        events[i] = e.copyWith(categoryId: null);
      }
    }
    notifyListeners();
    await _save();
  }

  // ---------------------------------------------------------------- settings

  Future<void> updateSettings(PlannerSettings s) async {
    // Pattern 4 blocs : l'UI est notifiée quoi qu'il arrive ; une erreur de
    // persistance ou de notifications est loguée mais n'empêche pas le réglage.
    try {
      settings = s;
      // UI D'ABORD (0 latence) : on notifie les listeners AVANT la persistance,
      // sinon chaque changement de réglage (ex. switch de style) attendait l'écriture
      // disque du JSON complet -> plusieurs secondes de « retard » perçu.
      notifyListeners();
      await _save(); // persistance en arrière-plan
      await scheduleStandingNotifications();
    } on Exception catch (e) {
      log.warn('updateSettings: persistance/notifications ignorées (réglage en mémoire OK)', e);
    } catch (e, st) {
      log.error('updateSettings', e, st);
    } finally {
      // le réglage est appliqué en mémoire même si le disque a échoué
    }
  }

  // ---------------------------------------------------------------- reminders

  Future<void> initNotifications() async {
    final plugin = _notifications;
    if (plugin == null || kIsWeb) return;
    try {
      tz_data.initializeTimeZones();
      await plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      await plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {
      // pas de notification si l'OS refuse : l'app continue sans
    }
  }

  int _notifId(String eventId) => eventId.hashCode & 0x7fffffff;

  Future<void> _scheduleReminder(PlannerEvent e) async {
    final plugin = _notifications;
    if (plugin == null || kIsWeb) return;
    if (!settings.notificationsEnabled) return;
    if (e.startMinutes == null || e.done) return;
    try {
      final day = DateTime(e.date.year, e.date.month, e.date.day);
      // 1) rappel standard « X min avant »
      if (e.reminderMinutes != null) {
        final trigger = day.add(Duration(minutes: e.startMinutes! - e.reminderMinutes!));
        if (!trigger.isBefore(appNowFor(settings))) {
          await plugin.zonedSchedule(
            _notifId(e.id),
            '${T('Rappel : ')}${T(e.title)}',
            '${T('Prévu à ')}${_fmtTime(e.startMinutes!)}',
            _tzDateTime(trigger),
            NotificationDetails(android: _reminderDetails(e)),
            androidScheduleMode: AndroidScheduleMode.inexact,
            uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
      // 2) rappel géolocalisé « heure de départ » : lieu + distance connus → trajet selon le mode
      final place = e.placeEffective;
      final km = e.placeKm;
      if (place != null && km != null && km > 0) {
        final mode = e.travelMode ?? settings.defaultTravelMode;
        final dep = departureMinutes(e.startMinutes!, km, mode);
        final depTrigger = day.add(Duration(minutes: dep));
        if (depTrigger.isAfter(appNowFor(settings))) {
          final mins = travelMinutes(km, mode);
          await plugin.zonedSchedule(
            (_notifId(e.id) ^ 0x2f2f2f2f) & 0x7fffffff,
            '${T('🚗 Partez maintenant — ')}${T(e.title)}',
            '${T('Trajet : ')}$mins min · ${km.toStringAsFixed(1)}${T(' km · arrivée prévue à ')}${_fmtTime(e.startMinutes!)}',
            _tzDateTime(depTrigger),
            NotificationDetails(android: _reminderDetails(e)),
            androidScheduleMode: AndroidScheduleMode.inexact,
            uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
    } catch (_) {
      // rappel non planifié : pas grave
    }
  }

  /// Sonnerie d'alarme des rappels, choisie dans les réglages :
  /// 'system' = sonnerie d'ALARME du téléphone (défaut),
  /// 'app' = un des sons embarqués (assets/sounds copiés dans res/raw),
  /// 'file' = fichier audio personnel (URI content:// ou chemin).
  /// Retourne null si rien de valide : le canal garde alors son son par défaut,
  /// et un réglage invalide ne doit jamais empêcher la notification de partir.
  AndroidNotificationSound? _alarmSound() {
    try {
      final s = settings;
      switch (s.alarmSoundMode) {
        case 'app':
          if (s.alarmSoundName.isNotEmpty) {
            return RawResourceAndroidNotificationSound(s.alarmSoundName);
          }
          return null;
        case 'file':
          if (s.alarmFilePath.isNotEmpty) {
            return UriAndroidNotificationSound(s.alarmFilePath);
          }
          return null;
        default: // 'system'
          return const UriAndroidNotificationSound('content://settings/system/alarm_alert');
      }
    } catch (_) {
      return null;
    }
  }

  /// Style de notification choisi dans les réglages :
  /// « ligne » = la journée en une ligne, « neon » = tâche en grand + heure,
  /// « cadran » = barre/anneau de progression de la tâche.
  AndroidNotificationDetails _reminderDetails(PlannerEvent e) {
    final dur = (e.endMinutes ?? (e.startMinutes! + 60)) - (e.startMinutes ?? 0);
    switch (settings.notifStyle) {
      case 'neon':
        return AndroidNotificationDetails(
          'rappels', T('Rappels'),
          channelDescription: T('Rappels de vos événements'),
          enableVibration: settings.vibrate,
          playSound: true,
          sound: _alarmSound(),
          audioAttributesUsage: AudioAttributesUsage.alarm,
          styleInformation: BigTextStyleInformation(
            '${T(e.title)}\n${_fmtTime(e.startMinutes!)} – ${_fmtTime(e.endMinutes ?? e.startMinutes! + 60)}',
            contentTitle: T(e.title),
            summaryText: '${T('Il reste ')}${_fmtDur(dur)}',
          ),
        );
      case 'cadran':
        return AndroidNotificationDetails(
          'rappels', T('Rappels'),
          channelDescription: T('Rappels de vos événements'),
          enableVibration: settings.vibrate,
          playSound: true,
          sound: _alarmSound(),
          audioAttributesUsage: AudioAttributesUsage.alarm,
          showProgress: true,
          maxProgress: dur > 0 ? dur : 1,
          progress: 0,
          onlyAlertOnce: true,
        );
      default: // 'ligne'
        return AndroidNotificationDetails(
          'rappels', T('Rappels'),
          channelDescription: T('Rappels de vos événements'),
          enableVibration: settings.vibrate,
          playSound: true,
          sound: _alarmSound(),
          audioAttributesUsage: AudioAttributesUsage.alarm,
          styleInformation: BigTextStyleInformation(
            '${T('Prévu à ')}${_fmtTime(e.startMinutes!)} — ${T(e.title)}',
            contentTitle: '${T('Rappel : ')}${T(e.title)}',
          ),
        );
    }
  }

  static String _fmtDur(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    if (h == 0) return '$m min';
    if (m == 0) return '$h h';
    return '$h h ${m.toString().padLeft(2, '0')}';
  }

  // ------------------------------------------------------- notifications « standing »

  Timer? _ongoingTimer;
  static const int _ongoingId = 9000;
  static const int _weeklyPrepId = 9001;
  static const int _morningId = 9002;

  /// (Re)programme les notifications récurrentes : rappel « préparer la semaine »
  /// (dernier jour de la semaine choisi, à l'heure choisie) et notification du
  /// matin avec les tâches du jour. Appelé au chargement et à chaque réglage.
  Future<void> scheduleStandingNotifications() async {
    final plugin = _notifications;
    if (plugin == null || kIsWeb) return;
    try {
      await plugin.cancel(_weeklyPrepId);
      if (settings.notificationsEnabled && settings.weeklyPrepReminder) {
        await plugin.zonedSchedule(
          _weeklyPrepId,
          T('Prépare ta semaine'),
          'Dernier jour de la semaine : pense à préparer la semaine prochaine.',
          _nextWeekly(settings.weeklyPrepDay, settings.weeklyPrepHour),
          NotificationDetails(android: AndroidNotificationDetails(
            'standing', T('Rappels automatiques'),
            channelDescription: T('Préparation de la semaine et du matin'),
            playSound: true,
            sound: _alarmSound(),
            audioAttributesUsage: AudioAttributesUsage.alarm,
          )),
          androidScheduleMode: AndroidScheduleMode.inexact,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
      await plugin.cancel(_morningId);
      if (settings.notificationsEnabled && settings.morningReminder) {
        final tomorrow = appNowFor(settings).add(const Duration(days: 1));
        final tasks = eventsOn(tomorrow).where((e) => e.isTask && !e.done).length;
        final planned = eventsOn(tomorrow).where((e) => !e.isTask).length;
        await plugin.zonedSchedule(
          _morningId,
          tasks > 0 ? '${T('Aujourd’hui : ')}$tasks${T(' tâche(s)')}' : T('Bonne journée'),
          planned > 0 ? '$planned${T(' activité(s) et ')}$tasks${T(' tâche(s) aujourd’hui.')}' : (tasks > 0 ? '$tasks${T(' tâche(s) aujourd’hui.')}' : T('Rien de prévu aujourd’hui.')),
          _nextDaily(settings.morningHour),
          NotificationDetails(android: AndroidNotificationDetails(
            'standing', T('Rappels automatiques'),
            channelDescription: T('Préparation de la semaine et du matin'),
            playSound: true,
            sound: _alarmSound(),
            audioAttributesUsage: AudioAttributesUsage.alarm,
          )),
          androidScheduleMode: AndroidScheduleMode.inexact,
          matchDateTimeComponents: DateTimeComponents.time,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    } catch (_) {
      // si l’OS refuse, l’app continue sans ces rappels
    }
    _ongoingTimer?.cancel();
    if (!kIsWeb) {
      _ongoingTimer = Timer.periodic(const Duration(minutes: 1), (_) => updateOngoingNotification());
    }
    await updateOngoingNotification();
  }

  tz.TZDateTime _nextWeekly(int weekday, int hour) {
    var d = appNowFor(settings);
    var add = (weekday - d.weekday) % 7;
    if (add == 0 && (d.hour > hour || (d.hour == hour && d.minute >= 0))) add = 7;
    d = DateTime(d.year, d.month, d.day + add, hour, 0);
    return _tzDateTime(addDays(d, 7).isBefore(appNowFor(settings)) ? addDays(d, 7) : d);
  }

  tz.TZDateTime _nextDaily(int hour) {
    var d = DateTime(appNowFor(settings).year, appNowFor(settings).month, appNowFor(settings).day, hour, 0);
    if (d.isBefore(appNowFor(settings))) d = addDays(d, 1);
    return _tzDateTime(d);
  }

  /// Notification persistante « en haut du téléphone » (sans son ni vibration)
  /// montrant la tâche en cours, le temps restant et la suivante — de la
  /// première à la dernière tâche de la journée.
  Future<void> updateOngoingNotification() async {
    final plugin = _notifications;
    if (plugin == null || kIsWeb) return;
    try {
      if (!settings.notificationsEnabled || !settings.ongoingNotification) {
        await plugin.cancel(_ongoingId);
        return;
      }
      final now = appNowFor(settings);
      final today = DateTime(now.year, now.month, now.day);
      final evs = eventsOn(today).where((e) => !e.isTask && !e.done && e.startMinutes != null).toList()
        ..sort((a, b) => a.startMinutes!.compareTo(b.startMinutes!));
      if (evs.isEmpty) {
        await plugin.cancel(_ongoingId);
        return;
      }
      final nowMin = now.hour * 60 + now.minute;
      final first = evs.first.startMinutes!;
      final lastEnd = evs.last.endMinutes ?? (evs.last.startMinutes! + 60);
      if (nowMin < first || nowMin > lastEnd) {
        await plugin.cancel(_ongoingId);
        return;
      }
      final current = evs.where((e) => nowMin >= e.startMinutes! && nowMin < (e.endMinutes ?? e.startMinutes! + 60)).toList();
      final next = evs.where((e) => e.startMinutes! > nowMin).toList();
      final cur = current.isNotEmpty ? current.first : null;
      final nx = next.isNotEmpty ? next.first : null;
      final total = (lastEnd - first).clamp(1, 24 * 60);
      final elapsed = (nowMin - first).clamp(0, total);
      final remaining = total - elapsed;
      final title = cur != null ? '${T('Maintenant : ')}${T(cur.title)}${T(' jusqu’à ')}${_fmtTime(cur.endMinutes ?? cur.startMinutes! + 60)}' : T('Journée en cours');
      final body = '${cur != null ? '⏳ $remaining ${T('min restantes · ')}' : ''}${nx != null ? '${T('Prochaine : ')}${T(nx.title)}${T(' à ')}${_fmtTime(nx.startMinutes!)}' : T('Dernière tâche de la journée')}';
      // persistante, silencieuse, avec barre de progression de la journée
      await plugin.show(
        _ongoingId,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'en_cours', T('Tâche en cours'),
            channelDescription: T('Tâche en cours et suivante (persistante, silencieuse)'),
            ongoing: true,
            onlyAlertOnce: true,
            playSound: false,
            enableVibration: false,
            importance: Importance.low,
            priority: Priority.low,
            showProgress: true,
            maxProgress: total,
            progress: elapsed,
          ),
        ),
      );
    } catch (_) {
      // notification en cours indisponible : pas grave
    }
  }

  Future<void> _cancelReminder(String eventId) async {
    final plugin = _notifications;
    if (plugin == null || kIsWeb) return;
    try {
      await plugin.cancel(_notifId(eventId));
      await plugin.cancel((_notifId(eventId) ^ 0x2f2f2f2f) & 0x7fffffff); // notif « heure de départ »
    } catch (_) {}
  }

  /// Mémorise une couleur récemment choisie (max 10, sans doublon).
  Future<void> addRecentColor(int c) async {
    recentColors.remove(c);
    recentColors.insert(0, c);
    if (recentColors.length > 10) recentColors.removeLast();
    notifyListeners();
    await _save();
  }

  // ---------------------------------------------------------------- objectifs de semaine

  String weekGoalFor(DateTime weekStart) {
    final key = DateTime(weekStart.year, weekStart.month, weekStart.day).toIso8601String();
    return weekGoals[key] ?? '';
  }

  Future<void> setWeekGoal(DateTime weekStart, String text) async {
    final key = DateTime(weekStart.year, weekStart.month, weekStart.day).toIso8601String();
    if (text.trim().isEmpty) {
      weekGoals.remove(key);
    } else {
      weekGoals[key] = text.trim();
    }
    notifyListeners();
    await _save();
  }

  // ---------------------------------------------------------------- habitudes

  Future<void> addHabit(Habit h) async {
    habits.add(h);
    notifyListeners();
    await _save();
  }

  Future<void> removeHabit(String id) async {
    habits.removeWhere((h) => h.id == id);
    habitDone.remove(id);
    notifyListeners();
    await _save();
  }

  bool habitDoneOn(String id, DateTime day) =>
      (habitDone[id] ?? const []).contains(_dayKey(DateTime(day.year, day.month, day.day)));

  bool habitDoneToday(String id) => habitDoneOn(id, appNowFor(settings));

  Future<void> toggleHabitToday(String id) async {
    final key = _dayKey(appNowFor(settings));
    final list = List<String>.from(habitDone[id] ?? const []);
    if (list.contains(key)) {
      list.remove(key);
    } else {
      list.add(key);
      // plus de son joué à la coche d'habitude (bruits de gestes uniquement)
    }
    habitDone[id] = list;
    notifyListeners();
    await _save();
  }

  /// Série en cours (jours consécutifs, aujourd'hui inclus si fait, sinon hier).
  int habitStreak(String id) {
    final done = (habitDone[id] ?? const []).toSet();
    var streak = 0;
    var d = appNowFor(settings);
    if (!done.contains(_dayKey(d))) d = addDays(d, -1); // aujourd'hui pas encore cochée
    while (done.contains(_dayKey(d))) {
      streak++;
      d = addDays(d, -1);
    }
    return streak;
  }

  /// Record historique (plus longue série jamais atteinte).
  int habitRecord(String id) {
    final days = (habitDone[id] ?? const []).map((k) {
      final p = k.split('-');
      return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
    }).toList()
      ..sort();
    var best = 0, cur = 0;
    DateTime? prev;
    for (final d in days) {
      if (prev != null && d.difference(prev).inDays == 1) {
        cur++;
      } else {
        cur = 1;
      }
      if (cur > best) best = cur;
      prev = d;
    }
    return best;
  }

  // ------------------------------------------------------- objectifs chiffrés / catégorie

  Map<String, int> weekCatGoalsFor(DateTime weekStart) {
    final key = DateTime(weekStart.year, weekStart.month, weekStart.day).toIso8601String();
    return Map.of(weekCatGoals[key] ?? const {});
  }

  Future<void> setWeekCatGoal(DateTime weekStart, String categoryId, int targetMinutes) async {
    final key = DateTime(weekStart.year, weekStart.month, weekStart.day).toIso8601String();
    final m = Map<String, int>.of(weekCatGoals[key] ?? const {});
    if (targetMinutes <= 0) {
      m.remove(categoryId);
    } else {
      m[categoryId] = targetMinutes;
    }
    if (m.isEmpty) {
      weekCatGoals.remove(key);
    } else {
      weekCatGoals[key] = m;
    }
    notifyListeners();
    await _save();
  }

  // ---------------------------------------------------------------- backup JSON

  /// Sauvegarde complète (événements, notes, catégories, réglages, objectifs).
  String exportBackup() {
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'agenda_libre',
      'version': 1,
      'exportedAt': appNowFor(settings).toIso8601String(),
      'settings': settings.toJson(),
      'categories': categories.map((c) => c.toJson()).toList(),
      'events': events.map((e) => e.toJson()).toList(),
      'notes': notes.map((n) => n.toJson()).toList(),
      'weekGoals': weekGoals,
      'habits': habits.map((h) => h.toJson()).toList(),
      'habitDone': habitDone,
      'weekCatGoals': weekCatGoals,
    });
  }

  /// Restaure une sauvegarde JSON (remplace l'état courant).
  Future<bool> importBackup(String raw) async {
    try {
      await _ready; // attend la fin du chargement initial (évite d'être écrasé par lui)
      final j = jsonDecode(raw) as Map<String, dynamic>;
      settings = PlannerSettings.fromJson(j['settings'] as Map<String, dynamic>);
      categories
        ..clear()
        ..addAll((j['categories'] as List).map((e) => Category.fromJson(e as Map<String, dynamic>)));
      events
        ..clear()
        ..addAll((j['events'] as List).map((e) => PlannerEvent.fromJson(e as Map<String, dynamic>)));
      notes
        ..clear()
        ..addAll((j['notes'] as List).map((e) => NoteItem.fromJson(e as Map<String, dynamic>)));
      weekGoals
        ..clear()
        ..addAll((j['weekGoals'] as Map<String, dynamic>? ?? const {}).map((k, v) => MapEntry(k, v as String)));
      habits
        ..clear()
        ..addAll(((j['habits'] as List?) ?? const []).map((e) => Habit.fromJson(e as Map<String, dynamic>)));
      habitDone
        ..clear()
        ..addAll((j['habitDone'] as Map<String, dynamic>? ?? const {}).map(
              (k, v) => MapEntry(k, (v as List).map((e) => e as String).toList()),
            ));
      weekCatGoals
        ..clear()
        ..addAll((j['weekCatGoals'] as Map<String, dynamic>? ?? const {}).map(
              (k, v) => MapEntry(k, (v as Map<String, dynamic>).map((a, b) => MapEntry(a, (b as num).toInt()))),
            ));
      notifyListeners();
      await _save();
      return true;
    } catch (e) {
      // fichier illisible / JSON invalide : l'état actuel est conservé intact
      log.warn('importBackup : restauration refusée (fichier invalide ?)', e);
      return false;
    }
  }

  /// Import iCalendar : crée les événements dont l'UID n'existe pas déjà
  /// (pas de doublons). Renvoie le nombre d'événements importés.
  /// Importe un fichier iCalendar : **aucun plantage possible**, un bloc
  /// VEVENT mal formé est ignoré (logué) et l'import continue.
  /// Retourne le nombre d'événements réellement ajoutés.
  Future<int> importIcs(String content) async {
    var added = 0;
    try {
      final blocks = content.split('BEGIN:VEVENT');
      for (final b in blocks.skip(1)) {
        try {
          final end = b.indexOf('END:VEVENT');
          if (end < 0) continue;
          final body = b.substring(0, end);
          String? field(String name) {
            final m = RegExp('^$name[^:]*:(.*)\$', multiLine: true).firstMatch(body);
            return m?.group(1)?.trim();
          }
          final uid = field('UID');
          final summary = field('SUMMARY');
          final dtstart = field('DTSTART');
          if (uid == null || summary == null || dtstart == null) continue;
          final id = uid.replaceAll('@agenda-libre', '');
          if (events.any((e) => e.id == id)) continue; // déjà présent : pas de doublon
          // DTSTART:AAAAMMJJTHHMMSS
          final m = RegExp(r'(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})').firstMatch(dtstart);
          if (m == null) continue;
          final date = DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
          final minutes = int.parse(m.group(4)!) * 60 + int.parse(m.group(5)!);
          await addEvent(PlannerEvent(
            id: id,
            title: summary.replaceAll('\,', ',').replaceAll('\;', ';').replaceAll('\n', ' '),
            date: date,
            startMinutes: minutes,
          ));
          added++;
        } catch (e) {
          // bloc illisible : on saute, le reste du fichier est importé quand même
          log.warn('importIcs : bloc VEVENT ignoré', e);
        }
      }
    } catch (e, st) {
      log.error(T('importIcs a échoué'), e, st);
    }
    return added;
  }

  // ---------------------------------------------------------------- export ICS

  /// Export de tous les événements au format iCalendar (.ics).
  String exportIcs() {
    final buf = StringBuffer()
      ..writeln('BEGIN:VCALENDAR')
      ..writeln('VERSION:2.0')
      ..writeln('PRODID:-//AgendaLibre//FR');
    for (final e in events) {
      final dt = DateTime(e.date.year, e.date.month, e.date.day);
      buf
        ..writeln('BEGIN:VEVENT')
        ..writeln('UID:${e.id}@agenda-libre')
        ..writeln('DTSTART:${_icsDate(dt, e.startMinutes)}')
        ..writeln('SUMMARY:${_icsEscape(e.title)}')
        ..writeln('DESCRIPTION:${_icsEscape(e.note)}')
        ..writeln('END:VEVENT');
    }
    buf.writeln('END:VCALENDAR');
    return buf.toString();
  }

  static String _icsDate(DateTime d, int? minutes) {
    final m = minutes ?? 0;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}${two(d.month)}${two(d.day)}T${two(m ~/ 60)}${two(m % 60)}00';
  }

  static String _icsEscape(String s) => s.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,').replaceAll('\n', '\\n');

  static String _fmtTime(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  static tz.TZDateTime _tzDateTime(DateTime dt) => tz.TZDateTime.from(dt, tz.local);
// ---------------------------------------------------------------- menus de la semaine

/// Clé de stockage d'un jour : 'yyyy-mm-dd'.
String menuDayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Renvoie le menu d'un repas ('matin' | 'midi' | 'soir'), ou '' (RAS).
String menuOf(DateTime day, String slot) => weekMenus[menuDayKey(day)]?[slot] ?? '';

/// Enregistre le menu d'un repas ('' = RAS, on nettoie la case).
Future<void> setMenu(DateTime day, String slot, String text) async {
  try {
    final k = menuDayKey(day);
    final m = weekMenus.putIfAbsent(k, () => {});
    final t = text.trim();
    if (t.isEmpty) {
      m.remove(slot);
      if (m.isEmpty) weekMenus.remove(k);
    } else {
      m[slot] = t;
    }
    notifyListeners();
    await _save();
  } catch (_) {}
}

/// Vrai si toute la semaine [weekStart..+6] est vide (RAS partout).
bool weekHasNoMenus(DateTime weekStart) {
  for (var i = 0; i < 7; i++) {
    final m = weekMenus[menuDayKey(addDays(weekStart, i))];
    if (m != null && m.values.any((v) => v.trim().isNotEmpty)) return false;
  }
  return true;
}

// ---------------------------------------------------------------- recettes favorites

/// Recettes/produits favoris prédéfinis : « emoji|nom|course ».
List<String> defaultFavFoods() => [
      '🥗|Salade|entree',
      '🍲|Soupe|entree',
      '🍵|Potage|entree',
      '🍞|Pain|plat',
      '🥖|Baguette|plat',
      '🍝|Pâtes|plat',
      '🍛|Riz|plat',
      '🍚|Riz cantonais|plat',
      '🥩|Bœuf bourguignon|plat',
      '🍗|Poulet rôti|plat',
      '🐟|Poisson|plat',
      '🥘|Couscous|plat',
      '🧀|Fromage|plat',
      '🍦|Yaourt|dessert',
      '🍎|Pomme|dessert',
      '🍌|Banane|dessert',
      '🍫|Gâteau au chocolat|dessert',
      '🍰|Tarte|dessert',
      '🍨|Glace|dessert',
      '🍓|Fruit|dessert',
    ];

/// Devine le course (entree/plat/dessert) d'un aliment d'après son nom.
String guessCourse(String name) {
  final n = name.toLowerCase();
  final entrees = ['salade', 'soupe', 'potage', 'entrée', 'entree', 'crudité', 'crudite', 'velouté', 'veloute', 'bouillon', 'carpaccio', 'tartare', 'bruschetta', 'gaspacho'];
  final desserts = ['yaourt', 'fromage', 'fruit', 'pomme', 'banane', 'gâteau', 'gateau', 'tarte', 'glace', 'dessert', 'chocolat', 'bonbon', 'miel', 'compote', 'crème', 'creme', 'mousse', 'flan', 'île flottante', 'profiterole', 'macaron', 'pâtisserie', 'patisserie'];
  for (final k in entrees) {
    if (n.contains(k)) return 'entree';
  }
  for (final k in desserts) {
    if (n.contains(k)) return 'dessert';
  }
  return 'plat';
}

/// Ajoute un aliment favori (course deviné automatiquement). Retourne false si déjà présent.
Future<bool> addFavFood(String name, {String emoji = '🍽️'}) async {
  final n = name.trim();
  if (n.isEmpty) return false;
  final entry = '$emoji|$n|${guessCourse(n)}';
  if (favFoods.contains(entry)) return false;
  favFoods.add(entry);
  notifyListeners();
  await _save();
  return true;
}

Future<void> removeFavFood(String entry) async {
  favFoods.remove(entry);
  notifyListeners();
  await _save();
}

/// Découpe un texte de menu en 3 parties (entrée / plat / dessert) selon les séparateurs.
List<String> splitMenuCourses(String text) {
  final parts = text.split(RegExp(r'\s*[·/|,]\s*')).map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
  while (parts.length < 3) {
    parts.add('');
  }
  return parts.take(3).toList();
}

  // ---------------------------------------------------------------- factures / anniversaires / semaines types

  Future<void> addMisc(MiscItem item) async {
    misc.add(item);
    notifyListeners();
    await _save();
  }

  Future<void> toggleMiscDone(String id) async {
    final i = misc.indexWhere((m) => m.id == id);
    if (i >= 0) misc[i] = misc[i].copyWith(done: !misc[i].done);
    notifyListeners();
    await _save();
  }

  Future<void> removeMisc(String id) async {
    misc.removeWhere((m) => m.id == id);
    notifyListeners();
    await _save();
  }

  /// Fiche contact de l'invité : enregistre sa date de naissance et crée/met à jour
  /// l'anniversaire récurrent 🎂 (affiché chaque année à cette date, rappels hors tableau).
  Future<void> setInviteBirthday(String inviteName, DateTime birth) async {
    const id = 'anniv_invite';
    final item = MiscItem(id: id, title: '🎂 Anniversaire de $inviteName', kind: 'anniversaire', date: birth);
    final i = misc.indexWhere((m) => m.id == id);
    if (i >= 0) {
      misc[i] = item;
    } else {
      misc.add(item);
    }
    notifyListeners();
    await _save();
  }

  /// Supprime l'anniversaire auto de l'invité (si la date de naissance est retirée).
  Future<void> clearInviteBirthday() async {
    misc.removeWhere((m) => m.id == 'anniv_invite');
    notifyListeners();
    await _save();
  }

  /// « Mon anniversaire » : enregistré comme anniversaire 🎂 récurrent chaque année.
  Future<void> setMoiBirthday(String moiName, DateTime birth) async {
    const id = 'anniv_moi';
    final item = MiscItem(id: id, title: '🎂 Mon anniversaire (${moiName.isEmpty ? 'Moi' : moiName})', kind: 'anniversaire', date: birth);
    final i = misc.indexWhere((m) => m.id == id);
    if (i >= 0) {
      misc[i] = item;
    } else {
      misc.add(item);
    }
    notifyListeners();
    await _save();
  }

  /// Supprime « Mon anniversaire » (si la date de naissance est retirée).
  Future<void> clearMoiBirthday() async {
    misc.removeWhere((m) => m.id == 'anniv_moi');
    notifyListeners();
    await _save();
  }

  /// Anniversaires du jour (mois/jour == aujourd'hui) → pour le message « Joyeux anniversaire ».
  List<MiscItem> birthdaysToday() {
    final now = appNowFor(settings);
    return [
      for (final m in misc)
        if (m.kind == 'anniversaire' && m.date != null && m.date!.month == now.month && m.date!.day == now.day) m,
    ];
  }

  /// Enregistre la semaine [weekStart] comme semaine type [name].
  Future<void> saveWeekAsTemplate(String name, DateTime weekStart) async {
    final evs = <Map<String, dynamic>>[];
    for (var i = 0; i < 7; i++) {
      final d = addDays(weekStart, i);
      for (final e in eventsOn(d)) {
        evs.add(e.copyWith(date: d).toJson());
      }
    }
    weekTemplates[name.trim()] = evs;
    notifyListeners();
    await _save();
  }

  /// Applique la semaine type [name] sur la semaine de [weekStart] (événements copiés, ids régénérés).
  Future<int> applyWeekTemplate(String name, DateTime weekStart) async {
    final tpl = weekTemplates[name];
    if (tpl == null) return 0;
    var n = 0;
    for (final j in tpl) {
      try {
        final e = PlannerEvent.fromJson(j);
        final offset = e.date.difference(weekStart).inDays; // position relative dans la semaine modèle
        final target = addDays(weekStart, offset.clamp(0, 6));
        await addEvent(e.copyWith(id: 'e_${appNowFor(settings).microsecondsSinceEpoch}_$n', date: target));
        n++;
      } catch (_) {}
    }
    return n;
  }

  Future<void> deleteWeekTemplate(String name) async {
    weekTemplates.remove(name);
    notifyListeners();
    await _save();
  }

  Future<void> setMonthGoal(String monthKey, String text) async {
    if (text.trim().isEmpty) {
      monthGoals.remove(monthKey);
    } else {
      monthGoals[monthKey] = text.trim();
    }
    notifyListeners();
    await _save();
  }
}
