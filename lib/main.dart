import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';


import 'home_widget.dart';
import 'fun/fun_sheet.dart';
import 'fun/horoscope_service.dart';
import 'i18n.dart';
import 'models.dart';
import 'palette.dart';
import 'store.dart';
import 'sync/sync_service.dart';
import 'sync/realtime.dart';
import 'sync/share_service.dart';
import 'integrations/dev_sync.dart';
import 'ics/ics_intent.dart';
import 'views/day_view.dart';
import 'views/month_view.dart';
import 'views/notes_view.dart';
import 'views/search_view.dart';
import 'views/year_view.dart';
import 'views/settings_view.dart';
import 'views/event_editor.dart';
import 'views/lock_view.dart';
import 'views/panels.dart';
import 'views/inbox_panel.dart';
import 'views/menus_view.dart';
import 'views/week_view.dart';
import 'views/agenda_view.dart';
import 'views/tasks_sheet.dart';
import 'views/widgets.dart' show Pressable, ViewModeSwitch, flagFor;
import 'export.dart';
import 'log.dart';
import 'safe.dart';
import 'sounds.dart';

final _notifications = FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Gestion douce globale : aucune erreur n'affiche un écran de crash,
  // tout est logué et l'app continue de fonctionner.
  installGlobalErrorHandlers();
  // Indispensable : les noms de jours/mois en français (DateFormat 'fr').
  try {
    await initializeDateFormatting('fr', null);
    Intl.defaultLocale = 'fr';
  } catch (_) {
    Intl.defaultLocale = 'en';
  }
  store = PlannerStore(notifications: _notifications);
  await store.ready; // chargement initial terminé avant toute interaction
  // Les notifications sont un plus, pas un requis : un échec ne bloque pas le démarrage.
  await Safe.runAsync('initNotifications', () => store.initNotifications());
  // Sync multi-appareils (optionnelle, désactivée par défaut) : état local chargé,
  // puis chaque modification du store est notée pour une auto-sync différée.
  await Safe.runAsync('sync.load', () => SyncService.instance.load());
  gLocale = store.settings.locale; // langue active pour T() (littéraux traduits à la volée)
  store.addListener(() => SyncService.instance.noteLocalChange());
  // Sync LIVE : un changement poussé par un autre appareil retélécharge l'état
  // (debounced dans RealtimeService ; syncNow fait le last-write-wins).
  RealtimeService.instance.onRemoteChange = () => Safe.runAsync('sync.live', () => SyncService.instance.syncNow(
        exportState: () => store.exportBackup(),
        importState: (raw) => store.importBackup(raw),
      ));
  // Édition collaborative live : un planning partagé rejoint a changé → on re-pull ce proprio
  // (fusion latest-wins par modifiedAt dans applySharedEvents).
  RealtimeService.instance.onRemoteEvent = (userId) {
    final own = SyncService.instance.uid ?? '';
    if (userId.isEmpty || userId == own) return; // mon propre état = géré par onRemoteChange
    Safe.runAsync('share.live', () async {
      await ShareService.instance.pullShared(
        onlyOwnerId: userId,
        onEvents: (o, evs) => store.applySharedEvents(o, evs),
      );
    }, quiet: true);
  };
  // pré-remplit le cache des propriétaires rejoints pour le filtre realtime
  Safe.runAsync('share.owners', () => ShareService.instance.sharedOwners(), quiet: true);
  // Auto-cochage : un ticket GitHub/Linear passé « done » coche le bloc Kdenza
  // (poll 5 min, seulement si un token dev est configuré).
  await Safe.runAsync('devsync.start', () => DevSyncService.instance.start(store));
  // Invitations .ics reçues depuis Gmail/Outlook/Mail (« Ouvrir avec Kdenza »)
  await Safe.runAsync('icsIntent.init', () => initIcsSharing());
  // Callback « son en échec » : on logue seulement, aucun message intrusif —
  // un son qui ne joue pas ne doit jamais bloquer ni inquiéter l'utilisateur.
  SoundService.instance.onError = (name, e) => log.warn('son "$name${T('" non joué')}', e);
  SoundService.instance.onPlayed = (name) => log.debug('${T('son joué : ')}$name');
  // Widget d'écran d'accueil Android : rafraîchi à chaque changement du store
  // (activable/désactivable dans les réglages). Le widget ne doit jamais
  // faire planter l'app.
  store.addListener(() {
    Safe.run('updateHomeWidget', () {
      if (store.settings.widgetEnabled) updateHomeWidget();
    }, quiet: true);
  });
  // Rafraîchissement périodique du widget (toutes les 15 min) pour que l'heure
  // « maintenant » et les 3 prochains blocs restent à jour même app fermée.
  Timer.periodic(const Duration(minutes: 15), (_) {
    Safe.run('updateHomeWidget.periodic', () {
      if (store.settings.widgetEnabled) updateHomeWidget();
    }, quiet: true);
  });
  // Sync live des calendriers externes (.ics) : une fois au démarrage (après le
  // chargement), puis toutes les 15 min si l'auto-sync est activée dans les options.
  Future<void> syncExtCalendars() async {
    if (!store.settings.extSyncAuto) return;
    if (store.settings.externalCalendars.isEmpty) return;
    await Safe.runAsync('extSync', () async {
      await store.syncExternalCalendars();
      await store.syncCalDAVCalendars();
    }, quiet: true);
  }
  store.ready.then((_) => syncExtCalendars());
  Timer.periodic(const Duration(minutes: 15), (_) => syncExtCalendars());
  // Auto-scheduling continu : au démarrage puis toutes les 15 min (no-op si désactivé)
  Future<void> autoSched() async {
    await Safe.runAsync('autoSchedule', () => store.autoScheduleTick(), quiet: true);
  }
  store.ready.then((_) => autoSched());
  Timer.periodic(const Duration(minutes: 15), (_) => autoSched());
  // Sauvegarde garantie à la fermeture / mise en arrière-plan de l'app :
  // le debounce d'écriture du store est vidé proprement (pas de perte de données).
  WidgetsBinding.instance.addObserver(_StoreFlusher());
  runApp(const AgendaLibreApp());
}

/// Observateur de cycle de vie : vide le debounce de sauvegarde du store
/// quand l'app passe en arrière-plan ou est fermée.
class _StoreFlusher extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      Safe.runAsync('store.flush', () => store.flush());
    }
  }
}

class AgendaLibreApp extends StatelessWidget {
  const AgendaLibreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.settings;
        // thème nommé (thème néon sombre, Jour, Océan…) ou « perso » (couleurs manuelles)
        final th = resolveTheme(s.appTheme, darkMode: s.darkMode, pageColor: s.pageColor, accentColor: s.accentColor);
        final dark = th.dark;
        final page = Color(th.page);
        final accent = Color(th.accent);
        return MaterialApp(
          title: T('Kdenza'),
          debugShowCheckedModeBanner: false,
          // transition animée douce quand on change de thème (effet premium)
          themeAnimationDuration: const Duration(milliseconds: 350),
          themeAnimationCurve: Curves.easeInOut,
          // RGAA : on autorise le grossissement de texte du système
          // (accessibilité), mais on le plafonne pour éviter de casser la grille.
          builder: (context, child) {
            // on garde le grossissement système mais on le plafonne à 1.6
            final ts = MediaQuery.textScalerOf(context);
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: ts.scale(1.0) > 1.6 ? const TextScaler.linear(1.6) : ts,
              ),
              child: child!,
            );
          },
          theme: ThemeData(
            useMaterial3: true,
            brightness: dark ? Brightness.dark : Brightness.light,
            scaffoldBackgroundColor: page,
            colorScheme: ColorScheme.fromSeed(
              seedColor: accent,
              brightness: dark ? Brightness.dark : Brightness.light,
              surface: page,
            ),
            fontFamily: s.fontFamily.isEmpty ? null : s.fontFamily,
            textTheme: TextTheme(
              bodyMedium: TextStyle(fontSize: 14 * s.fontScale),
              bodyLarge: TextStyle(fontSize: 16 * s.fontScale),
              titleMedium: TextStyle(fontSize: 15 * s.fontScale, fontWeight: FontWeight.w600),
              titleLarge: TextStyle(fontSize: 20 * s.fontScale, fontWeight: FontWeight.bold),
            ),
            cardTheme: CardThemeData(
              // thème Jour clair : cartes blanches légèrement translucides avec ombre douce ;
              // thème sombre : carte relevée avec ombre noire profonde (effet premium)
              color: dark ? const Color(0xFF14141A) : Colors.white.withValues(alpha: 0.85),
              elevation: dark ? 4 : 1,
              shadowColor: dark ? Colors.black.withValues(alpha: 0.55) : Colors.black.withValues(alpha: 0.08),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            checkboxTheme: CheckboxThemeData(
              fillColor: WidgetStateProperty.all(accent),
            ),
            // ripple de tap visible partout (accent du thème) : tout bouton
            // « répond » visuellement au clic, en plus du son
            splashColor: accent.withValues(alpha: 0.18),
            highlightColor: accent.withValues(alpha: 0.12),
            // switch ON bien visible : piste + pouce de la couleur du thème
            switchTheme: SwitchThemeData(
              trackColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected) ? accent.withValues(alpha: 0.55) : null,
              ),
              thumbColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected) ? accent : null,
              ),
            ),
            appBarTheme: AppBarTheme(
              backgroundColor: page,
              foregroundColor: dark ? Colors.white : const Color(0xFF2B2B2B),
              elevation: 0,
            ),
            // thème sombre « néon » : icônes violettes sur fond noir
            iconTheme: IconThemeData(color: dark ? accent : null),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                foregroundColor: accent,
                side: BorderSide(color: accent.withValues(alpha: dark ? 0.9 : 0.6)),
              ),
            ),
          ),
          // PAS de const ici : le sous-arbre doit se reconstruire quand le store change
          // clic sonore global : tout appui dans l'app joue un « clic »
          // (l'anti-double de SoundService évite les sons en double)
          home: LockGate(
            child: Listener(
              onPointerDown: (_) => SoundService.instance.playUi('click'),
              child: HomeShell(),
            ),
          ),
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  DateTime _focusedDay = appNow();
  DateTime _focusedMonth = DateTime(appNow().year, appNow().month, 1);
  DateTime? _agendaMonth; // mois ciblé dans la vue Agenda classique (clic mini-calendrier de l'année)
  bool _inboxOpen = false; // panneau latéral « boîte de réception »
  /// Fil d'Ariane : historique des vues visitées (max 6) — permet de savoir
  /// où l'on est et de revenir en arrière en touchant une étape.
  final List<int> _trail = [0];
  // clé du Scaffold : permet d'ouvrir le tiroir depuis le State (Scaffold.of(context)
  // échouerait ici car le context du State est AU-DESSUS du Scaffold qu'il construit)
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  /// Navigation centralisée.
  /// - simple changement d'AFFICHAGE (menu des vues, raccourcis clavier) :
  ///   [drill] = false → le fil d'Ariane est remis à zéro sur cette vue
  ///   (changer d'affichage n'est PAS une navigation, on ne l'enregistre pas).
  /// - vraie navigation (drill-down : ouvrir un jour depuis la semaine,
  ///   un mois depuis l'année…) : [drill] = true → on empile dans le fil
  ///   (ex. « Semaine › Jour », « Année › Agenda »), max 6 étapes.
  /// Switch 2 positions : 0 = Time Blocking (semaine blocs), 1 = Calendrier (agenda).
  void _setViewMode(int m) {
    // Pattern 4 blocs via Safe.run : try / catch typé / catch général / finally.
    // Toute erreur est loguée (log.error avec stack) + SnackBar discret,
    // et ne bloque JAMAIS le reste de l'app. Un log.info trace chaque bascule.
    Safe.run('switch de style (Time Blocking ⇄ Calendrier)', () {
      log.info('switch de style demandé: mode=$m (calendarMode=${store.settings.calendarMode})');
      final s = store.settings;
      SoundService.instance.playUi('toggle');
      if (m == 1) {
        // Calendrier (vue agenda classique)
        store.updateSettings(s.copyWith(calendarMode: true));
        _goTo(1);
      } else {
        // Time Blocking (grille de blocs)
        store.updateSettings(s.copyWith(calendarMode: false, weekBlockMode: true));
        _goTo(0);
      }
      log.info('switch de style appliqué: mode=$m OK');
    }, context: context);
  }

  void _goTo(int i, {DateTime? day, DateTime? month, DateTime? agendaMonth, bool drill = false}) {
    setState(() {
      if (day != null) _focusedDay = day;
      if (month != null) _focusedMonth = DateTime(month.year, month.month, 1);
      if (agendaMonth != null) _agendaMonth = agendaMonth;
      _index = i;
      if (drill) {
        if (_trail.isEmpty || _trail.last != i) {
          _trail.add(i);
          if (_trail.length > 6) _trail.removeAt(0);
        }
      } else {
        _trail
          ..clear()
          ..add(i);
      }
    });
  }

  /// Bouton « ‹ Retour » du fil d'Ariane : dépile la dernière étape de navigation.
  void _goBack() {
    if (_trail.length <= 1) return;
    setState(() {
      _trail.removeLast();
      _index = _trail.last;
    });
  }

  /// Tap sur une étape ancêtre du fil d'Ariane : on y retourne en tronquant le fil.
  void _goToAncestor(int i) {
    if (!_trail.contains(i)) return;
    setState(() {
      _trail.removeRange(_trail.indexOf(i) + 1, _trail.length);
      _index = i;
    });
  }

  /// Bascule la boîte de réception : panneau latéral fixe sur grand écran,
  /// tiroir (endDrawer) sur écran étroit (téléphone).
  void _toggleInbox() {
    final wide = MediaQuery.of(context).size.width >= 860;
    setState(() => _inboxOpen = !_inboxOpen);
    if (!wide && _inboxOpen) _scaffoldKey.currentState?.openEndDrawer();
  }

  void _goToDay(DateTime d) {
    _goTo(2, day: d, drill: true); // onglet Jour = drill-down (empilé dans le fil d’Ariane)
  }

  /// Libellés des 7 vues — partagés par le menu « Visualisation » et le fil d'Ariane.
  List<String> _viewLabels(String loc) => [
        t('tabWeek', loc),
        T('Agenda'),
        t('tabDay', loc),
        T('Calendrier'),
        t('tabYear', loc),
        t('tabNotes', loc),
        t('tabSearch', loc),
      ];

  static const List<IconData> _viewIcons = [
    Icons.view_week,
    Icons.view_agenda_outlined,
    Icons.today,
    Icons.calendar_month,
    Icons.grid_view,
    Icons.sticky_note_2,
    Icons.search,
  ];

  @override
  void initState() {
    super.initState();
    // 🎂 « Joyeux anniversaire » si c'est aujourd'hui l'anniversaire de « Moi » ou de l'invité
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final today = store.birthdaysToday();
      if (today.isEmpty) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title:  Text(T('🎂 Joyeux anniversaire !')),
          content: Text(today.map((m) => miscTitleLoc(m).replaceFirst('🎂 ', '')).join('\n')),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child:  Text(T('Merci ! 🎉')))],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = store.settings;
    final pages = <Widget>[
      // style calendrier activé → la vue « Semaine » devient aussi l'agenda classique
      s.calendarMode
          ? AgendaView(onOpenDay: _goToDay, initialMonth: _agendaMonth)
          : WeekView(onOpenDay: _goToDay), // le switch Time Blocking ⇄ Calendrier est dans la barre du haut
      AgendaView(onOpenDay: _goToDay, initialMonth: _agendaMonth), // agenda classique (switchable avec le time-blocking)
      DayView(focusedDay: _focusedDay, onDayChanged: (d) => setState(() => _focusedDay = d)),
      MonthView(
        initialMonth: _focusedMonth,
        onMonthChanged: (m) => _focusedMonth = DateTime(m.year, m.month, 1),
        onOpenDay: _goToDay,
      ),
      // Année juste après Mois ; clic sur un mini-mois → ouvre l'agenda classique (style calendrier) sur ce mois
      YearView(onOpenDay: _goToDay, onOpenMonth: (m) => _goTo(1, agendaMonth: m, drill: true)),
      // PAS de const ici : une instance const identique n'est jamais reconstruite
      // par Flutter → la page resterait dans la langue affichée au premier build.
      NotesView(),
      SearchView(),
    ];
    final th = resolveTheme(s.appTheme, darkMode: s.darkMode, pageColor: s.pageColor, accentColor: s.accentColor);
    final accent = Color(th.accent);
    final page = Color(th.page); // couleur de fond (pour les dégradés)
    // Bouton « néon » : contour violet + fond transparent + effet premium
    // à l'appui (léger scale + halo lumineux) via [Pressable].
    // Boîte de taille FIXE 44×44 centrée pour que TOUS les boutons de la
    // barre aient exactement la même taille visuelle (drapeau FR compris)
    // ET une cible tactile conforme RGAA/Android (≥ 44 px).
    Widget neon(Widget child) {
      final box = SizedBox(
        width: 44,
        height: 44,
        child: Center(child: child),
      );
      return th.neon
          ? Pressable(
              glowColor: accent,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accent.withValues(alpha: 0.85), width: 1.2),
                  color: accent.withValues(alpha: 0.08), // transparent : le fond noir transparaît
                ),
                child: box,
              ),
            )
          : box;
    }
    // Bouton retour Android : on ferme d'abord l'inbox, puis on remonte le
    // fil d'Ariane ; sinon on laisse le comportement par défaut (quitter).
    return PopScope(
      canPop: _trail.length <= 1 && !_inboxOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_inboxOpen) {
          _toggleInbox();
        } else if (_trail.length > 1) {
          _goBack();
        }
      },
      child: Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        // ombre portée légère sous la barre en mode sombre (profondeur premium)
        elevation: th.dark ? 2 : 0,
        shadowColor: Colors.black.withValues(alpha: 0.4),
        // plus de tuile à gauche : le wordmark « Kdenza » dans le titre suffit
        // (évite le logo rogné en petit à côté du wordmark)
        leadingWidth: 8,
        titleSpacing: 8,
        // le logo contient déjà le nom « Kdenza » : on affiche seulement le
        // wordmark (pas de texte en double) + slogan, le tout dans un encadré
        // de la couleur d'accent du thème (effet « uni », façon néon).
        // HAUTEUR FIXE 44 px = même hauteur que les boutons de l'appbar
        // (boîtes néon 44×44) : l'encadré est aligné avec tous les autres.
        title: GestureDetector(
          // APPUI LONG sur le logo = raccourci original vers le mode fun ✨
          onLongPress: () => showFunSheet(context),
          child: Container(
          key: const ValueKey('brand_box'),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: th.dark ? 0.85 : 0.6), width: 1.2),
            color: accent.withValues(alpha: th.dark ? 0.10 : 0.06),
          ),
          child: LayoutBuilder(
            builder: (ctx, c) {
              // largeur intérieure de l'encart (padding horizontal 8 de chaque côté)
              final innerW = (c.maxWidth - 16).clamp(30.0, double.infinity);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // wordmark ENTIER : FittedBox.scaleDown réduit l'image pour
                  // qu'elle tienne dans la largeur de l'encart — plus jamais
                  // de « K » ou de « a » rogné (le PNG fait 1255×55, très large)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: innerW, maxHeight: 22),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Image.asset(
                        th.dark ? 'assets/branding/kdenza_wordmark_dark.png' : 'assets/branding/kdenza_wordmark_light.png',
                        key: const ValueKey('brand_wordmark'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  // slogan sur deux lignes, assez petit pour loger dans l'encart
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: innerW),
                    child:  Text(T('Planifier, organiser,\nmaîtriser son temps'),
                      style: TextStyle(fontSize: 6.5, height: 1.15, fontWeight: FontWeight.w500, letterSpacing: 0.2),
                      maxLines: 2,
                      softWrap: true,
                    ),
                  ),
                ],
              );
            },
          ),
          ),
        ),
        // appbar en dégradé subtil (thèmes sombres) : le haut est très légèrement éclairci
        flexibleSpace: th.dark
            ? Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      HSLColor.fromColor(page).withLightness((HSLColor.fromColor(page).lightness + 0.045).clamp(0, 1)).toColor(),
                      page,
                    ],
                  ),
                ),
              )
            : null,
        // contour « néon » en dégradé sous la barre en mode sombre (s'estompe sur les côtés)
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.5),
          child: Container(
            height: 1.5,
            decoration: BoxDecoration(
              gradient: th.dark
                  ? LinearGradient(colors: [
                      accent.withValues(alpha: 0),
                      accent.withValues(alpha: 0.8),
                      accent.withValues(alpha: 0),
                    ])
                  : const LinearGradient(colors: [Colors.transparent, Colors.transparent]),
            ),
          ),
        ),
        // chaque bouton est enveloppé dans le « néon » violet si le thème l'exige
        actions: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(mainAxisSize: MainAxisSize.min, children: [for (final a in <Widget>[
          // pastille lune du jour : raccourci discret vers le mode fun (visible si horoscope ON)
          if (s.funHoroscope)
            IconButton(
              key: const ValueKey('fun_moon'),
              tooltip: '${T('Horoscope du jour 🔮')} — ${T('phase de lune')} : ${HoroscopeService.moonPhaseName(HoroscopeService.moonPhase(appNow()))}',
              icon: const Text('🌙', style: TextStyle(fontSize: 20)),
              onPressed: () => showFunSheet(context),
            ),

          // ===== VISUALISATION : regroupe les 3 anciennes rubriques =====
          // (vue de l'agenda + zoom jours + focus) sous un même bouton parlant.
          PopupMenuButton<String>(
            tooltip: T('Visualisation — vue de l’agenda, zoom sur les jours, focus'),
            icon: const Icon(Icons.dashboard_customize_rounded), // logo très parlant : tableau de bord personnalisable
            onSelected: (v) => Safe.run('menu visualisation', () {
              if (v.startsWith('view:')) {
                final i = int.parse(v.substring(5));
                _goTo(i); // met à jour la page + le fil d'Ariane
                // la vue « Semaine » = style Time Blocking, la vue « Agenda » = style Calendrier
                if (i == 0 && s.calendarMode) store.updateSettings(s.copyWith(calendarMode: false));
                if (i == 1 && !s.calendarMode) store.updateSettings(s.copyWith(calendarMode: true));
              } else if (v.startsWith('span:')) {
                store.updateSettings(store.settings.copyWith(daySpan: int.parse(v.substring(5))));
              } else if (v == 'focus:now') {
                showNowSheet(context);
              } else if (v == 'focus:week') {
                showFocusSheet(context, month: false);
              } else if (v == 'focus:month') {
                showFocusSheet(context, month: true);
              } else if (v == 'focus:timer') {
                showFocusTimerSheet(context);
              }
            }, context: context),
            itemBuilder: (_) {
              final loc = s.locale;
              final labels = _viewLabels(loc);
              PopupMenuItem<String> header(String txt) => PopupMenuItem<String>(
                    enabled: false,
                    child: Text(txt, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: accent, letterSpacing: 0.8)),
                  );
              // item « focus » à deux lignes : titre + sous-titre explicatif
              PopupMenuItem<String> focusItem(String value, IconData icon, String title, String sub) {
                return PopupMenuItem<String>(
                  value: value,
                  child: Row(children: [
                    Icon(icon, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(sub, style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
                      ],
                    )),
                  ]),
                );
              }
              return [
                // --- rubrique 1 : la vue (Semaine / Jour / Calendrier / Année / Notes / Recherche)
                // NB : le switch Time Blocking ⇄ Calendrier est dans les OPTIONS (roue crantée),
                // rubrique « STYLE D'AFFICHAGE » — un seul système de sélection.
                header(T('VUE')),
                for (var i = 0; i < 7; i++)
                  if (i != 1) // « Agenda » = redondant avec le switch Time Blocking ⇄ Calendrier
                  PopupMenuItem<String>(
                    key: ValueKey('view_$i'), // clé stable pour les tests (évite les ambiguïtés de texte)
                    value: 'view:$i',
                    child: Row(children: [
                      Icon(_viewIcons[i], size: 20, color: _index == i ? accent : null),
                      const SizedBox(width: 10),
                      Expanded(child: Text(labels[i], style: TextStyle(fontWeight: _index == i ? FontWeight.bold : FontWeight.normal, color: _index == i ? accent : null))),
                      if (_index == i) ...[const Spacer(), Icon(Icons.check, size: 18, color: accent)],
                    ]),
                  ),
                const PopupMenuDivider(),
                // --- rubrique 3 : combien de jours dans la vue Semaine
                header(T('JOURS AFFICHÉS (vue Semaine)')),
                // libellés dynamiques : ils suivent le 1er jour de semaine choisi dans les réglages
                for (final span in [7, 5, 3, 2, 1])
                  PopupMenuItem<String>(
                    value: 'span:$span',
                    child: Row(children: [
                      if (store.settings.daySpan == span) Icon(Icons.check, size: 18, color: accent) else const SizedBox(width: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(spanLabel(span, s.startOfWeek))),
                    ]),
                  ),
                const PopupMenuDivider(),
                // --- rubrique 4 : focus — chaque item a un sous-titre pour dire À QUOI il sert
                header(T('FOCUS')),
                focusItem('focus:now', Icons.wb_sunny_outlined, T('☀️ Maintenant'), T('prochain créneau libre + charge du jour')),
                focusItem('focus:week', Icons.insights_outlined, t('menuFocusWeek', loc), T('à faire vs planifié sur la semaine')),
                focusItem('focus:month', Icons.bar_chart_outlined, t('menuFocusMonth', loc), T('bilan du mois en cours')),
                focusItem('focus:timer', Icons.timer_outlined, T('⏱ Minuteur'), T('compte à rebours pour rester concentré')),
              ];
            },
          ),
          // cloche = rappels
          IconButton(
            tooltip: t('remindersTitle', s.locale),
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: () => Safe.run('rappels', () => showRemindersSheet(context), context: context),
          ),
          // 🍽️ menus de la semaine (Matin / Midi / Soir, façon planner visuel thème néon sombre)
          IconButton(
            tooltip: T('Menus de la semaine (Matin · Midi · Soir)'),
            icon: const Icon(Icons.restaurant_menu),
            onPressed: () => Safe.run('menus', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MenusView(
                  onClose: () => Navigator.of(context).pop(),
                  onShowYear: () {
                    Navigator.of(context).pop();
                    _goTo(4); // vue Année (index 4)
                  },
                ))), context: context),
          ),
          // boîte de réception (inbox façon les planners modernes)
          IconButton(
            tooltip: T('Boîte de réception : ajoutez ici, glissez sur l’agenda ensuite'),
            icon: Badge(
              isLabelVisible: store.inbox.isNotEmpty,
              label: Text('${store.inbox.length}', style: const TextStyle(fontSize: 9)),
              child: const Icon(Icons.inbox_outlined),
            ),
            onPressed: () => Safe.run('inbox', _toggleInbox, context: context),
          ),
          // drapeau de langue, décalé à droite juste avant le bouton d'options ⋮
          // (réglage ponctuel, peu utilisé au quotidien)
          IconButton(
            key: const ValueKey('lang_button'),
            tooltip: T('Langue'),
            // bascule FR ↔ EN (d'autres langues s'ajoutent dans lib/i18n.dart)
            onPressed: () {
              // cycle dans supportedLocales : fr → en → langue suivante → … → fr
              final codes = supportedLocales.keys.toList();
              final next = codes[(codes.indexOf(s.locale) + 1) % codes.length];
              // setState indispensable : sans lui, le scaffold (et les pages const
              // de l'IndexedStack) ne se reconstruisent pas dans la nouvelle langue.
              setState(() {
                store.updateSettings(s.copyWith(locale: next));
                gLocale = next; // T() lit cette variable globale
              });
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(t('soundLangNote', next)),
                duration: const Duration(seconds: 2),
              ));
            },
            // drapeau : même taille visuelle que les icônes (22) grâce à la boîte 44×44 de neon()
            icon: flagFor(s.locale, size: 19),
          ),
          PopupMenuButton<String>(
            tooltip: T('Options (réglages, export, statistiques, tâches, rappels…)'),
            icon: const Icon(Icons.settings), // roue crantée = parlant : ce sont les options
            onSelected: (v) async {
              final now = appNow();
              try {
                switch (v) {
                  case 'sheet0':
                  case 'sheet1':
                  case 'sheet2':
                  case 'sheet3':
                  case 'sheet4':
                  case 'sheet5':
                  case 'sheet6':
                    showTasksSheet(context, startOfWeekFor(now, store.settings.startOfWeek), _goToDay,
                        initialTab: int.parse(v.substring(5)));
                    break;
                  case 'png':
                    final f = await exportWeekPng(weekBoundaryKey, now);
                    log.info('export PNG: ${f.path}');
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('Image exportée ✓'))));
                    break;
                  case 'pdf':
                    final f = await exportWeekPdf(now);
                    log.info('export PDF: ${f.path}');
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(T('PDF exporté ✓'))));
                    break;
                  case 'stats': showStatsSheet(context); break;
                  case 'fun': showFunSheet(context); break;
                  case 'lock':
                    if (store.settings.appLockPin != null) {
                      store.requestLock();
                    } else if (context.mounted) {
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsView()));
                    }
                    break;
                  case 'resetWeek': await confirmResetWeek(context, startOfWeekFor(now, store.settings.startOfWeek)); break;
                  case 'resetAll': await confirmResetAll(context); break;
                  case 'settings':
                    if (context.mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsView()));
                    break;
                }
              } catch (e, st) {
                // détail + stack en console, message générique et non bloquant pour l'utilisateur
                log.error('menu ⋮ (action « $v »)', e, st);
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar( SnackBar(content: Text(T('Une erreur est survenue — le reste de l’app fonctionne'))));
              } finally {
                // point d'ancrage du pattern 4 blocs : rien à nettoyer ici,
                // mais le finally garantit qu'un cleanup futur trouve sa place.
              }
            },
            itemBuilder: (_) {
              final loc = s.locale;
              return [
                // --- rubrique 1 : STYLE D'AFFICHAGE (titre du switch) — Time Blocking ⇄ Calendrier
                // item désactivé : le switch gère ses propres taps et ne ferme pas le menu
                PopupMenuItem<String>(
                  enabled: false,
                  value: 'style:switch',
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(T('STYLE D’AFFICHAGE'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: accent, letterSpacing: 0.8)),
                      const SizedBox(height: 2),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        // ListenableBuilder : le contenu du menu popup n'est PAS reconstruit
                        // quand le store change -> sans ça, le switch gardait l'ancienne valeur
                        // (page changée mais bouton figé). Ici il suit le réglage en direct.
                        // stretch: true -> le toggle occupe toute la largeur du menu.
                        // mode par défaut = Time Blocking (gauche) tant que calendarMode est faux.
                        child: ListenableBuilder(
                          listenable: store,
                          builder: (_, __) => ViewModeSwitch(
                            mode: store.settings.calendarMode ? 1 : 0,
                            onMode: _setViewMode,
                            stretch: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                // --- rubrique 2 : panneau tâches (répartition, tâches, objectifs, factures, anniversaires, semaines types, rappels)
                PopupMenuItem(value: 'sheet0', child: Text('📊 ${T('RÉPARTITION DU TEMPS')}')),
                PopupMenuItem(value: 'sheet1', child: Text('✅ ${T('TÂCHES')}')),
                PopupMenuItem(value: 'sheet2', child: Text('🎯 ${T('OBJECTIFS & ROUTINES')}')),
                PopupMenuItem(value: 'sheet3', child: Text('🧾 ${T('Factures')}')),
                PopupMenuItem(value: 'sheet4', child: Text('🎂 ${T('Anniversaires')}')),
                PopupMenuItem(value: 'sheet5', child: Text('🗓️ ${T('Semaines types')}')),
                PopupMenuItem(value: 'sheet6', child: Text('🔔 ${t('remindersTitle', loc)}')),
                const PopupMenuDivider(),
                // NB : « Recherche » et « Calendrier (mois) » sont déjà dans le menu Visualisation (pas de doublon ici)
                const PopupMenuDivider(),
                PopupMenuItem(value: 'png', child: Text('🖼 ${t('menuExportPng', loc)}')),
                PopupMenuItem(value: 'pdf', child: Text('📄 ${t('menuExportPdf', loc)}')),
                const PopupMenuDivider(),
                PopupMenuItem(value: 'stats', child: Text('📊 ${t('menuStats', loc)}')),
                PopupMenuItem(value: 'fun', child: Text('✨ ${T('✨ Mode fun')}')),
                PopupMenuItem(value: 'lock', child: Text('🔒 ${t('menuLock', loc)}')),
                const PopupMenuDivider(),
                PopupMenuItem(value: 'resetWeek', child: Text('♻️ ${t('menuResetWeek', loc)}')),
                PopupMenuItem(value: 'resetAll', child: Text('⚠️ ${t('menuResetAll', loc)}')),
                const PopupMenuDivider(),
                PopupMenuItem(value: 'settings', child: Text('⚙️ ${t('menuSettings', loc)}')),
              ];
            },
          ),
        ]) neon(a)]),
          ),
        ],
      ),
      body: Column(
        children: [
          // fil d'Ariane CONTEXTUEL : visible UNIQUEMENT en navigation profonde
          // (drill-down, ex. « Semaine › Jour ») avec bouton ‹ retour.
          // À la racine (un seul niveau), il est masqué : la grille garde toute la
          // hauteur. Un simple changement d'affichage n'y est jamais enregistré.
          if (_trail.length > 1)
            _BreadcrumbBar(
              key: const ValueKey('breadcrumb'),
              trail: _trail,
              current: _index,
              labels: _viewLabels(s.locale),
              icons: _viewIcons,
              accent: accent,
              dark: th.dark,
              onTapAncestor: _goToAncestor,
              onBack: _goBack,
            ),
          Expanded(
            child: Stack(
        children: [
          // fond en dégradé vertical subtil sur les thèmes sombres (effet premium) ;
          // les thèmes clairs restent plats pour la lisibilité
          if (th.dark)
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    HSLColor.fromColor(page).withLightness((HSLColor.fromColor(page).lightness + 0.035).clamp(0, 1)).toColor(),
                    page,
                    HSLColor.fromColor(page).withLightness((HSLColor.fromColor(page).lightness - 0.02).clamp(0, 1)).toColor(),
                  ],
                ),
              ),
            ),
          LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 860;
          return Row(
            children: [
              Expanded(
                child: CallbackShortcuts(
                  bindings: <ShortcutActivator, VoidCallback>{
                    // raccourcis clavier (desktop / tablette clavier)
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyN): () =>
                        showEventEditor(context, store, initialDay: _focusedDay, onOpenDay: _goToDay),
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyF): () => _goTo(6), // Recherche
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.comma): () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const SettingsView()),
                        ),
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit1): () => _goTo(0), // Semaine
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit2): () => _goTo(1), // Agenda classique
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit3): () => _goTo(2), // Jour
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit4): () => _goTo(3), // Calendrier
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit5): () => _goTo(4), // Année
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit6): () => _goTo(5), // Notes
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit7): () => _goTo(6), // Recherche
                    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyI): () => _toggleInbox(), // Ctrl+I = inbox
                    LogicalKeySet(LogicalKeyboardKey.arrowLeft): () => setState(() {
                          _focusedDay = addDays(_focusedDay, -1);
                          if (_index == 0) _goTo(1);
                        }),
                    LogicalKeySet(LogicalKeyboardKey.arrowRight): () => setState(() {
                          _focusedDay = addDays(_focusedDay, 1);
                          if (_index == 0) _goTo(1);
                        }),
                  },
                  child: IndexedStack(index: _index, children: pages),
                ),
              ),
              // grand écran : panneau latéral rétractable fixe à droite
              if (wide && _inboxOpen)
                InboxPanel(onClose: () => setState(() => _inboxOpen = false)),
            ],
          );
        },
          ),
        ],
            ),
          ),
        ],
      ),
      // écran étroit (téléphone) : la même boîte de réception s'ouvre en tiroir
      endDrawer: InboxPanel(onClose: () {
        setState(() => _inboxOpen = false);
        Navigator.of(context).pop();
      }),
      // plus de barre de navigation en bas : tout passe par le bouton de
      // visualisation en haut, pour laisser toute la hauteur à la grille
      ),
    );
  }
}
/// Fil d'Ariane sous la barre d'app — le CHEMIN de navigation uniquement
/// (drill-downs : « Semaine › Jour », « Année › Agenda »). Un simple changement
/// d'affichage (vue / span / style) n'y est pas enregistré.
///
/// Aspect « app bien pensée » : bouton ‹ retour à gauche (dépile), étapes
/// ancêtres en contour cliquable (on y retourne en tronquant), étape courante
/// EN PLIINE couleur d'accent (c'est « vous êtes ici »), séparateurs ›.
class _BreadcrumbBar extends StatelessWidget {
  const _BreadcrumbBar({
    super.key,
    required this.trail,
    required this.current,
    required this.labels,
    required this.icons,
    required this.accent,
    required this.dark,
    required this.onTapAncestor,
    required this.onBack,
  });

  final List<int> trail; // chemin de navigation (drill-downs), max 6
  final int current; // index de la vue affichée
  final List<String> labels;
  final List<IconData> icons;
  final Color accent;
  final bool dark;
  final void Function(int) onTapAncestor; // tap sur une étape ancêtre
  final void Function() onBack; // bouton ‹ retour

  @override
  Widget build(BuildContext context) {
    final items = trail.length > 6 ? trail.sublist(trail.length - 6) : trail;
    final onAccent = Theme.of(context).colorScheme.onPrimary;
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: (dark ? Colors.white : Colors.black).withValues(alpha: 0.045),
        border: Border(bottom: BorderSide(color: accent.withValues(alpha: 0.30), width: 1)),
      ),
      child: Row(children: [
        // bouton retour ‹ : visible seulement s'il y a une étape précédente
        if (items.length > 1)
          IconButton(
            key: const ValueKey('breadcrumb_back'),
            tooltip: T('Retour à l’étape précédente'),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            padding: EdgeInsets.zero,
            icon: Icon(Icons.arrow_back_ios_new, size: 13, color: accent),
            onPressed: onBack,
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Icon(Icons.route_outlined, size: 14, color: accent.withValues(alpha: 0.8)),
          ),
        Expanded(
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  Icon(Icons.chevron_right, size: 14, color: Colors.grey.withValues(alpha: 0.8)),
                _step(context, items[i], isCurrent: i == items.length - 1, onAccent: onAccent),
              ],
            ],
          ),
        ),
      ]),
    );
  }

  Widget _step(BuildContext context, int index, {required bool isCurrent, required Color onAccent}) {
    final label = index >= 0 && index < labels.length ? labels[index] : '?';
    final icon = index >= 0 && index < icons.length ? icons[index] : Icons.circle;
    return Tooltip(
      message: isCurrent ? '${T('Vous êtes ici : ')}$label' : '${T('Aller à « ')}$label »',
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: isCurrent ? null : () => onTapAncestor(index),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            // étape courante = PLEINE couleur d'accent (bien visible), ancêtres = contour
            color: isCurrent ? accent : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent, width: isCurrent ? 1.4 : 0.8),
            boxShadow: isCurrent ? [BoxShadow(color: accent.withValues(alpha: 0.35), blurRadius: 5, offset: const Offset(0, 1))] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 12, color: isCurrent ? onAccent : accent),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isCurrent ? FontWeight.w900 : FontWeight.w500,
                color: isCurrent ? onAccent : null,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
